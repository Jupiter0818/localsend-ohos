use crate::{device_type_to_str, parse_device_type, parse_protocol};
use localsend::discovery::{
    DeviceChannel, DeviceIdentity, DiscoveredDevice, DiscoveryConfig, DiscoveryEvent,
    DiscoveryHandle, HttpChannel, Outbound, StatefulDevice,
};
use localsend::model::discovery::PROTOCOL_VERSION_V2;
use localsend::multicast::{
    DEFAULT_MULTICAST_GROUP, DEFAULT_MULTICAST_GROUP_V6, MulticastDevice,
};
use localsend::util::interface::InterfaceFilter;
use napi_derive_ohos::napi;
use napi_ohos::threadsafe_function::{ThreadsafeFunction, ThreadsafeFunctionCallMode};
use napi_ohos::{Error, Result, Status};
use serde::Serialize;
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::{mpsc, oneshot, Mutex};
use tokio_util::sync::CancellationToken;

#[napi(object)]
pub struct OhosDiscoveryConfig {
    pub multicast_group: Option<String>,
    pub port: u32,
    pub alias: String,
    pub device_model: Option<String>,
    pub device_type: Option<String>,
    pub fingerprint: String,
    pub protocol: String,
    pub cert_pem: String,
    pub private_key_pem: String,
    pub timeout_ms: Option<u32>,
}

#[napi(object)]
pub struct InboundDeviceInput {
    pub alias: String,
    pub version: String,
    pub device_model: Option<String>,
    pub device_type: Option<String>,
    pub fingerprint: String,
    pub host: String,
    pub port: u32,
    pub protocol: String,
    pub download: bool,
}

struct RunningDiscovery {
    handle: DiscoveryHandle,
    stop_tx: Mutex<Option<oneshot::Sender<()>>>,
    cancel: CancellationToken,
}

impl RunningDiscovery {
    async fn stop(&self) {
        if let Some(stop_tx) = self.stop_tx.lock().await.take() {
            let _ = stop_tx.send(());
            self.handle.wait_stopped().await;
        }
        self.cancel.cancel();
    }
}

static DISCOVERY: Mutex<Option<Arc<RunningDiscovery>>> = Mutex::const_new(None);

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct JsStoredChannel {
    host: String,
    port: u16,
    protocol: String,
    outbound: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct JsStoredDevice {
    alias: String,
    version: String,
    device_model: Option<String>,
    device_type: Option<String>,
    fingerprint: String,
    download: bool,
    ip: String,
    port: u16,
    protocol: String,
    channels: Vec<JsStoredChannel>,
}

#[derive(Serialize)]
#[serde(tag = "type", rename_all = "camelCase")]
enum JsDiscoveryEvent {
    #[serde(rename_all = "camelCase")]
    Device { device: JsStoredDevice },
    #[serde(rename_all = "camelCase")]
    Unreachable {
        device: JsStoredDevice,
        error: String,
    },
    #[serde(rename_all = "camelCase")]
    MulticastFailed { error: Option<String> },
}

fn to_js_device(stored: StatefulDevice) -> JsStoredDevice {
    let ranked = stored.get_ranked_channels();
    let channels: Vec<JsStoredChannel> = ranked
        .into_iter()
        .map(|ch| {
            let DeviceChannel::Http(http) = ch;
            let outbound = match stored.channels[ch].outbound {
                Outbound::Reachable(_) => "reachable",
                Outbound::Untested => "untested",
                Outbound::Failed(_) => "failed",
            };
            JsStoredChannel {
                host: http.host.clone(),
                port: http.port,
                protocol: http.protocol.as_str().to_string(),
                outbound: outbound.to_string(),
            }
        })
        .collect();

    let (ip, port, protocol) = channels
        .first()
        .map(|c| (c.host.clone(), c.port, c.protocol.clone()))
        .unwrap_or_else(|| {
            let DeviceChannel::Http(http) = &stored.device.channel;
            (http.host.clone(), http.port, http.protocol.as_str().to_string())
        });

    let d = stored.device;
    JsStoredDevice {
        alias: d.alias,
        version: d.version,
        device_model: d.device_model,
        device_type: device_type_to_str(d.device_type.as_ref()),
        fingerprint: d.fingerprint,
        download: d.download,
        ip,
        port,
        protocol,
        channels,
    }
}

/// Starts UDP multicast discovery and emits discovered/updated devices as JSON
/// events to `onEvent`.
#[napi(ts_args_type = "config: OhosDiscoveryConfig, onEvent: (eventJson: string) => void")]
pub async fn start_discovery(
    config: OhosDiscoveryConfig,
    on_event: ThreadsafeFunction<String, (), String, Status, false>,
) -> Result<()> {
    let mut guard = DISCOVERY.lock().await;
    if let Some(prev) = guard.take() {
        prev.stop().await;
    }

    let group = match config.multicast_group {
        Some(g) if !g.is_empty() => g
            .parse()
            .map_err(|_| Error::new(Status::InvalidArg, format!("Invalid multicast group: {g}")))?,
        _ => DEFAULT_MULTICAST_GROUP,
    };

    let (event_tx, mut event_rx) = mpsc::channel::<DiscoveryEvent>(32);
    let (stop_tx, stop_rx) = oneshot::channel::<()>();

    let handle = localsend::discovery::start(
        DiscoveryConfig {
            group,
            group_v6: Some(DEFAULT_MULTICAST_GROUP_V6),
            port: config.port as u16,
            interface_filter: InterfaceFilter {
                whitelist: None,
                blacklist: None,
            },
            device: MulticastDevice {
                alias: config.alias,
                version: PROTOCOL_VERSION_V2.to_string(),
                device_model: config.device_model,
                device_type: parse_device_type(config.device_type.as_deref()),
                fingerprint: config.fingerprint,
                port: config.port as u16,
                protocol: parse_protocol(&config.protocol),
                download: false,
            },
            identity: DeviceIdentity {
                cert_pem: config.cert_pem,
                private_key_pem: config.private_key_pem,
            },
            timeout: Duration::from_millis(config.timeout_ms.unwrap_or(500) as u64),
            event_tx: Some(event_tx),
        },
        stop_rx,
    )
    .await;

    let instance = Arc::new(RunningDiscovery {
        handle,
        stop_tx: Mutex::new(Some(stop_tx)),
        cancel: CancellationToken::new(),
    });
    *guard = Some(instance.clone());
    drop(guard);

    let event_instance = instance.clone();
    tokio::spawn(async move {
        loop {
            let event = tokio::select! {
                ev = event_rx.recv() => ev,
                _ = event_instance.cancel.cancelled() => break,
            };
            let handle = &event_instance.handle;
            let js_event = match event {
                Some(DiscoveryEvent::Discovered { device } | DiscoveryEvent::Updated { device }) => {
                    handle
                        .device_by_fingerprint(&device.fingerprint)
                        .map(|stored| JsDiscoveryEvent::Device {
                            device: to_js_device(stored),
                        })
                }
                Some(DiscoveryEvent::Unreachable { device, error }) => handle
                    .unconfirmed_devices()
                    .into_iter()
                    .find(|s| s.device.fingerprint == device.fingerprint)
                    .map(|stored| JsDiscoveryEvent::Unreachable {
                        device: to_js_device(stored),
                        error,
                    }),
                Some(DiscoveryEvent::MulticastFailed) => Some(JsDiscoveryEvent::MulticastFailed {
                    error: handle.multicast_error().map(|e| format!("{e:#}")),
                }),
                None => break,
            };

            if let Some(ev) = js_event {
                if let Ok(json) = serde_json::to_string(&ev) {
                    on_event.call(json, ThreadsafeFunctionCallMode::NonBlocking);
                }
            }
        }
    });

    Ok(())
}

/// Broadcasts a multicast announcement burst so peers register with us.
#[napi]
pub async fn announce_discovery() -> Result<()> {
    let instance = DISCOVERY
        .lock()
        .await
        .clone()
        .ok_or_else(|| Error::new(Status::GenericFailure, "Discovery is not running"))?;
    instance.handle.announce().await;
    Ok(())
}

/// Scans the `/24` subnet of `interfaceIp` via HTTP register requests.
#[napi]
pub async fn scan_subnet(interface_ip: String, port: u32, protocol: String) -> Result<()> {
    let instance = DISCOVERY
        .lock()
        .await
        .clone()
        .ok_or_else(|| Error::new(Status::GenericFailure, "Discovery is not running"))?;
    let ip = interface_ip
        .parse()
        .map_err(|_| Error::new(Status::InvalidArg, format!("Invalid IP: {interface_ip}")))?;
    instance
        .handle
        .scan_subnet(ip, port as u16, parse_protocol(&protocol))
        .await
        .map_err(|e| Error::new(Status::GenericFailure, format!("Subnet scan failed: {e}")))?;
    Ok(())
}

/// Feeds a device that contacted our HTTP server (e.g. via `/register`) into
/// the discovery store so it appears in the peer list.
#[napi]
pub async fn observe_inbound_device(device: InboundDeviceInput) -> Result<()> {
    let instance = DISCOVERY.lock().await.clone();
    if let Some(instance) = instance {
        instance
            .handle
            .observe_inbound(DiscoveredDevice {
                alias: device.alias,
                version: device.version,
                device_model: device.device_model,
                device_type: parse_device_type(device.device_type.as_deref()),
                fingerprint: device.fingerprint,
                channel: DeviceChannel::Http(HttpChannel {
                    host: device.host,
                    port: device.port as u16,
                    protocol: parse_protocol(&device.protocol),
                }),
                download: device.download,
            })
            .await;
    }
    Ok(())
}

/// Stops discovery and closes all multicast sockets.
#[napi]
pub async fn stop_discovery() -> Result<()> {
    let instance = DISCOVERY.lock().await.take();
    if let Some(instance) = instance {
        instance.stop().await;
    }
    Ok(())
}

use crate::{device_type_to_str, parse_device_type, parse_protocol};
use bytes::Bytes;
use localsend::http::server::common::save::FileUploadTarget;
use localsend::http::server::v2::{PrepareUploadDecisionV2, ServerEventV2, SessionEndReasonV2};
use localsend::http::server::web::{
    WebConfig, WebDownloadConfig, WebDownloadEvent, WebI18n, WebMode, WebPages,
};
use localsend::http::server::{ServerConfigV2, ServerHandle, TlsConfig};
use localsend::http::state::ClientInfo;
use localsend::model::discovery::PROTOCOL_VERSION_V2;
use localsend::model::transfer::{FileContent, FileDto};
use napi_derive_ohos::napi;
use napi_ohos::threadsafe_function::{ThreadsafeFunction, ThreadsafeFunctionCallMode};
use napi_ohos::{Error, Result, Status};
use serde::Serialize;
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::Arc;
use tokio::sync::{mpsc, oneshot, Mutex};

#[napi(object)]
pub struct WebShareFile {
    pub id: String,
    pub file_name: String,
    pub size: f64,
    pub file_type: String,
    pub path: Option<String>,
    pub text_content: Option<String>,
}

#[napi(object)]
pub struct ServerConfig {
    pub port: u32,
    pub alias: String,
    pub device_model: Option<String>,
    pub device_type: Option<String>,
    pub fingerprint: String,
    pub https: bool,
    pub cert_pem: Option<String>,
    pub private_key_pem: Option<String>,
    pub pin: Option<String>,
    pub verify_checksums: Option<bool>,
    /// `"disabled"` (default), `"download"` (Share via Link), or `"upload"` (Receive via Link).
    pub web_mode: Option<String>,
    pub web_files: Option<Vec<WebShareFile>>,
    pub web_pin: Option<String>,
}

#[derive(Clone)]
enum WebFileSource {
    Path(PathBuf),
    Text(String),
}

struct RunningServer {
    handle: ServerHandle,
    stop_tx: Mutex<Option<oneshot::Sender<()>>>,
    pending_decision: Mutex<Option<(String, oneshot::Sender<PrepareUploadDecisionV2>)>>,
    pending_uploads: Mutex<HashMap<(String, String), oneshot::Sender<FileUploadTarget>>>,
}

impl RunningServer {
    async fn stop(&self) {
        if let Some(stop_tx) = self.stop_tx.lock().await.take() {
            let _ = stop_tx.send(());
            self.handle.wait_stopped().await;
        }
    }
}

static SERVER: Mutex<Option<Arc<RunningServer>>> = Mutex::const_new(None);

#[derive(Serialize)]
#[serde(tag = "type", rename_all = "camelCase")]
enum JsServerEvent {
    #[serde(rename_all = "camelCase")]
    Register {
        ip: String,
        alias: String,
        version: String,
        device_model: Option<String>,
        device_type: Option<String>,
        fingerprint: String,
        port: u16,
        protocol: String,
        download: bool,
    },
    #[serde(rename_all = "camelCase")]
    PrepareUpload {
        session_id: String,
        ip: String,
        sender_alias: String,
        sender_model: Option<String>,
        sender_type: Option<String>,
        sender_fingerprint: Option<String>,
        files: HashMap<String, FileDto>,
    },
    #[serde(rename_all = "camelCase")]
    FileUpload {
        session_id: String,
        file_id: String,
        file: FileDto,
    },
    #[serde(rename_all = "camelCase")]
    SessionEnd {
        session_id: String,
        reason: String,
    },
    #[serde(rename_all = "camelCase")]
    PrepareUploadAborted {
        session_id: String,
    },
    #[serde(rename_all = "camelCase")]
    CancelReceived {
        ip: String,
        session_id: String,
    },
    #[serde(rename_all = "camelCase")]
    ListenerFailed {
        error: String,
    },
}

fn format_session_end_reason(reason: SessionEndReasonV2) -> String {
    match reason {
        SessionEndReasonV2::Finished => "completed".to_string(),
        SessionEndReasonV2::Cancelled => "cancelled".to_string(),
    }
}

/// Starts the LocalSend v2 HTTP/HTTPS server and delivers JSON-encoded
/// server events via `onEvent`.
#[napi(ts_args_type = "config: ServerConfig, onEvent: (eventJson: string) => void")]
pub async fn start_server(
    config: ServerConfig,
    on_event: ThreadsafeFunction<String, (), String, Status, false>,
) -> Result<u32> {
    let mut guard = SERVER.lock().await;
    if let Some(prev) = guard.take() {
        prev.stop().await;
    }

    let tls = if config.https {
        let cert = config
            .cert_pem
            .ok_or_else(|| Error::new(Status::InvalidArg, "certPem is required for HTTPS"))?;
        let private_key = config
            .private_key_pem
            .ok_or_else(|| Error::new(Status::InvalidArg, "privateKeyPem is required for HTTPS"))?;
        Some(TlsConfig { cert, private_key })
    } else {
        None
    };

    let (event_tx, mut event_rx) = mpsc::channel::<ServerEventV2>(32);
    let (stop_tx, stop_rx) = oneshot::channel::<()>();

    let mut web_sources: HashMap<String, WebFileSource> = HashMap::new();
    let (web_mode, web_event_rx) = match config.web_mode.as_deref().unwrap_or("disabled") {
        "download" => {
            let mut dto_map: HashMap<String, FileDto> = HashMap::new();
            if let Some(items) = config.web_files {
                for item in items {
                    if let Some(text) = item.text_content {
                        web_sources.insert(item.id.clone(), WebFileSource::Text(text.clone()));
                        dto_map.insert(
                            item.id.clone(),
                            FileDto {
                                id: item.id,
                                file_name: item.file_name,
                                size: text.len() as u64,
                                file_type: item.file_type,
                                sha256: None,
                                preview: Some(text),
                                metadata: None,
                            },
                        );
                    } else if let Some(path) = item.path {
                        web_sources.insert(item.id.clone(), WebFileSource::Path(PathBuf::from(path)));
                        dto_map.insert(
                            item.id.clone(),
                            FileDto {
                                id: item.id,
                                file_name: item.file_name,
                                size: item.size.max(0.0) as u64,
                                file_type: item.file_type,
                                sha256: None,
                                preview: None,
                                metadata: None,
                            },
                        );
                    }
                }
            }
            let (web_tx, web_rx) = mpsc::channel::<WebDownloadEvent>(32);
            (
                WebMode::Download(WebDownloadConfig {
                    files: dto_map,
                    pin: config.web_pin,
                    event_tx: web_tx,
                }),
                Some(web_rx),
            )
        }
        "upload" => (WebMode::Upload, None),
        _ => (WebMode::Disabled, None),
    };

    let web_config = WebConfig {
        mode: web_mode,
        i18n: WebI18n::default(),
        pages: WebPages::default(),
    };

    let handle = localsend::http::server::start_with_port(
        config.port as u16,
        tls,
        ClientInfo {
            alias: config.alias,
            version: PROTOCOL_VERSION_V2.to_string(),
            device_model: config.device_model,
            device_type: parse_device_type(config.device_type.as_deref()),
            token: config.fingerprint,
        },
        None,
        Some(ServerConfigV2 {
            pin: config.pin,
            verify_checksums: config.verify_checksums.unwrap_or(true),
            event_tx,
        }),
        web_config,
        stop_rx,
    )
    .await
    .map_err(|e| Error::new(Status::GenericFailure, format!("Failed to start server: {e}")))?;

    if let Some(mut web_rx) = web_event_rx {
        let sources = Arc::new(web_sources);
        tokio::spawn(async move {
            while let Some(ev) = web_rx.recv().await {
                match ev {
                    WebDownloadEvent::PrepareDownload { decision_tx, .. } => {
                        let _ = decision_tx.send(true);
                    }
                    WebDownloadEvent::FileDownload {
                        file_id,
                        content_tx,
                        ..
                    } => {
                        if let Some(source) = sources.get(&file_id) {
                            match source {
                                WebFileSource::Path(p) => {
                                    let _ = content_tx.send(FileContent::Path(p.clone()));
                                }
                                WebFileSource::Text(t) => {
                                    let (tx, rx) = mpsc::channel(2);
                                    let data = Bytes::from(t.as_bytes().to_vec());
                                    tokio::spawn(async move {
                                        let _ = tx.send(data).await;
                                    });
                                    let _ = content_tx.send(FileContent::Stream(rx));
                                }
                            }
                        }
                    }
                }
            }
        });
    }

    let bound_port = handle.port() as u32;
    let instance = Arc::new(RunningServer {
        handle,
        stop_tx: Mutex::new(Some(stop_tx)),
        pending_decision: Mutex::new(None),
        pending_uploads: Mutex::new(HashMap::new()),
    });
    *guard = Some(instance.clone());
    drop(guard);

    let event_instance = instance.clone();
    tokio::spawn(async move {
        while let Some(event) = event_rx.recv().await {
            let js_event = match event {
                ServerEventV2::Register { ip, info } => JsServerEvent::Register {
                    ip: ip.to_string(),
                    alias: info.alias,
                    version: info.version,
                    device_model: info.device_model,
                    device_type: device_type_to_str(info.device_type.as_ref()),
                    fingerprint: info.fingerprint,
                    port: info.port,
                    protocol: info.protocol.as_str().to_string(),
                    download: info.download,
                },
                ServerEventV2::PrepareUpload {
                    session_id,
                    ip,
                    info,
                    sender_fingerprint,
                    files,
                    decision_tx,
                } => {
                    *event_instance.pending_decision.lock().await =
                        Some((session_id.clone(), decision_tx));
                    JsServerEvent::PrepareUpload {
                        session_id,
                        ip: ip.to_string(),
                        sender_alias: info.alias,
                        sender_model: info.device_model,
                        sender_type: device_type_to_str(info.device_type.as_ref()),
                        sender_fingerprint,
                        files,
                    }
                }
                ServerEventV2::FileUpload {
                    session_id,
                    file_id,
                    file,
                    target_tx,
                } => {
                    event_instance
                        .pending_uploads
                        .lock()
                        .await
                        .insert((session_id.clone(), file_id.clone()), target_tx);
                    JsServerEvent::FileUpload {
                        session_id,
                        file_id,
                        file,
                    }
                }
                ServerEventV2::SessionEnd { session_id, reason } => {
                    event_instance
                        .pending_uploads
                        .lock()
                        .await
                        .retain(|(sid, _), _| sid != &session_id);
                    JsServerEvent::SessionEnd {
                        session_id,
                        reason: format_session_end_reason(reason),
                    }
                }
                ServerEventV2::PrepareUploadAborted { session_id } => {
                    let mut pending = event_instance.pending_decision.lock().await;
                    if pending.as_ref().is_some_and(|(sid, _)| sid == &session_id) {
                        *pending = None;
                    }
                    JsServerEvent::PrepareUploadAborted { session_id }
                }
                ServerEventV2::CancelReceived { ip, session_id } => JsServerEvent::CancelReceived {
                    ip: ip.to_string(),
                    session_id,
                },
                ServerEventV2::ListenerFailed { error } => JsServerEvent::ListenerFailed { error },
            };

            if let Ok(json) = serde_json::to_string(&js_event) {
                on_event.call(json, ThreadsafeFunctionCallMode::NonBlocking);
            }
        }
    });

    Ok(bound_port)
}

/// Stops the running HTTP server and waits for sockets to close.
#[napi]
pub async fn stop_server() -> Result<()> {
    let instance = SERVER.lock().await.take();
    if let Some(server) = instance {
        server.stop().await;
    }
    Ok(())
}

/// Answers a pending `prepareUpload` request.
/// Pass `acceptedFileIds` to accept, or `null`/`undefined` to decline.
#[napi]
pub async fn respond_prepare_upload(
    session_id: String,
    accepted_file_ids: Option<Vec<String>>,
) -> Result<()> {
    let server = SERVER
        .lock()
        .await
        .clone()
        .ok_or_else(|| Error::new(Status::GenericFailure, "Server is not running"))?;

    let pending = {
        let mut guard = server.pending_decision.lock().await;
        if guard.as_ref().is_some_and(|(sid, _)| sid == &session_id) {
            guard.take()
        } else {
            None
        }
    };

    let Some((_, decision_tx)) = pending else {
        return Err(Error::new(
            Status::GenericFailure,
            format!("No pending prepare-upload request for session {session_id}"),
        ));
    };

    let decision = match accepted_file_ids {
        Some(ids) => PrepareUploadDecisionV2::Accept(ids.into_iter().collect()),
        None => PrepareUploadDecisionV2::Decline,
    };

    decision_tx
        .send(decision)
        .map_err(|_| Error::new(Status::GenericFailure, "Prepare-upload request already ended"))?;
    Ok(())
}

/// Answers a pending `fileUpload` event by writing the incoming bytes to
/// `savePath` (in app sandbox) and reporting progress (0.0..1.0).
#[napi(
    ts_args_type = "sessionId: string, fileId: string, savePath: string, fileSize: number, onProgress?: (progress: number) => void"
)]
pub async fn respond_file_upload(
    session_id: String,
    file_id: String,
    save_path: String,
    file_size: f64,
    on_progress: Option<ThreadsafeFunction<f64, (), f64, Status, false>>,
) -> Result<()> {
    let server = SERVER
        .lock()
        .await
        .clone()
        .ok_or_else(|| Error::new(Status::GenericFailure, "Server is not running"))?;

    let target_tx = server
        .pending_uploads
        .lock()
        .await
        .remove(&(session_id.clone(), file_id.clone()))
        .ok_or_else(|| {
            Error::new(
                Status::GenericFailure,
                format!("No pending upload for session={session_id} file={file_id}"),
            )
        })?;

    let (result_tx, result_rx) = oneshot::channel::<std::result::Result<(), String>>();
    let progress_tx = if let Some(progress_cb) = on_progress {
        let (tx, mut rx) = mpsc::channel::<u64>(16);
        let total = file_size.max(0.0);
        tokio::spawn(async move {
            let mut last_emit = std::time::Instant::now()
                .checked_sub(std::time::Duration::from_millis(50))
                .unwrap_or_else(std::time::Instant::now);
            while let Some(received) = rx.recv().await {
                let ratio = if total <= 0.0 {
                    1.0
                } else {
                    (received as f64 / total).min(1.0)
                };
                let now = std::time::Instant::now();
                if ratio >= 1.0 || now.duration_since(last_emit) >= std::time::Duration::from_millis(50) {
                    last_emit = now;
                    progress_cb.call(ratio, ThreadsafeFunctionCallMode::NonBlocking);
                }
            }
        });
        Some(tx)
    } else {
        None
    };

    target_tx
        .send(FileUploadTarget::Path {
            path: PathBuf::from(save_path),
            result_tx,
            progress_tx,
        })
        .map_err(|_| Error::new(Status::GenericFailure, "File upload request already ended"))?;

    match result_rx.await {
        Ok(Ok(())) => Ok(()),
        Ok(Err(err)) => Err(Error::new(Status::GenericFailure, err)),
        Err(_) => Err(Error::new(Status::GenericFailure, "File upload aborted")),
    }
}

/// Helper for parsing protocol in other modules without unused warning.
#[allow(dead_code)]
pub(crate) fn _keep_parse_protocol(v: &str) -> localsend::model::discovery::ProtocolType {
    parse_protocol(v)
}

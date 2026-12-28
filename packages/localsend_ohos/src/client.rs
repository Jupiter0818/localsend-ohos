use crate::{parse_device_type, parse_protocol};
use bytes::Bytes;
use localsend::http::client::{LsHttpClient, LsHttpClientVersion};
use localsend::http::dto::{PrepareUploadRequestDto, RegisterDto};
use localsend::model::discovery::PROTOCOL_VERSION_V2;
use localsend::model::transfer::{FileContent, FileDto};
use napi_derive_ohos::napi;
use napi_ohos::threadsafe_function::{ThreadsafeFunction, ThreadsafeFunctionCallMode};
use napi_ohos::{Error, Result, Status};
use serde::Serialize;
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::sync::{mpsc, Mutex};
use tokio_util::sync::CancellationToken;

#[napi(object)]
pub struct SendFileItem {
    pub id: String,
    pub file_name: String,
    pub size: f64,
    pub file_type: String,
    /// Sandbox file path (mutually exclusive with `fd` and `textContent`).
    pub path: Option<String>,
    /// Raw Unix file descriptor opened from HarmonyOS URI (zero-copy).
    pub fd: Option<i32>,
    /// Plain-text message content (sent as text/plain with preview).
    pub text_content: Option<String>,
}

#[napi(object)]
pub struct SendTransferRequest {
    pub target_ip: String,
    pub target_port: u32,
    pub target_protocol: String,
    pub target_fingerprint: String,
    pub pin: Option<String>,
    pub self_alias: String,
    pub self_model: Option<String>,
    pub self_type: Option<String>,
    pub self_fingerprint: String,
    pub self_port: u32,
    pub self_protocol: String,
    pub cert_pem: String,
    pub private_key_pem: String,
    pub files: Vec<SendFileItem>,
}

#[derive(Serialize)]
#[serde(tag = "type", rename_all = "camelCase")]
enum JsSendEvent {
    #[serde(rename_all = "camelCase")]
    Prepared {
        session_id: String,
        accepted_file_ids: Vec<String>,
    },
    #[serde(rename_all = "camelCase")]
    FileProgress {
        session_id: String,
        file_id: String,
        progress: f64,
    },
    #[serde(rename_all = "camelCase")]
    FileDone {
        session_id: String,
        file_id: String,
    },
    #[serde(rename_all = "camelCase")]
    FileFailed {
        session_id: String,
        file_id: String,
        error: String,
    },
    #[serde(rename_all = "camelCase")]
    Finished { session_id: String },
}

struct ActiveSend {
    cancel_token: CancellationToken,
    client: Arc<LsHttpClient>,
    protocol: localsend::model::discovery::ProtocolType,
    ip: String,
    port: u16,
    remote_session_id: Mutex<Option<String>>,
}

static ACTIVE_SENDS: Mutex<Option<HashMap<String, Arc<ActiveSend>>>> = Mutex::const_new(None);

async fn register_active_send(transfer_id: String, entry: Arc<ActiveSend>) {
    let mut guard = ACTIVE_SENDS.lock().await;
    guard
        .get_or_insert_with(HashMap::new)
        .insert(transfer_id, entry);
}

async fn remove_active_send(transfer_id: &str) {
    let mut guard = ACTIVE_SENDS.lock().await;
    if let Some(map) = guard.as_mut() {
        map.remove(transfer_id);
    }
}

/// Sends one or more files (or a text message) to a target LocalSend device
/// using protocol v2 (`prepare-upload` -> `upload`).
///
/// Emits JSON-encoded progress events on `onEvent` and resolves with the
/// remote `sessionId` when the transfer completes.
#[napi(ts_args_type = "request: SendTransferRequest, onEvent: (eventJson: string) => void")]
pub async fn send_transfer(
    request: SendTransferRequest,
    on_event: ThreadsafeFunction<String, (), String, Status, false>,
) -> Result<String> {
    let protocol = parse_protocol(&request.target_protocol);
    let expected_fp = if protocol == localsend::model::discovery::ProtocolType::Https
        && !request.target_fingerprint.is_empty()
        && !request.target_fingerprint.starts_with("manual_")
    {
        Some(request.target_fingerprint.clone())
    } else {
        None
    };

    let client = Arc::new(
        LsHttpClient::new(
            &request.private_key_pem,
            &request.cert_pem,
            LsHttpClientVersion::V2,
            expected_fp,
            Some(Duration::from_secs(30)),
        )
        .map_err(|e| Error::new(Status::GenericFailure, format!("Failed to create HTTP client: {e}")))?,
    );

    let transfer_id = uuid::Uuid::new_v4().to_string();
    let cancel_token = CancellationToken::new();
    let active = Arc::new(ActiveSend {
        cancel_token: cancel_token.clone(),
        client: client.clone(),
        protocol,
        ip: request.target_ip.clone(),
        port: request.target_port as u16,
        remote_session_id: Mutex::new(None),
    });
    register_active_send(transfer_id.clone(), active.clone()).await;

    let on_event = Arc::new(on_event);
    let result = run_send_transfer(
        &request,
        &client,
        protocol,
        &active,
        &cancel_token,
        &on_event,
    )
    .await;

    remove_active_send(&transfer_id).await;
    result
}

async fn run_send_transfer(
    request: &SendTransferRequest,
    client: &LsHttpClient,
    protocol: localsend::model::discovery::ProtocolType,
    active: &ActiveSend,
    cancel_token: &CancellationToken,
    on_event: &Arc<ThreadsafeFunction<String, (), String, Status, false>>,
) -> Result<String> {
    let mut files_map: HashMap<String, FileDto> = HashMap::new();
    for item in &request.files {
        let preview = item.text_content.clone();
        files_map.insert(
            item.id.clone(),
            FileDto {
                id: item.id.clone(),
                file_name: item.file_name.clone(),
                size: item.size.max(0.0) as u64,
                file_type: item.file_type.clone(),
                sha256: None,
                preview,
                metadata: None,
            },
        );
    }

    let payload = PrepareUploadRequestDto {
        info: RegisterDto {
            alias: request.self_alias.clone(),
            version: PROTOCOL_VERSION_V2.to_string(),
            device_model: request.self_model.clone(),
            device_type: parse_device_type(request.self_type.as_deref()),
            token: request.self_fingerprint.clone(),
            port: request.self_port as u16,
            protocol: parse_protocol(&request.self_protocol),
            has_web_interface: false,
        },
        files: files_map,
    };

    let prep = client
        .prepare_upload(
            protocol,
            &request.target_ip,
            request.target_port as u16,
            None,
            payload,
            request.pin.as_deref(),
            cancel_token.clone(),
        )
        .await
        .map_err(|e| Error::new(Status::GenericFailure, format!("prepare-upload failed: {e}")))?;

    if prep.status_code == 204 {
        // Text-only or zero-file transfer accepted immediately without upload step.
        let sid = "instant".to_string();
        emit_event(on_event, &JsSendEvent::Finished { session_id: sid.clone() });
        return Ok(sid);
    }

    if prep.status_code != 200 {
        return Err(Error::new(
            Status::GenericFailure,
            format!("Peer rejected transfer (HTTP {})", prep.status_code),
        ));
    }

    let response = prep
        .response
        .ok_or_else(|| Error::new(Status::GenericFailure, "Empty prepare-upload response"))?;
    let session_id = response.session_id.clone();
    *active.remote_session_id.lock().await = Some(session_id.clone());

    let accepted_file_ids: Vec<String> = response.files.keys().cloned().collect();
    emit_event(
        on_event,
        &JsSendEvent::Prepared {
            session_id: session_id.clone(),
            accepted_file_ids,
        },
    );

    for item in &request.files {
        let Some(token) = response.files.get(&item.id) else {
            continue;
        };

        let content = build_file_content(item)?;
        let total = item.size.max(0.0);
        let sid_for_cb = session_id.clone();
        let fid_for_cb = item.id.clone();
        let on_event_cb = on_event.clone();
        let last_emit = std::cell::Cell::new(None::<Instant>);

        let upload_res = client
            .upload(
                protocol,
                &request.target_ip,
                request.target_port as u16,
                None,
                &session_id,
                &item.id,
                token,
                content,
                move |sent| {
                    let ratio = if total <= 0.0 {
                        1.0
                    } else {
                        (sent as f64 / total).min(1.0)
                    };
                    let now = Instant::now();
                    let should_emit = ratio >= 1.0
                        || last_emit
                            .get()
                            .map_or(true, |prev| now.duration_since(prev) >= Duration::from_millis(50));
                    if should_emit {
                        last_emit.set(Some(now));
                        emit_event(
                            &on_event_cb,
                            &JsSendEvent::FileProgress {
                                session_id: sid_for_cb.clone(),
                                file_id: fid_for_cb.clone(),
                                progress: ratio,
                            },
                        );
                    }
                },
                cancel_token.clone(),
            )
            .await;

        match upload_res {
            Ok(()) => {
                emit_event(
                    on_event,
                    &JsSendEvent::FileDone {
                        session_id: session_id.clone(),
                        file_id: item.id.clone(),
                    },
                );
            }
            Err(err) => {
                let err_str = format!("{err}");
                emit_event(
                    on_event,
                    &JsSendEvent::FileFailed {
                        session_id: session_id.clone(),
                        file_id: item.id.clone(),
                        error: err_str.clone(),
                    },
                );
                return Err(Error::new(Status::GenericFailure, err_str));
            }
        }
    }

    emit_event(
        on_event,
        &JsSendEvent::Finished {
            session_id: session_id.clone(),
        },
    );
    Ok(session_id)
}

fn build_file_content(item: &SendFileItem) -> Result<FileContent> {
    if let Some(text) = &item.text_content {
        let (tx, rx) = mpsc::channel(2);
        let data = Bytes::from(text.as_bytes().to_vec());
        tokio::spawn(async move {
            let _ = tx.send(data).await;
        });
        return Ok(FileContent::Stream(rx));
    }

    if let Some(path) = &item.path {
        return Ok(FileContent::Path(PathBuf::from(path)));
    }

    if let Some(fd) = item.fd {
        #[cfg(any(target_os = "android", target_env = "ohos"))]
        {
            return Ok(FileContent::Fd(fd));
        }
        #[cfg(not(any(target_os = "android", target_env = "ohos")))]
        {
            let _ = fd;
            return Err(Error::new(
                Status::GenericFailure,
                "Raw file descriptors are only supported on Android/HarmonyOS",
            ));
        }
    }

    Err(Error::new(
        Status::InvalidArg,
        format!("File {} has no path, fd, or textContent", item.id),
    ))
}

fn emit_event(cb: &ThreadsafeFunction<String, (), String, Status, false>, event: &JsSendEvent) {
    if let Ok(json) = serde_json::to_string(event) {
        cb.call(json, ThreadsafeFunctionCallMode::NonBlocking);
    }
}

/// Cancels all active outgoing transfers (or a specific remote `sessionId`).
#[napi]
pub async fn cancel_transfer(session_id: Option<String>) -> Result<()> {
    let entries: Vec<Arc<ActiveSend>> = {
        let guard = ACTIVE_SENDS.lock().await;
        match guard.as_ref() {
            Some(map) => map.values().cloned().collect(),
            None => Vec::new(),
        }
    };

    for entry in entries {
        let remote_sid = entry.remote_session_id.lock().await.clone();
        if session_id.is_none() || remote_sid == session_id {
            entry.cancel_token.cancel();
            if let Some(sid) = remote_sid {
                let _ = entry
                    .client
                    .cancel(entry.protocol, &entry.ip, entry.port, &sid)
                    .await;
            }
        }
    }
    Ok(())
}

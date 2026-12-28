use napi_derive_ohos::napi;
use napi_ohos::{Error, Result, Status};

#[napi(object)]
pub struct SecurityContext {
    pub private_key: String,
    pub public_key: String,
    pub certificate: String,
    pub certificate_hash: String,
}

/// Generates a self-signed RSA-2048 device certificate and key pair.
/// The SHA-256 fingerprint (`certificateHash`) uniquely identifies this device.
#[napi]
pub fn generate_security_context() -> Result<SecurityContext> {
    let cert = localsend::crypto::cert::generate_self_signed()
        .map_err(|e| Error::new(Status::GenericFailure, format!("Failed to generate cert: {e}")))?;

    Ok(SecurityContext {
        private_key: cert.private_key_pem,
        public_key: cert.public_key_pem,
        certificate: cert.certificate_pem,
        certificate_hash: cert.fingerprint,
    })
}

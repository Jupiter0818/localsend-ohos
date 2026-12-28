pub mod client;
pub mod crypto;
pub mod discovery;
pub mod server;

use localsend::model::discovery::{DeviceType, ProtocolType};
use napi_derive_ohos::napi;
use std::net::IpAddr;

/// Parses a protocol string (`"http"` or `"https"`) into [`ProtocolType`].
pub(crate) fn parse_protocol(value: &str) -> ProtocolType {
    match value.to_lowercase().as_str() {
        "http" => ProtocolType::Http,
        _ => ProtocolType::Https,
    }
}

/// Parses a device type string into [`DeviceType`].
pub(crate) fn parse_device_type(value: Option<&str>) -> Option<DeviceType> {
    value.map(|v| match v.to_lowercase().as_str() {
        "mobile" => DeviceType::Mobile,
        "desktop" => DeviceType::Desktop,
        "web" => DeviceType::Web,
        "headless" => DeviceType::Headless,
        "server" => DeviceType::Server,
        _ => DeviceType::Mobile,
    })
}

/// Converts [`DeviceType`] into a lowercase protocol string.
pub(crate) fn device_type_to_str(value: Option<&DeviceType>) -> Option<String> {
    value.map(|v| {
        match v {
            DeviceType::Mobile => "mobile",
            DeviceType::Desktop => "desktop",
            DeviceType::Web => "web",
            DeviceType::Headless => "headless",
            DeviceType::Server => "server",
        }
        .to_string()
    })
}

/// Returns all non-loopback local IPv4 addresses on the device, useful for
/// displaying the device's LAN IP and triggering subnet scans.
#[napi]
pub fn get_local_ip_addresses() -> Vec<String> {
    let Ok(interfaces) = if_addrs::get_if_addrs() else {
        return Vec::new();
    };
    let mut ips: Vec<String> = interfaces
        .into_iter()
        .filter(|iface| !iface.is_loopback())
        .filter_map(|iface| match iface.ip() {
            IpAddr::V4(v4) if !v4.is_link_local() => Some(v4.to_string()),
            _ => None,
        })
        .collect();
    ips.sort();
    ips.dedup();
    ips
}

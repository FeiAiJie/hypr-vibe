use crate::{Result, VibeError};
use serde::Deserialize;
use serde_json::json;
use std::net::SocketAddr;
use std::path::PathBuf;
use std::time::Duration;
use tokio::net::UdpSocket;
use tokio::time::timeout;

const MULTICAST_ADDR: &str = "239.255.255.250";
const SCAN_PORT: u16 = 4001;
const LISTEN_PORT: u16 = 4002;
const CONTROL_PORT: u16 = 4003;
const IP_CACHE_FILE: &str = "~/.cache/govee_ip";

pub struct GoveeClient {
    socket: UdpSocket,
}

#[derive(Deserialize)]
struct ScanResponse {
    msg: ScanResponseMsg,
}

#[derive(Deserialize)]
struct ScanResponseMsg {
    cmd: String,
}

// Builds the Govee LAN multicast scan request payload.
pub fn build_scan_request() -> String {
    json!({"msg":{"cmd":"scan","data":{"account_topic":"reserve"}}}).to_string()
}

// Builds a Govee LAN RGB color command payload.
pub fn build_color_command(r: u8, g: u8, b: u8) -> String {
    json!({"msg":{"cmd":"colorwc","data":{"color":{"r":r,"g":g,"b":b},"colorTemInKelvin":0}}}).to_string()
}

// Validates that a UDP datagram body is a Govee scan response.
pub fn is_scan_response(body: &str) -> bool {
    serde_json::from_str::<ScanResponse>(body)
        .map(|r| r.msg.cmd == "scan")
        .unwrap_or(false)
}

fn ip_cache_path() -> PathBuf {
    PathBuf::from(shellexpand::tilde(IP_CACHE_FILE).to_string())
}

fn cached_ip() -> Option<String> {
    std::fs::read_to_string(ip_cache_path())
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
}

fn save_ip(ip: &str) {
    let _ = crate::atomic_write(&ip_cache_path(), ip);
}

// Checks whether an IP address belongs to a private or link-local LAN range.
fn is_lan_ip(ip: std::net::IpAddr) -> bool {
    match ip {
        std::net::IpAddr::V4(v4) => v4.is_private() || v4.is_link_local(),
        std::net::IpAddr::V6(_) => false,
    }
}

impl GoveeClient {
    // Connects a UDP socket to the cached Govee IP, or falls back to discovery.
    pub async fn connect_cached() -> Result<Self> {
        if let Some(ip) = cached_ip() {
            if let Ok(addr) = format!("{}:{}", ip, CONTROL_PORT).parse::<SocketAddr>() {
                if is_lan_ip(addr.ip()) {
                    let socket = UdpSocket::bind("0.0.0.0:0").await?;
                    socket.connect(addr).await?;
                    return Ok(GoveeClient { socket });
                }
            }
        }
        Self::discover().await
    }

    // Discovers a Govee lamp via LAN multicast and returns a connected client.
    pub async fn discover() -> Result<Self> {
        let listen_socket = UdpSocket::bind(("0.0.0.0", LISTEN_PORT)).await?;
        let send_socket = UdpSocket::bind("0.0.0.0:0").await?;
        let multicast: SocketAddr = format!("{}:{}", MULTICAST_ADDR, SCAN_PORT)
            .parse()
            .map_err(|_| VibeError::Govee("invalid multicast address".to_string()))?;
        send_socket
            .send_to(build_scan_request().as_bytes(), multicast)
            .await?;

        let deadline = tokio::time::Instant::now() + Duration::from_secs(3);
        let mut buf = [0u8; 1024];
        let peer_ip = loop {
            let remaining = deadline.saturating_duration_since(tokio::time::Instant::now());
            if remaining.is_zero() {
                return Err(VibeError::Govee("discovery timed out after 3s".to_string()));
            }
            let recv = timeout(remaining, listen_socket.recv_from(&mut buf)).await;
            let (n, peer) =
                recv.map_err(|_| VibeError::Govee("discovery timed out after 3s".to_string()))??;
            if !is_lan_ip(peer.ip()) {
                continue;
            }
            let body = String::from_utf8_lossy(&buf[..n]);
            if is_scan_response(&body) {
                break peer.ip().to_string();
            }
        };
        save_ip(&peer_ip);

        let addr: SocketAddr = format!("{}:{}", peer_ip, CONTROL_PORT)
            .parse()
            .map_err(|_| VibeError::Govee(format!("invalid lamp ip '{}'", peer_ip)))?;
        let socket = UdpSocket::bind("0.0.0.0:0").await?;
        socket.connect(addr).await?;
        Ok(GoveeClient { socket })
    }

    // Sends an RGB color update over the connected UDP socket.
    pub async fn set_color(&self, r: u8, g: u8, b: u8) -> Result<()> {
        let payload = build_color_command(r, g, b);
        self.socket.send(payload.as_bytes()).await?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_build_scan_request_is_valid_json_with_scan_cmd() {
        let req = build_scan_request();
        let parsed: serde_json::Value = serde_json::from_str(&req).unwrap();
        assert_eq!(parsed["msg"]["cmd"], "scan");
    }

    #[test]
    fn test_build_color_command_encodes_rgb() {
        let cmd = build_color_command(10, 20, 30);
        let parsed: serde_json::Value = serde_json::from_str(&cmd).unwrap();
        assert_eq!(parsed["msg"]["cmd"], "colorwc");
        assert_eq!(parsed["msg"]["data"]["color"]["r"], 10);
        assert_eq!(parsed["msg"]["data"]["color"]["g"], 20);
        assert_eq!(parsed["msg"]["data"]["color"]["b"], 30);
    }

    #[test]
    fn test_is_scan_response_true_for_real_device_reply_with_no_ip_field() {
        let body = r#"{"msg":{"cmd":"scan","data":{"device":"AA:BB:CC:DD:EE:FF:00:11","sku":"H6076","bleVersionHard":"3.05.00","bleVersionSoft":"1.04.05","wifiVersionHard":"4.01.00","wifiVersionSoft":"1.00.16"}}}"#;
        assert!(is_scan_response(body));
    }

    #[test]
    fn test_is_scan_response_false_on_malformed_or_wrong_cmd_body() {
        assert!(!is_scan_response("not json at all"));
        assert!(!is_scan_response(r#"{"msg":{"cmd":"colorwc","data":{}}}"#));
    }
}

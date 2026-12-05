use crate::color::RGBColor;
use crate::{Result, VibeError};
use openrgb2::{Color, ControllerGroup, OpenRgbClient};
use std::net::Ipv4Addr;
use std::time::Duration;
use tokio::time::timeout;

const CONNECT_TIMEOUT: Duration = Duration::from_secs(3);
const OP_TIMEOUT: Duration = Duration::from_secs(2);

pub struct OpenRGBClient {
    controllers: ControllerGroup,
}

impl OpenRGBClient {
    // Connects to a local OpenRGB-protocol server with bounded timeouts.
    pub async fn connect(port: u16, protocol_version: u32) -> Result<Self> {
        let client = timeout(
            CONNECT_TIMEOUT,
            OpenRgbClient::connect_to((Ipv4Addr::LOCALHOST, port), protocol_version),
        )
        .await
        .map_err(|_| VibeError::OpenRgbConnection("connect timed out".to_string()))?
        .map_err(|e| VibeError::OpenRgbConnection(e.to_string()))?;
        let controllers = timeout(CONNECT_TIMEOUT, client.get_all_controllers())
            .await
            .map_err(|_| VibeError::OpenRgbConnection("controller query timed out".to_string()))?
            .map_err(|e| VibeError::OpenRgbConnection(e.to_string()))?;
        Ok(OpenRGBClient { controllers })
    }

    // Switches a controller to its controllable Direct mode with timeout.
    pub async fn set_device_mode(&mut self, device_id: u8, _mode: &str) -> Result<()> {
        let controller = self
            .controllers
            .get_controller(device_id as usize)
            .map_err(|e| VibeError::OpenRgbProtocol(e.to_string()))?;
        timeout(OP_TIMEOUT, controller.set_controllable_mode())
            .await
            .map_err(|_| VibeError::OpenRgbProtocol("set_device_mode timed out".to_string()))?
            .map_err(|e| VibeError::OpenRgbProtocol(e.to_string()))
    }

    // Updates all LEDs on a controller to one RGB color with timeout.
    pub async fn set_device_color(&mut self, device_id: u8, color: RGBColor) -> Result<()> {
        let controller = self
            .controllers
            .get_controller(device_id as usize)
            .map_err(|e| VibeError::OpenRgbProtocol(e.to_string()))?;
        timeout(
            OP_TIMEOUT,
            controller.set_all_leds(Color::new(color.r, color.g, color.b)),
        )
        .await
        .map_err(|_| VibeError::OpenRgbProtocol("set_device_color timed out".to_string()))?
        .map_err(|e| VibeError::OpenRgbProtocol(e.to_string()))
    }

    pub fn controller_count(&self) -> usize {
        self.controllers.len()
    }

    // Finds a controller's index by exact device name.
    pub fn find_controller_by_name(&self, name: &str) -> Option<u8> {
        self.controllers
            .iter()
            .position(|c| c.name() == name)
            .map(|i| i as u8)
    }
}

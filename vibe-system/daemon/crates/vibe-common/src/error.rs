use thiserror::Error;

#[derive(Error, Debug)]
pub enum VibeError {
    #[error("IO error: {0}")]
    Io(#[from] std::io::Error),

    #[error("JSON error: {0}")]
    Json(#[from] serde_json::Error),

    #[error("OpenRGB connection failed: {0}")]
    OpenRgbConnection(String),

    #[error("OpenRGB protocol error: {0}")]
    OpenRgbProtocol(String),

    #[error("State file missing or invalid")]
    StateFileInvalid,

    #[error("Govee lamp error: {0}")]
    Govee(String),

    #[error("{0}")]
    Other(String),
}

pub type Result<T> = std::result::Result<T, VibeError>;

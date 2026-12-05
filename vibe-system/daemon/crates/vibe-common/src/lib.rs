pub mod color;
pub mod error;
pub mod govee;
pub mod media;
pub mod openrgb;
pub mod palette;
pub mod state;

pub use color::*;
pub use error::*;
pub use media::*;
pub use palette::*;
pub use state::*;

use std::path::Path;
use std::sync::atomic::{AtomicU64, Ordering};

static TMP_SEQ: AtomicU64 = AtomicU64::new(0);

// Atomically writes bytes to path using a unique sibling temp file and rename.
pub fn atomic_write(path: &Path, content: impl AsRef<[u8]>) -> std::io::Result<()> {
    if let Some(parent) = path.parent() {
        if !parent.as_os_str().is_empty() {
            std::fs::create_dir_all(parent)?;
        }
    }
    let seq = TMP_SEQ.fetch_add(1, Ordering::Relaxed);
    let pid = std::process::id();
    let file_name = path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("tmp");
    let tmp_path = path.with_file_name(format!(".{file_name}.{pid}.{seq}.tmp"));
    std::fs::write(&tmp_path, content.as_ref())?;
    std::fs::rename(&tmp_path, path)
}

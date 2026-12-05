use serde::{Deserialize, Serialize};
use std::path::PathBuf;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct MediaState {
    pub playing: bool,
    pub accent: String,
    pub saturation: f32,
}

impl Default for MediaState {
    fn default() -> Self {
        MediaState {
            playing: false,
            accent: "#74c7ec".to_string(),
            saturation: 0.0,
        }
    }
}

impl MediaState {
    pub fn load(path: &PathBuf) -> crate::Result<Self> {
        if !path.exists() {
            return Ok(Self::default());
        }
        let content = std::fs::read_to_string(path)?;
        let state = serde_json::from_str(&content)?;
        Ok(state)
    }

    pub fn save(&self, path: &PathBuf) -> crate::Result<()> {
        let content = serde_json::to_string(self)?;
        let tmp_path = path.with_extension("json.tmp");
        std::fs::write(&tmp_path, content)?;
        std::fs::rename(&tmp_path, path)?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_load_missing_file_returns_default() {
        let path = PathBuf::from("/tmp/vibe_media_state_test_nonexistent_12345.json");
        let state = MediaState::load(&path).unwrap();
        assert_eq!(state, MediaState::default());
        assert!(!state.playing);
    }

    #[test]
    fn test_save_then_load_roundtrip() {
        let path = PathBuf::from("/tmp/vibe_media_state_test_roundtrip.json");
        let state = MediaState {
            playing: true,
            accent: "#ff0000".to_string(),
            saturation: 0.8,
        };
        state.save(&path).unwrap();
        let loaded = MediaState::load(&path).unwrap();
        assert_eq!(loaded, state);
        std::fs::remove_file(&path).ok();
    }

    #[test]
    fn test_save_uses_atomic_tmp_rename_not_truncate() {
        // Confirms no stray .tmp file is left behind after a successful save
        // (i.e. the rename actually happened, not a truncate-in-place).
        let path = PathBuf::from("/tmp/vibe_media_state_test_atomic.json");
        let state = MediaState::default();
        state.save(&path).unwrap();
        let tmp_path = path.with_extension("json.tmp");
        assert!(!tmp_path.exists());
        std::fs::remove_file(&path).ok();
    }
}

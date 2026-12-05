use crate::color::RGBColor;
use serde::{Deserialize, Serialize};
use std::path::Path;
use std::sync::{Arc, Mutex};
use std::time::Instant;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct VibeState {
    pub accent: String,
    pub time_accent: String,
}

impl Default for VibeState {
    fn default() -> Self {
        VibeState {
            accent: "#74c7ec".to_string(),
            time_accent: "#f9e2af".to_string(),
        }
    }
}

impl VibeState {
    // Loads VibeState JSON from disk, falling back to default if missing.
    pub fn load(path: &Path) -> crate::Result<Self> {
        if !path.exists() {
            return Ok(Self::default());
        }

        let content = std::fs::read_to_string(path)?;
        let state = serde_json::from_str(&content)?;
        Ok(state)
    }

    // Atomically serializes and writes VibeState JSON to path.
    pub fn save(&self, path: &Path) -> crate::Result<()> {
        let content = serde_json::to_string(self)?;
        crate::atomic_write(path, content)?;
        Ok(())
    }

    // Parses accent and time_accent hex strings into RGBColor values.
    pub fn get_colors(&self) -> crate::Result<(RGBColor, RGBColor)> {
        let accent = RGBColor::from_hex(&self.accent)
            .ok_or(crate::VibeError::StateFileInvalid)?;
        let time_accent = RGBColor::from_hex(&self.time_accent)
            .ok_or(crate::VibeError::StateFileInvalid)?;
        Ok((accent, time_accent))
    }
}

#[derive(Clone)]
pub struct AnimationState {
    inner: Arc<Mutex<AnimationStateInner>>,
}

struct AnimationStateInner {
    start_time: Instant,
    accent: RGBColor,
    time_accent: RGBColor,
}

impl AnimationState {
    pub fn new(accent: RGBColor, time_accent: RGBColor) -> Self {
        AnimationState {
            inner: Arc::new(Mutex::new(AnimationStateInner {
                start_time: Instant::now(),
                accent,
                time_accent,
            })),
        }
    }

    // Updates target accent colors shared with the animation loop.
    pub fn update_colors(&self, accent: RGBColor, time_accent: RGBColor) {
        if let Ok(mut state) = self.inner.lock() {
            state.accent = accent;
            state.time_accent = time_accent;
        }
    }

    // Computes smoothstep-interpolated RGB color using monotonic time.
    pub fn current_color(&self, cycle_secs: f32, step_secs: f32, fade_secs: f32) -> RGBColor {
        if let Ok(state) = self.inner.lock() {
            if cycle_secs <= 0.0 || step_secs <= 0.0 {
                return state.accent;
            }
            let elapsed = state.start_time.elapsed().as_secs_f32();
            let phase = elapsed % cycle_secs;
            let step = (phase / step_secs) as usize;
            let t_in_step = phase - (step as f32 * step_secs);

            let (from, to) = if step.is_multiple_of(2) {
                (state.accent, state.time_accent)
            } else {
                (state.time_accent, state.accent)
            };

            let hold_secs = (step_secs - fade_secs).max(0.0);
            if fade_secs > 0.0 && t_in_step >= hold_secs {
                let p = ((t_in_step - hold_secs) / fade_secs).clamp(0.0, 1.0);
                let p_smooth = p * p * (3.0 - 2.0 * p);
                crate::color::lerp(from, to, p_smooth)
            } else {
                from
            }
        } else {
            RGBColor::new(0, 0, 0)
        }
    }
}

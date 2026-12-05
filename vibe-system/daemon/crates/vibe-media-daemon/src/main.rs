mod art;

use futures_util::StreamExt;
use std::collections::HashMap;
use std::path::PathBuf;
use tokio::process::Command;
use tokio::sync::watch;
use tokio::task::JoinHandle;
use vibe_common::{MediaState, RGBColor};
use zbus::OwnedVariant;

type ArtTask = JoinHandle<(String, Option<(RGBColor, f32)>)>;

const PLAYER_DESTINATION: &str = "org.mpris.MediaPlayer2.playerctld";
const PLAYER_PATH: &str = "/org/mpris/MediaPlayer2";
const PLAYER_INTERFACE: &str = "org.mpris.MediaPlayer2.Player";
const REBIAS_HUE_THRESHOLD_DEGREES: f32 = 30.0;

// Checks whether the hue shift exceeds the wallpaper re-bias threshold.
fn should_rebias(last: RGBColor, new: RGBColor) -> bool {
    let (h1, _, _) = vibe_common::rgb_to_hsv(last);
    let (h2, _, _) = vibe_common::rgb_to_hsv(new);
    let d = (h1 - h2).abs();
    d.min(360.0 - d) > REBIAS_HUE_THRESHOLD_DEGREES
}

fn state_path() -> PathBuf {
    PathBuf::from(shellexpand::tilde("~/.cache/vibe_media_state.json").to_string())
}

fn current_vibe_name() -> Option<String> {
    let path = PathBuf::from(shellexpand::tilde("~/.cache/vibe_state.json").to_string());
    let content = std::fs::read_to_string(path).ok()?;
    let json: serde_json::Value = serde_json::from_str(&content).ok()?;
    json.get("vibe")?.as_str().map(String::from)
}

// Serializes wallpaper pool re-bias runs with latest-accent coalescing.
async fn rebias_worker(mut rx: watch::Receiver<Option<RGBColor>>) {
    let scripts_dir = PathBuf::from(shellexpand::tilde("~/.config/hypr/scripts").to_string());
    while rx.changed().await.is_ok() {
        let Some(accent) = *rx.borrow_and_update() else {
            continue;
        };
        let Some(vibe_name) = current_vibe_name() else {
            eprintln!("[vibe-media-daemon] no current vibe name found, skipping rebias");
            continue;
        };
        match Command::new(scripts_dir.join("vibe-wallpaper-pool"))
            .arg(&vibe_name)
            .arg("--prefer-color")
            .arg(accent.to_hex())
            .kill_on_drop(true)
            .status()
            .await
        {
            Ok(status) if !status.success() => {
                eprintln!("[vibe-media-daemon] vibe-wallpaper-pool exited with {}", status);
            }
            Err(e) => {
                eprintln!("[vibe-media-daemon] failed to run vibe-wallpaper-pool: {}", e);
            }
            Ok(_) => {}
        }
    }
}

fn extract_art_url(metadata: &HashMap<String, OwnedVariant>) -> Option<String> {
    let value = metadata.get("mpris:artUrl")?;
    String::try_from(value.clone()).ok()
}

async fn playback_status_is_playing(proxy: &zbus::fdo::PropertiesProxy<'_>) -> bool {
    let value = proxy
        .get(PLAYER_INTERFACE.try_into().unwrap(), "PlaybackStatus")
        .await;
    match value {
        Ok(v) => String::try_from(v).map(|s| s == "Playing").unwrap_or(false),
        Err(_) => false,
    }
}

async fn fetch_metadata(
    proxy: &zbus::fdo::PropertiesProxy<'_>,
) -> Option<HashMap<String, OwnedVariant>> {
    let value = proxy
        .get(PLAYER_INTERFACE.try_into().unwrap(), "Metadata")
        .await
        .ok()?;
    HashMap::<String, OwnedVariant>::try_from(value).ok()
}

// Tracks playback state, active art fetch task, and last applied colors.
struct DaemonState {
    playing: bool,
    last_accent: Option<RGBColor>,
    last_saturation: f32,
    last_art_url: Option<String>,
    last_bias_accent: Option<RGBColor>,
    pending_url: Option<String>,
    art_task: Option<ArtTask>,
    rebias_tx: watch::Sender<Option<RGBColor>>,
}

impl DaemonState {
    // Queries current MPRIS state and cancels stale art fetches on change.
    async fn sync_from_player(&mut self, proxy: &zbus::fdo::PropertiesProxy<'_>) {
        let playing = playback_status_is_playing(proxy).await;
        self.playing = playing;

        if !playing {
            if let Some(handle) = self.art_task.take() {
                handle.abort();
            }
            self.pending_url = None;
            write_state(false, self.last_accent, self.last_saturation);
            return;
        }

        let Some(metadata) = fetch_metadata(proxy).await else {
            write_state(true, self.last_accent, self.last_saturation);
            return;
        };

        let art_url = extract_art_url(&metadata);
        match art_url {
            Some(url) if Some(&url) != self.last_art_url.as_ref() => {
                if self.pending_url.as_deref() == Some(url.as_str()) {
                    return;
                }
                if let Some(handle) = self.art_task.take() {
                    handle.abort();
                }
                self.pending_url = Some(url.clone());
                self.art_task = Some(tokio::spawn(async move {
                    let result = art::extract_accent(&url).await;
                    (url, result)
                }));
            }
            _ => {
                write_state(true, self.last_accent, self.last_saturation);
            }
        }
    }

    // Applies completed album-art extraction if it still matches active track.
    fn apply_art_result(&mut self, url: String, result: Option<(RGBColor, f32)>) {
        if self.pending_url.as_deref() != Some(url.as_str()) || !self.playing {
            return;
        }
        self.pending_url = None;
        match result {
            Some((color, saturation)) => {
                self.last_accent = Some(color);
                self.last_saturation = saturation;
                self.last_art_url = Some(url);
                write_state_with_saturation(true, color, saturation);

                let should_bias = self
                    .last_bias_accent
                    .map(|prev| should_rebias(prev, color))
                    .unwrap_or(true);
                if should_bias {
                    let _ = self.rebias_tx.send(Some(color));
                    self.last_bias_accent = Some(color);
                }
            }
            None => {
                eprintln!(
                    "[vibe-media-daemon] album art extraction failed for {}, keeping last accent",
                    url
                );
                write_state(true, self.last_accent, self.last_saturation);
            }
        }
    }
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let connection = zbus::Connection::session().await?;
    let proxy = zbus::fdo::PropertiesProxy::builder(&connection)
        .destination(PLAYER_DESTINATION)
        .path(PLAYER_PATH)
        .build()
        .await?;

    let (rebias_tx, rebias_rx) = watch::channel::<Option<RGBColor>>(None);
    tokio::spawn(rebias_worker(rebias_rx));

    let mut state = DaemonState {
        playing: false,
        last_accent: None,
        last_saturation: 0.0,
        last_art_url: None,
        last_bias_accent: None,
        pending_url: None,
        art_task: None,
        rebias_tx,
    };

    // Syncs initial playback status and album art immediately on startup.
    state.sync_from_player(&proxy).await;

    let mut stream = proxy.receive_properties_changed().await?;
    loop {
        tokio::select! {
            maybe_signal = stream.next() => {
                let Some(signal) = maybe_signal else {
                    return Err("MPRIS D-Bus property signal stream ended".into());
                };
                let Ok(args) = signal.args() else { continue };
                if args.interface_name() != PLAYER_INTERFACE {
                    continue;
                }
                state.sync_from_player(&proxy).await;
            }
            art_done = async {
                match state.art_task.as_mut() {
                    Some(handle) => Some(handle.await),
                    None => std::future::pending().await,
                }
            } => {
                state.art_task = None;
                if let Some(Ok((url, res))) = art_done {
                    state.apply_art_result(url, res);
                }
            }
        }
    }
}

fn write_state(playing: bool, accent: Option<RGBColor>, saturation: f32) {
    let hex = accent
        .map(|c| c.to_hex())
        .unwrap_or_else(|| "#74c7ec".to_string());
    let state = MediaState {
        playing,
        accent: hex,
        saturation,
    };
    if let Err(e) = state.save(&state_path()) {
        eprintln!("[vibe-media-daemon] failed to write state: {}", e);
    }
}

fn write_state_with_saturation(playing: bool, accent: RGBColor, saturation: f32) {
    let state = MediaState {
        playing,
        accent: accent.to_hex(),
        saturation,
    };
    if let Err(e) = state.save(&state_path()) {
        eprintln!("[vibe-media-daemon] failed to write state: {}", e);
    }
}

#[cfg(test)]
mod rebias_tests {
    use super::*;

    #[test]
    fn test_should_rebias_on_large_hue_shift() {
        let last = RGBColor::new(255, 0, 0);
        let new = RGBColor::new(0, 255, 255);
        assert!(should_rebias(last, new));
    }

    #[test]
    fn test_should_not_rebias_on_similar_hue() {
        let last = RGBColor::new(255, 0, 0);
        let new = RGBColor::new(230, 10, 5);
        assert!(!should_rebias(last, new));
    }

    #[test]
    fn test_rebias_threshold_boundary() {
        let last = RGBColor::new(255, 0, 0);
        let (_, s, v) = vibe_common::rgb_to_hsv(last);
        let (r, g, b) = vibe_common::hsv_to_rgb(35.0, s.max(0.8), v.max(0.8));
        let new = RGBColor::new(r, g, b);
        assert!(should_rebias(last, new));
    }
}

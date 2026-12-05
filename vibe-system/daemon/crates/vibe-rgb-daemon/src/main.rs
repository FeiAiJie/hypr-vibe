use std::fs::OpenOptions;
use std::io::Write;
use std::os::unix::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime};
use tokio::io::{AsyncBufReadExt, BufReader, Lines};
use tokio::process::{Child, ChildStdout, Command};
use tokio::sync::watch;
use tokio::time::{interval, sleep, timeout, Instant, MissedTickBehavior};
use vibe_common::{AnimationState, VibeState};

const STATE_FILE: &str = "~/.cache/vibe_rgb_state.json";
const MEDIA_STATE_FILE: &str = "~/.cache/vibe_media_state.json";
const TOGGLES_FILE: &str = "~/.cache/vibe_rgb_toggles.json";
const CKB_CONNECTED_FILE: &str = "/dev/input/ckb0/connected";
const O_NONBLOCK: i32 = 0o4000;
const TRANSITION_FULL_MS: f32 = 2500.0;
const REACTIVE_TICK_MS: u64 = 50;
const PULSE_DEPTH: f32 = 1.0;
const INTENSITY_EMA_ALPHA: f32 = 0.85;
const CAVA_RGB_CONFIG: &str = "~/.config/cava/rgb";
const MAIN_PORT: u16 = 6742;
const FANS_PORT: u16 = 6743;
const FAN_DEVICE_NAME: &str = "iCUE LINK System Hub";
const MAIN_PROTOCOL_VERSION: u32 = 6;
const FANS_PROTOCOL_VERSION: u32 = 5;
const CYCLE_SECS: f32 = 14.0;
const STEP_SECS: f32 = 7.0;
const FADE_SECS: f32 = 3.0;
const FAN_FPS: f32 = 20.0;
const RECONNECT_BACKOFF: Duration = Duration::from_secs(5);
const RAW_SILENCE_THRESHOLD: f32 = 0.02;
const RAW_PEAK_DECAY: f32 = 0.95;

#[derive(Clone, Copy, Debug, Default)]
struct ReactiveState {
    transition: f32,
    accent: vibe_common::RGBColor,
    saturation: f32,
    intensity: f32,
}

#[derive(Clone, Copy, Debug)]
struct RgbToggles {
    audio_reactive: bool,
    album_art: bool,
}

impl Default for RgbToggles {
    // Defaults both RGB reactive toggles to enabled when config is absent.
    fn default() -> Self {
        RgbToggles {
            audio_reactive: true,
            album_art: true,
        }
    }
}

// Loads RGB effect toggles from ~/.cache/vibe_rgb_toggles.json.
fn load_toggles() -> RgbToggles {
    let path = PathBuf::from(shellexpand::tilde(TOGGLES_FILE).to_string());
    load_toggles_from(&path)
}

// Parses RGB toggles from a JSON file, defaulting to enabled on any error.
fn load_toggles_from(path: &Path) -> RgbToggles {
    let Ok(text) = std::fs::read_to_string(path) else {
        return RgbToggles::default();
    };
    let Ok(json) = serde_json::from_str::<serde_json::Value>(&text) else {
        return RgbToggles::default();
    };
    RgbToggles {
        audio_reactive: json
            .get("audioReactive")
            .and_then(|v| v.as_bool())
            .unwrap_or(true),
        album_art: json
            .get("albumArt")
            .and_then(|v| v.as_bool())
            .unwrap_or(true),
    }
}

#[tokio::main]
async fn main() -> vibe_common::Result<()> {
    let state_path = PathBuf::from(shellexpand::tilde(STATE_FILE).to_string());

    let state = VibeState::load(&state_path).unwrap_or_default();
    let (accent, time_accent) = state.get_colors().unwrap_or((
        vibe_common::RGBColor::new(142, 166, 255),
        vibe_common::RGBColor::new(167, 139, 250),
    ));
    let (accent, time_accent) = (
        vibe_common::vibrant(accent),
        vibe_common::vibrant(time_accent),
    );

    let anim = AnimationState::new(accent, time_accent);

    // Polls vibe_rgb_state.json at 1 Hz and broadcasts color updates.
    let (color_tx, mut color_rx) =
        watch::channel::<Option<(vibe_common::RGBColor, vibe_common::RGBColor)>>(None);
    {
        let state_path_w = state_path.clone();
        tokio::spawn(async move {
            let mut last_mtime: Option<SystemTime> = std::fs::metadata(&state_path_w)
                .and_then(|m| m.modified())
                .ok();
            loop {
                sleep(Duration::from_secs(1)).await;
                if let Ok(meta) = std::fs::metadata(&state_path_w) {
                    if let Ok(mtime) = meta.modified() {
                        if Some(mtime) != last_mtime {
                            if let Ok(s) = VibeState::load(&state_path_w) {
                                if let Ok((a, ta)) = s.get_colors() {
                                    last_mtime = Some(mtime);
                                    let _ = color_tx.send(Some((
                                        vibe_common::vibrant(a),
                                        vibe_common::vibrant(ta),
                                    )));
                                }
                            }
                        }
                    }
                }
            }
        });
    }

    // Loads initial vibe_media_state.json and polls at 1 Hz for updates.
    let media_state_path = PathBuf::from(shellexpand::tilde(MEDIA_STATE_FILE).to_string());
    let initial_media = vibe_common::MediaState::load(&media_state_path).unwrap_or_default();
    let (media_tx, media_rx) = watch::channel::<vibe_common::MediaState>(initial_media);
    {
        tokio::spawn(async move {
            let mut last_mtime: Option<SystemTime> = std::fs::metadata(&media_state_path)
                .and_then(|m| m.modified())
                .ok();
            loop {
                sleep(Duration::from_secs(1)).await;
                if let Ok(meta) = std::fs::metadata(&media_state_path) {
                    if let Ok(mtime) = meta.modified() {
                        if Some(mtime) != last_mtime {
                            if let Ok(s) = vibe_common::MediaState::load(&media_state_path) {
                                last_mtime = Some(mtime);
                                let _ = media_tx.send(s);
                            }
                        }
                    }
                }
            }
        });
    }

    let (reactive_tx, reactive_rx) = watch::channel::<ReactiveState>(ReactiveState::default());
    tokio::spawn(media_reactive_task(media_rx.clone(), reactive_tx));

    // Polls RGB toggle flags every 2 seconds.
    let (toggles_tx, toggles_rx) = watch::channel::<RgbToggles>(load_toggles());
    tokio::spawn(async move {
        let mut tick = interval(Duration::from_secs(2));
        tick.set_missed_tick_behavior(MissedTickBehavior::Skip);
        loop {
            tick.tick().await;
            let _ = toggles_tx.send(load_toggles());
        }
    });

    // Spawns OpenLinkHub fan RGB sync task.
    let fan_anim = anim.clone();
    let fan_color_rx = color_rx.clone();
    let fan_reactive_rx = reactive_rx.clone();
    let fan_toggles_rx = toggles_rx.clone();
    tokio::spawn(async move {
        fan_thread(fan_anim, fan_color_rx, fan_reactive_rx, fan_toggles_rx).await;
    });

    // Spawns Govee LAN lamp sync task.
    let govee_anim = anim.clone();
    let govee_color_rx = color_rx.clone();
    let govee_reactive_rx = reactive_rx.clone();
    let govee_toggles_rx = toggles_rx.clone();
    tokio::spawn(async move {
        govee_thread(govee_anim, govee_color_rx, govee_reactive_rx, govee_toggles_rx).await;
    });

    // Spawns ckb-next-daemon RGB sync task (Corsair ST100 headset stand).
    let ckb_anim = anim.clone();
    let ckb_color_rx = color_rx.clone();
    let ckb_reactive_rx = reactive_rx.clone();
    let ckb_toggles_rx = toggles_rx.clone();
    tokio::spawn(async move {
        ckb_thread(ckb_anim, ckb_color_rx, ckb_reactive_rx, ckb_toggles_rx).await;
    });

    // Drives OpenRGB main server controllers (RAM/GPU/motherboard).
    let mut main_client: Option<vibe_common::openrgb::OpenRGBClient> = None;
    let mut ram_gpu_devs: Vec<u8> = Vec::new();
    let mut modes_set = false;
    let mut last_color: Option<vibe_common::RGBColor> = None;

    loop {
        if main_client.is_none() {
            match timeout(
                Duration::from_secs(3),
                vibe_common::openrgb::OpenRGBClient::connect(MAIN_PORT, MAIN_PROTOCOL_VERSION),
            )
            .await
            {
                Ok(Ok(client)) => {
                    let count = client.controller_count();
                    ram_gpu_devs = (0..count.min(u8::MAX as usize) as u8).collect();
                    eprintln!("[vibe-rgb] Connected: {} controller(s) on main server", count);
                    main_client = Some(client);
                    modes_set = false;
                    last_color = None;
                }
                Ok(Err(e)) => {
                    eprintln!("[vibe-rgb] Main connection failed: {}", e);
                    sleep(RECONNECT_BACKOFF).await;
                    continue;
                }
                Err(_) => {
                    eprintln!("[vibe-rgb] Main connect() timed out after 3s");
                    sleep(RECONNECT_BACKOFF).await;
                    continue;
                }
            }
        }

        if let Some(client) = &mut main_client {
            if !modes_set {
                let mut mode_timed_out = false;
                for &dev_id in &ram_gpu_devs {
                    match timeout(Duration::from_secs(2), client.set_device_mode(dev_id, "direct")).await {
                        Ok(Ok(())) => {}
                        Ok(Err(e)) => {
                            eprintln!("[vibe-rgb] Failed to set mode for device {}: {}", dev_id, e);
                        }
                        Err(_) => {
                            eprintln!("[vibe-rgb] Main set_device_mode timed out, dropping connection");
                            mode_timed_out = true;
                            break;
                        }
                    }
                }
                if mode_timed_out {
                    main_client = None;
                    modes_set = false;
                    last_color = None;
                    sleep(RECONNECT_BACKOFF).await;
                    continue;
                }
                modes_set = true;
                sleep(Duration::from_millis(150)).await;
            }

            if color_rx.has_changed().unwrap_or(false) {
                if let Some((new_accent, new_time_accent)) = *color_rx.borrow_and_update() {
                    anim.update_colors(new_accent, new_time_accent);
                }
            }

            let color = anim.current_color(CYCLE_SECS, STEP_SECS, FADE_SECS);
            let reactive = *reactive_rx.borrow();
            let toggles = *toggles_rx.borrow();
            let color = apply_media_reactive(
                color,
                reactive.accent,
                reactive.saturation,
                reactive.transition,
                reactive.intensity,
                toggles.audio_reactive,
                toggles.album_art,
            );
            if last_color != Some(color) {
                let mut send_failed = false;
                for &dev_id in &ram_gpu_devs {
                    match timeout(Duration::from_secs(2), client.set_device_color(dev_id, color)).await {
                        Ok(Ok(())) => {}
                        Ok(Err(e)) => {
                            eprintln!("[vibe-rgb] Failed to set color for device {}: {}", dev_id, e);
                            main_client = None;
                            modes_set = false;
                            last_color = None;
                            send_failed = true;
                            sleep(Duration::from_secs(1)).await;
                            break;
                        }
                        Err(_) => {
                            eprintln!("[vibe-rgb] Main set_device_color timed out, dropping connection");
                            main_client = None;
                            modes_set = false;
                            last_color = None;
                            send_failed = true;
                            sleep(RECONNECT_BACKOFF).await;
                            break;
                        }
                    }
                }
                if !send_failed {
                    last_color = Some(color);
                }
            }
        }

        sleep(Duration::from_millis(50)).await;
    }
}

// Drives the Corsair iCUE LINK fan hub through OpenLinkHub's OpenRGB bridge.
async fn fan_thread(
    anim: AnimationState,
    mut color_rx: watch::Receiver<Option<(vibe_common::RGBColor, vibe_common::RGBColor)>>,
    reactive_rx: watch::Receiver<ReactiveState>,
    toggles_rx: watch::Receiver<RgbToggles>,
) {
    let interval_ms = (1000.0 / FAN_FPS) as u64;
    let mut tick = interval(Duration::from_millis(interval_ms));
    tick.set_missed_tick_behavior(MissedTickBehavior::Skip);

    let mut client: Option<vibe_common::openrgb::OpenRGBClient> = None;
    let mut fan_device: Option<u8> = None;
    let mut modes_set = false;
    let mut last_color: Option<vibe_common::RGBColor> = None;
    let mut logged_disconnect = false;

    loop {
        tick.tick().await;

        if color_rx.has_changed().unwrap_or(false) {
            if let Some((new_accent, new_time_accent)) = *color_rx.borrow_and_update() {
                anim.update_colors(new_accent, new_time_accent);
            }
        }

        if client.is_none() {
            let connect_result = timeout(
                Duration::from_secs(3),
                vibe_common::openrgb::OpenRGBClient::connect(FANS_PORT, FANS_PROTOCOL_VERSION),
            )
            .await;
            let connect_result = match connect_result {
                Ok(r) => r,
                Err(_) => {
                    if !logged_disconnect {
                        eprintln!("[vibe-rgb] Fan connect() timed out after 3s");
                        logged_disconnect = true;
                    }
                    sleep(RECONNECT_BACKOFF).await;
                    continue;
                }
            };
            match connect_result {
                Ok(c) => {
                    match c.find_controller_by_name(FAN_DEVICE_NAME) {
                        Some(id) => {
                            eprintln!(
                                "[vibe-rgb] Fan bridge connected, {} controller(s), '{}' id {}",
                                c.controller_count(),
                                FAN_DEVICE_NAME,
                                id
                            );
                            fan_device = Some(id);
                            client = Some(c);
                            modes_set = false;
                            logged_disconnect = false;
                        }
                        None => {
                            if !logged_disconnect {
                                eprintln!(
                                    "[vibe-rgb] Fan hub '{}' not yet enumerated; retrying",
                                    FAN_DEVICE_NAME
                                );
                                logged_disconnect = true;
                            }
                            sleep(RECONNECT_BACKOFF).await;
                            continue;
                        }
                    }
                }
                Err(e) => {
                    if !logged_disconnect {
                        eprintln!("[vibe-rgb] Fan connection failed: {}", e);
                        logged_disconnect = true;
                    }
                    sleep(RECONNECT_BACKOFF).await;
                    continue;
                }
            }
        }

        let (Some(c), Some(dev)) = (&mut client, fan_device) else {
            continue;
        };

        if !modes_set {
            match timeout(Duration::from_secs(2), c.set_device_mode(dev, "direct")).await {
                Ok(Ok(())) => eprintln!("[vibe-rgb] Fan device {} set to direct mode", dev),
                Ok(Err(e)) => eprintln!("[vibe-rgb] Fan mode init failed: {}", e),
                Err(_) => {
                    eprintln!("[vibe-rgb] Fan set_device_mode timed out, dropping connection");
                    client = None;
                    fan_device = None;
                    modes_set = false;
                    sleep(RECONNECT_BACKOFF).await;
                    continue;
                }
            }
            modes_set = true;
        }

        let color = anim.current_color(CYCLE_SECS, STEP_SECS, FADE_SECS);
        let reactive = *reactive_rx.borrow();
        let toggles = *toggles_rx.borrow();
        let color = apply_media_reactive(
            color,
            reactive.accent,
            reactive.saturation,
            reactive.transition,
            reactive.intensity,
            toggles.audio_reactive,
            toggles.album_art,
        );
        if last_color != Some(color) {
            match timeout(Duration::from_secs(2), c.set_device_color(dev, color)).await {
                Ok(Ok(())) => last_color = Some(color),
                Ok(Err(e)) => {
                    eprintln!("[vibe-rgb] Fan color set failed: {}", e);
                    client = None;
                    fan_device = None;
                    modes_set = false;
                    last_color = None;
                    sleep(RECONNECT_BACKOFF).await;
                }
                Err(_) => {
                    eprintln!("[vibe-rgb] Fan set_device_color timed out, dropping connection");
                    client = None;
                    fan_device = None;
                    modes_set = false;
                    last_color = None;
                    sleep(RECONNECT_BACKOFF).await;
                }
            }
        }
    }
}

// Drives a Govee LAN lamp with the shared vibe and reactive color signal.
async fn govee_thread(
    anim: AnimationState,
    mut color_rx: watch::Receiver<Option<(vibe_common::RGBColor, vibe_common::RGBColor)>>,
    reactive_rx: watch::Receiver<ReactiveState>,
    toggles_rx: watch::Receiver<RgbToggles>,
) {
    let mut tick = interval(Duration::from_millis(50));
    tick.set_missed_tick_behavior(MissedTickBehavior::Skip);
    let mut client: Option<vibe_common::govee::GoveeClient> = None;
    let mut last_color: Option<vibe_common::RGBColor> = None;
    let mut logged_disconnect = false;
    let mut cache_is_stale = false;

    loop {
        tick.tick().await;

        if color_rx.has_changed().unwrap_or(false) {
            if let Some((new_accent, new_time_accent)) = *color_rx.borrow_and_update() {
                anim.update_colors(new_accent, new_time_accent);
            }
        }

        if client.is_none() {
            let connect_result = if cache_is_stale {
                vibe_common::govee::GoveeClient::discover().await
            } else {
                vibe_common::govee::GoveeClient::connect_cached().await
            };
            match connect_result {
                Ok(c) => {
                    eprintln!("[vibe-rgb] Govee lamp connected");
                    client = Some(c);
                    logged_disconnect = false;
                    cache_is_stale = false;
                }
                Err(e) => {
                    if !logged_disconnect {
                        eprintln!("[vibe-rgb] Govee connection failed: {}", e);
                        logged_disconnect = true;
                    }
                    sleep(RECONNECT_BACKOFF).await;
                    continue;
                }
            }
        }

        let Some(c) = &client else { continue };

        let color = anim.current_color(CYCLE_SECS, STEP_SECS, FADE_SECS);
        let reactive = *reactive_rx.borrow();
        let toggles = *toggles_rx.borrow();
        let color = apply_media_reactive(
            color,
            reactive.accent,
            reactive.saturation,
            reactive.transition,
            reactive.intensity,
            toggles.audio_reactive,
            toggles.album_art,
        );
        if last_color != Some(color) {
            match c.set_color(color.r, color.g, color.b).await {
                Ok(()) => last_color = Some(color),
                Err(e) => {
                    eprintln!("[vibe-rgb] Govee set_color failed: {}", e);
                    client = None;
                    last_color = None;
                    cache_is_stale = true;
                    sleep(RECONNECT_BACKOFF).await;
                }
            }
        }
    }
}

// Parses ckb0/connected lines and returns device paths matching RGB models.
fn parse_ckb_connected(text: &str) -> Vec<(PathBuf, String)> {
    text.lines()
        .filter_map(|line| {
            let trimmed = line.trim();
            if trimmed.is_empty() {
                return None;
            }
            let mut parts = trimmed.splitn(3, ' ');
            let dev_path = parts.next()?;
            let _serial = parts.next()?;
            let model = parts.next().unwrap_or("").trim();
            if !dev_path.starts_with("/dev/input/ckb") || model.is_empty() {
                return None;
            }
            Some((PathBuf::from(dev_path), model.to_string()))
        })
        .collect()
}

// Formats a ckb-next daemon RGB command setting all LEDs to one color.
fn format_ckb_rgb(color: vibe_common::RGBColor) -> String {
    format!("rgb {:02x}{:02x}{:02x}\n", color.r, color.g, color.b)
}

// Discovers connected ckb-next devices with RGB support and opens cmd FIFOs.
fn open_ckb_rgb_devices() -> Vec<(String, std::fs::File)> {
    let Ok(text) = std::fs::read_to_string(CKB_CONNECTED_FILE) else {
        return Vec::new();
    };
    let mut handles = Vec::new();
    for (dev_dir, model) in parse_ckb_connected(&text) {
        let features = std::fs::read_to_string(dev_dir.join("features")).unwrap_or_default();
        if !features.split_whitespace().any(|f| f == "rgb") {
            continue;
        }
        let cmd_path = dev_dir.join("cmd");
        match OpenOptions::new()
            .write(true)
            .custom_flags(O_NONBLOCK)
            .open(&cmd_path)
        {
            Ok(mut file) => {
                if file.write_all(b"active\nrgb on\n").is_ok() {
                    handles.push((model, file));
                }
            }
            Err(e) => {
                eprintln!(
                    "[vibe-rgb] Failed to open ckb FIFO {}: {}",
                    cmd_path.display(),
                    e
                );
            }
        }
    }
    handles
}

// Drives ckb-next RGB devices (such as Corsair ST100) via their cmd FIFOs.
async fn ckb_thread(
    anim: AnimationState,
    mut color_rx: watch::Receiver<Option<(vibe_common::RGBColor, vibe_common::RGBColor)>>,
    reactive_rx: watch::Receiver<ReactiveState>,
    toggles_rx: watch::Receiver<RgbToggles>,
) {
    let mut tick = interval(Duration::from_millis(50));
    tick.set_missed_tick_behavior(MissedTickBehavior::Skip);
    let mut devices: Vec<(String, std::fs::File)> = Vec::new();
    let mut last_color: Option<vibe_common::RGBColor> = None;
    let mut logged_missing = false;

    loop {
        tick.tick().await;

        if color_rx.has_changed().unwrap_or(false) {
            if let Some((new_accent, new_time_accent)) = *color_rx.borrow_and_update() {
                anim.update_colors(new_accent, new_time_accent);
            }
        }

        if devices.is_empty() {
            devices = open_ckb_rgb_devices();
            if devices.is_empty() {
                if !logged_missing {
                    eprintln!("[vibe-rgb] No ckb-next RGB devices connected; retrying");
                    logged_missing = true;
                }
                sleep(RECONNECT_BACKOFF).await;
                continue;
            }
            for (model, _) in &devices {
                eprintln!("[vibe-rgb] Connected ckb-next RGB device: {}", model);
            }
            logged_missing = false;
            last_color = None;
        }

        let color = anim.current_color(CYCLE_SECS, STEP_SECS, FADE_SECS);
        let reactive = *reactive_rx.borrow();
        let toggles = *toggles_rx.borrow();
        let color = apply_media_reactive(
            color,
            reactive.accent,
            reactive.saturation,
            reactive.transition,
            reactive.intensity,
            toggles.audio_reactive,
            toggles.album_art,
        );

        if last_color != Some(color) {
            let cmd = format_ckb_rgb(color);
            let mut failed = false;
            for (model, file) in &mut devices {
                match file.write_all(cmd.as_bytes()) {
                    Ok(()) => {}
                    Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {}
                    Err(e) => {
                        eprintln!("[vibe-rgb] ckb-next write failed for {}: {}", model, e);
                        failed = true;
                        break;
                    }
                }
            }
            if failed {
                devices.clear();
                last_color = None;
                sleep(RECONNECT_BACKOFF).await;
            } else {
                last_color = Some(color);
            }
        }
    }
}

// Updates a decaying peak of raw cava audio samples to detect silence.
fn update_signal_presence(raw_peak: &mut f32, max_sample_this_tick: f32) -> bool {
    *raw_peak = (*raw_peak * RAW_PEAK_DECAY).max(max_sample_this_tick);
    *raw_peak > RAW_SILENCE_THRESHOLD
}

// Steps the media blend transition toward 1.0 (playing) or 0.0 (paused).
fn step_transition(current: f32, playing: bool, step: f32) -> f32 {
    let target = if playing { 1.0 } else { 0.0 };
    if current < target {
        (current + step).min(target)
    } else {
        (current - step).max(target)
    }
}

// Applies album-art hue blending and audio-reactive brightness pulsing.
fn apply_media_reactive(
    base: vibe_common::RGBColor,
    accent: vibe_common::RGBColor,
    saturation: f32,
    transition: f32,
    intensity: f32,
    audio_reactive: bool,
    album_art: bool,
) -> vibe_common::RGBColor {
    let hue_base = if album_art && transition > 0.0 {
        let blended = vibe_common::blend_weighted(base, accent, saturation);
        vibe_common::lerp(base, blended, transition)
    } else {
        base
    };
    let pulse_factor = if audio_reactive {
        1.0 + (intensity - 0.5) * 2.0 * PULSE_DEPTH
    } else {
        1.0
    };
    vibe_common::scale_value(hue_base, pulse_factor)
}

// Spawns a supervised cava child process returning its handle and line reader.
fn spawn_cava(cava_path: &Path) -> Option<(Child, Lines<BufReader<ChildStdout>>)> {
    match Command::new("cava")
        .arg("-p")
        .arg(cava_path)
        .stdout(std::process::Stdio::piped())
        .kill_on_drop(true)
        .spawn()
    {
        Ok(mut child) => {
            let stdout = child.stdout.take()?;
            Some((child, BufReader::new(stdout).lines()))
        }
        Err(e) => {
            eprintln!("[vibe-rgb] failed to spawn cava for RGB reactivity: {}", e);
            None
        }
    }
}

// Tracks media transition and supervised cava audio intensity at 20 Hz.
async fn media_reactive_task(
    media_rx: watch::Receiver<vibe_common::MediaState>,
    reactive_tx: watch::Sender<ReactiveState>,
) {
    let mut state = ReactiveState::default();
    let step = (REACTIVE_TICK_MS as f32) / TRANSITION_FULL_MS;
    let mut tick = interval(Duration::from_millis(REACTIVE_TICK_MS));
    tick.set_missed_tick_behavior(MissedTickBehavior::Skip);

    let mut level_min: f32 = 0.0;
    let mut level_max: f32 = 0.3;
    let mut raw_peak: f32 = 0.0;

    let cava_path = PathBuf::from(shellexpand::tilde(CAVA_RGB_CONFIG).to_string());
    let mut cava_proc = spawn_cava(&cava_path);
    let mut next_cava_spawn = Instant::now() + RECONNECT_BACKOFF;

    loop {
        if cava_proc.is_none() && Instant::now() >= next_cava_spawn {
            cava_proc = spawn_cava(&cava_path);
            if cava_proc.is_none() {
                next_cava_spawn = Instant::now() + RECONNECT_BACKOFF;
            }
        }

        let media = media_rx.borrow().clone();

        let mut max_sample_this_tick: f32 = 0.0;
        let mut cava_ended = false;
        if let Some((_, lines)) = &mut cava_proc {
            for _ in 0..16 {
                match timeout(Duration::from_millis(1), lines.next_line()).await {
                    Ok(Ok(Some(line))) => {
                        if let Some(raw) = line.split(';').next() {
                            if let Ok(val) = raw.trim().parse::<f32>() {
                                let sample = (val / 100.0).clamp(0.0, 1.0);
                                max_sample_this_tick = max_sample_this_tick.max(sample);
                                level_max = (level_max * 0.995).max(sample);
                                level_min = (level_min + 0.001).min(sample);
                                let normalized = ((sample - level_min)
                                    / (level_max - level_min).max(0.05))
                                .clamp(0.0, 1.0);
                                state.intensity = state.intensity * (1.0 - INTENSITY_EMA_ALPHA)
                                    + normalized * INTENSITY_EMA_ALPHA;
                            }
                        }
                    }
                    Err(_) => break,
                    Ok(Ok(None)) => {
                        eprintln!("[vibe-rgb] cava exited; scheduling respawn");
                        cava_ended = true;
                        break;
                    }
                    Ok(Err(e)) => {
                        eprintln!("[vibe-rgb] cava read error ({}); scheduling respawn", e);
                        cava_ended = true;
                        break;
                    }
                }
            }
        }
        if cava_ended {
            if let Some((mut child, _)) = cava_proc.take() {
                let _ = child.kill().await;
                let _ = child.wait().await;
            }
            next_cava_spawn = Instant::now() + RECONNECT_BACKOFF;
        }

        state.transition = step_transition(state.transition, media.playing, step);
        if let Some(c) = vibe_common::RGBColor::from_hex(&media.accent) {
            state.accent = c;
        }
        state.saturation = media.saturation;
        if !update_signal_presence(&mut raw_peak, max_sample_this_tick) {
            state.intensity = 0.5;
        }

        let _ = reactive_tx.send(state);
        tick.tick().await;
    }
}

#[cfg(test)]
mod media_reactive_tests {
    use super::*;

    #[test]
    fn test_update_signal_presence_true_for_loud_sample() {
        let mut raw_peak = 0.0_f32;
        assert!(update_signal_presence(&mut raw_peak, 0.9));
    }

    #[test]
    fn test_update_signal_presence_true_for_quiet_but_nonzero_sample() {
        let mut raw_peak = 0.0_f32;
        assert!(update_signal_presence(
            &mut raw_peak,
            RAW_SILENCE_THRESHOLD + 0.01
        ));
    }

    #[test]
    fn test_update_signal_presence_false_immediately_for_zero_sample() {
        let mut raw_peak = 0.0_f32;
        assert!(!update_signal_presence(&mut raw_peak, 0.0));
    }

    #[test]
    fn test_update_signal_presence_stays_true_briefly_after_a_loud_hit_then_decays_false() {
        let mut raw_peak = 0.0_f32;
        assert!(update_signal_presence(&mut raw_peak, 1.0));
        assert!(update_signal_presence(&mut raw_peak, 0.0));
        let mut present = true;
        for _ in 0..100 {
            present = update_signal_presence(&mut raw_peak, 0.0);
        }
        assert!(!present);
    }

    #[test]
    fn test_step_transition_toward_playing_increases() {
        let next = step_transition(0.0, true, 0.05);
        assert!(next > 0.0 && next <= 0.05 + 0.001);
    }

    #[test]
    fn test_step_transition_toward_stopped_decreases() {
        let next = step_transition(1.0, false, 0.05);
        assert!((1.0 - 0.05 - 0.001..1.0).contains(&next));
    }

    #[test]
    fn test_step_transition_clamps_at_bounds() {
        assert_eq!(step_transition(0.98, true, 0.05), 1.0);
        assert_eq!(step_transition(0.02, false, 0.05), 0.0);
    }

    #[test]
    fn test_apply_media_reactive_pulses_even_with_zero_transition() {
        let base = vibe_common::RGBColor::new(100, 100, 100);
        let accent = vibe_common::RGBColor::new(255, 0, 0);
        let result = apply_media_reactive(base, accent, 1.0, 0.0, 1.0, true, true);
        let (h_base, _, v_base) = vibe_common::rgb_to_hsv(base);
        let (h_result, _, v_result) = vibe_common::rgb_to_hsv(result);
        assert!((h_base - h_result).abs() < 1.0);
        assert!(v_result > v_base);
    }

    #[test]
    fn test_apply_media_reactive_blends_hue_when_transition_positive() {
        let base = vibe_common::RGBColor::new(100, 100, 100);
        let accent = vibe_common::RGBColor::new(255, 0, 0);
        let result = apply_media_reactive(base, accent, 1.0, 1.0, 0.5, true, true);
        let expected = vibe_common::blend_weighted(base, accent, 1.0);
        assert_eq!(result, expected);
    }

    #[test]
    fn test_apply_media_reactive_neutral_intensity_no_pulse_shift() {
        let base = vibe_common::RGBColor::new(100, 100, 100);
        let accent = vibe_common::RGBColor::new(255, 0, 0);
        let with_pulse_neutral = apply_media_reactive(base, accent, 1.0, 1.0, 0.5, true, true);
        let (_, _, v) = vibe_common::rgb_to_hsv(with_pulse_neutral);
        let (_, _, v_blend_only) =
            vibe_common::rgb_to_hsv(vibe_common::blend_weighted(base, accent, 1.0));
        assert!((v - v_blend_only).abs() < 0.01);
    }

    #[test]
    fn test_apply_media_reactive_full_vs_zero_intensity_differ() {
        let base = vibe_common::RGBColor::new(100, 100, 100);
        let accent = vibe_common::RGBColor::new(255, 0, 0);
        let full = apply_media_reactive(base, accent, 1.0, 1.0, 1.0, true, true);
        let low = apply_media_reactive(base, accent, 1.0, 1.0, 0.0, true, true);
        let (_, _, v_full) = vibe_common::rgb_to_hsv(full);
        let (_, _, v_low) = vibe_common::rgb_to_hsv(low);
        assert!(v_full > v_low);
    }

    #[test]
    fn test_apply_media_reactive_audio_reactive_false_keeps_pulse_neutral() {
        let base = vibe_common::RGBColor::new(100, 100, 100);
        let accent = vibe_common::RGBColor::new(255, 0, 0);
        let result = apply_media_reactive(base, accent, 1.0, 0.0, 1.0, false, true);
        let (_, _, v_base) = vibe_common::rgb_to_hsv(base);
        let (_, _, v_result) = vibe_common::rgb_to_hsv(result);
        assert!((v_base - v_result).abs() < 0.01);
    }

    #[test]
    fn test_apply_media_reactive_album_art_false_suppresses_hue_blend() {
        let base = vibe_common::RGBColor::new(100, 100, 100);
        let accent = vibe_common::RGBColor::new(255, 0, 0);
        let result = apply_media_reactive(base, accent, 1.0, 1.0, 0.5, true, false);
        let (h_base, _, _) = vibe_common::rgb_to_hsv(base);
        let (h_result, _, _) = vibe_common::rgb_to_hsv(result);
        assert!((h_base - h_result).abs() < 1.0);
    }

    #[test]
    fn test_load_toggles_from_missing_file_fails_open() {
        let path = std::path::PathBuf::from("/tmp/vibe_rgb_toggles_test_missing_nonexistent.json");
        let _ = std::fs::remove_file(&path);
        let toggles = load_toggles_from(&path);
        assert!(toggles.audio_reactive);
        assert!(toggles.album_art);
    }

    #[test]
    fn test_load_toggles_from_malformed_json_fails_open() {
        let path = std::path::PathBuf::from("/tmp/vibe_rgb_toggles_test_malformed.json");
        std::fs::write(&path, "{ this is not valid json ").unwrap();
        let toggles = load_toggles_from(&path);
        let _ = std::fs::remove_file(&path);
        assert!(toggles.audio_reactive);
        assert!(toggles.album_art);
    }

    #[test]
    fn test_parse_ckb_connected_and_format_rgb() {
        let raw = "/dev/input/ckb1 2A70020587A429AF09067D5AC31B00F5 Corsair ST100 LED Driver\n";
        let parsed = parse_ckb_connected(raw);
        assert_eq!(parsed.len(), 1);
        assert_eq!(parsed[0].0, PathBuf::from("/dev/input/ckb1"));
        assert_eq!(parsed[0].1, "Corsair ST100 LED Driver");
        assert_eq!(
            format_ckb_rgb(vibe_common::RGBColor::new(0x89, 0xb4, 0xfa)),
            "rgb 89b4fa\n"
        );
    }
}

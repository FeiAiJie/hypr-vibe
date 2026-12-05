use chrono::{Local, Timelike};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Instant, SystemTime};
use tokio::time::{interval, Duration};
use vibe_common::atomic_write;

const AUTO_UPDATE_INTERVAL: u64 = 1800;

// Resolves sibling scripts directory from current_exe or ~/.config fallback.
fn resolve_scripts_dir() -> PathBuf {
    std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(Path::to_path_buf))
        .unwrap_or_else(|| PathBuf::from(shellexpand::tilde("~/.config/hypr/scripts").to_string()))
}

// Polls weather/time and current_vibe changes to trigger vibe-manager.
#[tokio::main]
async fn main() {
    let cache_dir = PathBuf::from(shellexpand::tilde("~/.cache").to_string());
    let current_vibe_file = cache_dir.join("current_vibe");
    let vibe_tracker_file = cache_dir.join("vibe_tracker.txt");
    let scripts_dir = resolve_scripts_dir();

    let mut last_auto_update = Instant::now();
    let mut last_missing_fetch: Option<Instant> = None;
    let mut ticker = interval(Duration::from_secs(5));
    let mut last_vibe_mtime: Option<SystemTime> = None;
    let mut pending_resume_notify = false;
    let mut last_known_weather: Option<String> = std::fs::read_to_string(&current_vibe_file)
        .ok()
        .and_then(|s| extract_weather_prefix(&s));

    eprintln!("[vibe-engine] Starting");

    loop {
        ticker.tick().await;

        // Refreshes vibe automatically every 30 minutes unless overridden.
        let override_path = cache_dir.join("vibe_manual_override");
        let is_overridden = override_path.exists();
        if is_overridden {
            pending_resume_notify = true;
        }
        if last_auto_update.elapsed().as_secs() >= AUTO_UPDATE_INTERVAL && !is_overridden {
            let weather = match fetch_weather().await {
                Some(w) => {
                    last_known_weather = Some(w.clone());
                    w
                }
                None => last_known_weather
                    .clone()
                    .unwrap_or_else(|| "clear".to_string()),
            };
            let auto_vibe = format!("{}-{}", weather, get_time_period());
            if let Err(e) = atomic_write(&current_vibe_file, &auto_vibe) {
                eprintln!("[vibe-engine] Failed to write current_vibe: {}", e);
            }
            eprintln!("[vibe-engine] Auto-update: {}", auto_vibe);
            if pending_resume_notify {
                notify_auto_resumed(&auto_vibe);
                pending_resume_notify = false;
            }
            last_auto_update = Instant::now();
            last_vibe_mtime = None;
        }

        // Skips re-reading current_vibe when mtime has not changed.
        let current_mtime = std::fs::metadata(&current_vibe_file)
            .and_then(|m| m.modified())
            .ok();
        if current_mtime == last_vibe_mtime && last_vibe_mtime.is_some() {
            continue;
        }

        let current_vibe_raw = match std::fs::read_to_string(&current_vibe_file) {
            Ok(s) => s,
            Err(_) => {
                let can_fetch = last_missing_fetch
                    .map(|t| t.elapsed().as_secs() >= 60)
                    .unwrap_or(true);
                let weather = if can_fetch {
                    last_missing_fetch = Some(Instant::now());
                    match fetch_weather().await {
                        Some(w) => {
                            last_known_weather = Some(w.clone());
                            w
                        }
                        None => last_known_weather
                            .clone()
                            .unwrap_or_else(|| "clear".to_string()),
                    }
                } else {
                    last_known_weather
                        .clone()
                        .unwrap_or_else(|| "clear".to_string())
                };
                let computed = format!("{}-{}", weather, get_time_period());
                let _ = atomic_write(&current_vibe_file, &computed);
                computed
            }
        };
        last_vibe_mtime = std::fs::metadata(&current_vibe_file)
            .and_then(|m| m.modified())
            .ok();

        let current_vibe = current_vibe_raw.trim();
        if let Some(w) = extract_weather_prefix(current_vibe) {
            last_known_weather = Some(w);
        }

        let last_vibe_raw = std::fs::read_to_string(&vibe_tracker_file).unwrap_or_default();
        let last_vibe = last_vibe_raw.trim();

        // Triggers vibe-manager with trimmed vibe name when it changes.
        if !current_vibe.is_empty() && current_vibe != last_vibe {
            let _ = atomic_write(&vibe_tracker_file, current_vibe);
            eprintln!("[vibe-engine] Vibe changed: {} -> {}", last_vibe, current_vibe);
            trigger_vibe_manager(&scripts_dir, current_vibe).await;
        }
    }
}

// Extracts the weather prefix from a "<weather>-<time>" vibe string.
fn extract_weather_prefix(vibe: &str) -> Option<String> {
    let trimmed = vibe.trim();
    let prefix = trimmed.split('-').next()?.trim();
    if prefix.is_empty() {
        None
    } else {
        Some(prefix.to_string())
    }
}

// Maps local clock hour to a time-of-day vibe suffix.
fn get_time_period() -> &'static str {
    let now = Local::now();
    let hour = now.hour() as f32 + now.minute() as f32 / 60.0;

    if (4.5..7.0).contains(&hour) {
        "dawn"
    } else if (7.0..12.0).contains(&hour) {
        "morning"
    } else if (12.0..17.0).contains(&hour) {
        "afternoon"
    } else if (17.0..19.0).contains(&hour) {
        "dusk"
    } else if (19.0..22.0).contains(&hour) {
        "evening"
    } else {
        "night"
    }
}

// Runs weather provider lookups off the async executor thread.
async fn fetch_weather() -> Option<String> {
    tokio::task::spawn_blocking(fetch_weather_blocking)
        .await
        .ok()
        .flatten()
}

// Parses and validates LAT and LON coordinates from weather-vibes.conf text.
fn parse_location_conf(text: &str) -> Option<(String, String)> {
    let mut lat: Option<f64> = None;
    let mut lon: Option<f64> = None;
    for raw_line in text.lines() {
        let line = raw_line.split('#').next().unwrap_or("").trim();
        if let Some(v) = line.strip_prefix("LAT=") {
            let cleaned = v.trim().trim_matches('"').trim_matches('\'');
            if let Ok(val) = cleaned.parse::<f64>() {
                if val.is_finite() && (-90.0..=90.0).contains(&val) {
                    lat = Some(val);
                }
            }
        } else if let Some(v) = line.strip_prefix("LON=") {
            let cleaned = v.trim().trim_matches('"').trim_matches('\'');
            if let Ok(val) = cleaned.parse::<f64>() {
                if val.is_finite() && (-180.0..=180.0).contains(&val) {
                    lon = Some(val);
                }
            }
        }
    }

    match (lat, lon) {
        (Some(lat), Some(lon)) => Some((format!("{lat:.4}"), format!("{lon:.4}"))),
        _ => None,
    }
}

// Reads validated LAT and LON from ~/.config/hypr/weather-vibes.conf.
fn configured_location() -> Option<(String, String)> {
    let conf_path = PathBuf::from(shellexpand::tilde("~/.config/hypr/weather-vibes.conf").to_string());
    let text = std::fs::read_to_string(conf_path).ok()?;
    parse_location_conf(&text)
}

// Tries Open-Meteo first and falls back to HTTPS wttr.in on failure.
fn fetch_weather_blocking() -> Option<String> {
    if let Some(weather) = fetch_weather_open_meteo() {
        return Some(weather);
    }
    eprintln!("[vibe-engine] Open-Meteo unavailable, falling back to wttr.in");
    fetch_weather_wttr()
}

// Queries Open-Meteo current WMO weather code over HTTPS.
fn fetch_weather_open_meteo() -> Option<String> {
    let (lat, lon) = configured_location()?;
    let url = format!(
        "https://api.open-meteo.com/v1/forecast?latitude={}&longitude={}&current=weather_code",
        lat, lon
    );

    let output = Command::new("curl")
        .args(["-sf", "--max-time", "5", &url])
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }

    let json: serde_json::Value = serde_json::from_slice(&output.stdout).ok()?;
    let code = json.get("current")?.get("weather_code")?.as_i64()?;
    Some(map_weather_code(code))
}

// Maps WMO weather codes to vibe weather categories.
fn map_weather_code(code: i64) -> String {
    match code {
        95..=99 => "storm",
        71..=77 | 85 | 86 => "snow",
        51..=57 | 61..=67 | 80..=82 => "rain",
        45 | 48 => "fog",
        3 => "overcast",
        1 | 2 => "cloudy",
        _ => "clear",
    }
    .to_string()
}

// Queries wttr.in current weather condition over HTTPS.
fn fetch_weather_wttr() -> Option<String> {
    let url = match configured_location() {
        Some((lat, lon)) => format!("https://wttr.in/{},{}?format=%C", lat, lon),
        None => "https://wttr.in/?format=%C".to_string(),
    };

    let output = Command::new("curl")
        .args(["-sf", "--max-time", "5", &url])
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }

    let text = String::from_utf8_lossy(&output.stdout);
    let trimmed = text.trim();
    if trimmed.is_empty() {
        return None;
    }
    Some(map_weather(trimmed))
}

// Maps wttr.in condition text to a vibe weather category.
fn map_weather(raw: &str) -> String {
    let lower = raw.to_lowercase();

    if lower.contains("thunder") || lower.contains("storm") {
        "storm"
    } else if lower.contains("blizzard") || lower.contains("sleet") || lower.contains("snow") {
        "snow"
    } else if lower.contains("fog") || lower.contains("mist") || lower.contains("haze") {
        "fog"
    } else if lower.contains("patchy") && (lower.contains("rain") || lower.contains("drizzle")) {
        "overcast"
    } else if lower.contains("shower") || lower.contains("drizzle") || lower.contains("rain") {
        "rain"
    } else if lower.contains("overcast") {
        "overcast"
    } else if lower.contains("cloudy") || lower.contains("partly") {
        "cloudy"
    } else {
        "clear"
    }
    .to_string()
}

// Sends a desktop notification when automatic vibe updates resume.
fn notify_auto_resumed(vibe_name: &str) {
    match tokio::process::Command::new("notify-send")
        .arg("Vibe Auto-Resumed")
        .arg(format!("Now showing: {}", vibe_name))
        .spawn()
    {
        Ok(mut child) => {
            tokio::spawn(async move {
                let _ = child.wait().await;
            });
        }
        Err(e) => eprintln!("[vibe-engine] Failed to spawn notify-send: {}", e),
    }
}

// Spawns vibe-manager asynchronously and reaps the child on exit.
async fn trigger_vibe_manager(scripts_dir: &Path, vibe_name: &str) {
    let manager_path = scripts_dir.join("vibe-manager");
    match tokio::process::Command::new(&manager_path).arg(vibe_name).spawn() {
        Ok(mut child) => {
            tokio::spawn(async move {
                let _ = child.wait().await;
            });
        }
        Err(e) => eprintln!("[vibe-engine] Failed to spawn vibe-manager: {}", e),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn extract_weather_prefix_trims_newlines() {
        assert_eq!(extract_weather_prefix("rain-night\n"), Some("rain".to_string()));
        assert_eq!(extract_weather_prefix("   \n"), None);
    }

    #[test]
    fn map_weather_handles_patchy_fog_and_storm() {
        assert_eq!(map_weather("Patchy rain nearby"), "overcast");
        assert_eq!(map_weather("Patchy fog"), "fog");
        assert_eq!(map_weather("Thunderstorm"), "storm");
        assert_eq!(map_weather("Light rain"), "rain");
    }

    #[test]
    fn parse_location_conf_validates_bounds_and_comments() {
        let valid = "LAT=\"35.6762\" # example\nLON='139.6503'\n";
        assert_eq!(
            parse_location_conf(valid),
            Some(("35.6762".to_string(), "139.6503".to_string()))
        );
        assert_eq!(parse_location_conf("LAT=\"999\"\nLON=\"0\"\n"), None);
    }
}

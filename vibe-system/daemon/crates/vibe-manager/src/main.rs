use clap::Parser;
use std::fs::{File, OpenOptions};
use std::path::{Path, PathBuf};
use tokio::process::Command;
use vibe_common::{atomic_write, VibeState};

struct FontMood {
    name: &'static str,
    body: &'static str,
    heading: &'static str,
    icon_weight: u32,
    icon_fill: u32,
    icon_grade: i32,
}

// Maps weather category to typography and Material Symbols parameters.
fn mood_for_weather(weather: &str) -> FontMood {
    match weather {
        "clear" => FontMood {
            name: "bright", body: "Rubik", heading: "Lexend",
            icon_weight: 400, icon_fill: 0, icon_grade: 0,
        },
        "cloudy" | "overcast" => FontMood {
            name: "calm", body: "Inter", heading: "Manrope",
            icon_weight: 300, icon_fill: 0, icon_grade: -25,
        },
        "rain" | "fog" => FontMood {
            name: "moody", body: "Karla", heading: "Sora",
            icon_weight: 350, icon_fill: 0, icon_grade: 0,
        },
        "snow" => FontMood {
            name: "crisp", body: "Space Grotesk", heading: "Outfit",
            icon_weight: 500, icon_fill: 0, icon_grade: 0,
        },
        "storm" => FontMood {
            name: "dramatic", body: "Archivo", heading: "Bebas Neue",
            icon_weight: 700, icon_fill: 1, icon_grade: 200,
        },
        _ => FontMood {
            name: "bright", body: "Rubik", heading: "Lexend",
            icon_weight: 400, icon_fill: 0, icon_grade: 0,
        },
    }
}

// Softens icon weight slightly for night and evening vibes.
fn adjust_weight_for_time(base_weight: u32, vibe_name: &str) -> u32 {
    if vibe_name.ends_with("-night") || vibe_name.ends_with("-evening") {
        base_weight.saturating_sub(50).max(100)
    } else {
        base_weight
    }
}

// Acquires an advisory file lock to serialize concurrent vibe-manager runs.
fn acquire_manager_lock() -> Option<File> {
    let dir = std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".to_string());
    let lock_path = PathBuf::from(dir).join("vibe-manager.lock");
    let file = OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(false)
        .open(&lock_path)
        .ok()?;
    file.lock().ok()?;
    Some(file)
}

#[derive(Parser)]
#[command(name = "vibe-manager")]
#[command(about = "Vibe orchestrator - applies colors, themes, and effects")]
struct Args {
    // Vibe name (e.g., "clear-morning", "rain-evening").
    vibe_name: String,
}

// Orchestrates palette state, wallpaper pool, UI themes, SDDM, and RGB.
#[tokio::main]
async fn main() -> vibe_common::Result<()> {
    let args = Args::parse();
    let vibe_name = args.vibe_name.trim();
    let _lock = acquire_manager_lock();

    let scripts_dir = std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(Path::to_path_buf))
        .unwrap_or_else(|| PathBuf::from(shellexpand::tilde("~/.config/hypr/scripts").to_string()));
    let cache_dir = PathBuf::from(shellexpand::tilde("~/.cache").to_string());
    let state_file = cache_dir.join("vibe_rgb_state.json");
    let current_vibe_file = cache_dir.join("current_vibe");
    let vibe_tracker_file = cache_dir.join("vibe_tracker.txt");
    let state_json_file = cache_dir.join("vibe_state.json");

    let colors = vibe_common::get_colors(vibe_name);

    let state = VibeState {
        accent: colors.accent.clone(),
        time_accent: colors.time_accent.clone(),
    };
    state.save(&state_file)?;

    // Preserves existing workspace wallpapers while updating palette state.
    let previous_wallpapers = std::fs::read_to_string(&state_json_file)
        .ok()
        .and_then(|s| serde_json::from_str::<serde_json::Value>(&s).ok())
        .and_then(|v| v.get("wallpapers").cloned())
        .unwrap_or_else(|| serde_json::json!({}));
    let weather = vibe_name.split('-').next().unwrap_or(vibe_name);
    let mood = mood_for_weather(weather);
    let icon_weight = adjust_weight_for_time(mood.icon_weight, vibe_name);
    let main_state = serde_json::json!({
        "vibe": vibe_name,
        "timestamp": std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap_or_default()
            .as_secs_f64(),
        "colors": {
            "accent": colors.accent,
            "time_accent": colors.time_accent,
            "background": colors.bg,
            "foreground": colors.fg,
        },
        "wallpapers": previous_wallpapers,
        "fonts": {
            "mood": mood.name,
            "body": mood.body,
            "heading": mood.heading,
            "icon_weight": icon_weight,
            "icon_fill": mood.icon_fill,
            "icon_grade": mood.icon_grade,
        }
    });
    atomic_write(&state_json_file, serde_json::to_string_pretty(&main_state)?)?;

    // Runs vibe helper tools concurrently and logs any failures.
    let pool_bin = scripts_dir.join("vibe-wallpaper-pool");
    let ui_bin = scripts_dir.join("vibe-ui");
    let sddm_bin = scripts_dir.join("sync-sddm-theme.py");
    let pool_args = [vibe_name];
    let ui_args = [
        vibe_name,
        colors.accent.as_str(),
        colors.time_accent.as_str(),
        colors.bg.as_str(),
        colors.fg.as_str(),
    ];
    tokio::join!(
        run_helper(&pool_bin, &pool_args),
        run_helper(&ui_bin, &ui_args),
        run_helper(&sddm_bin, &[]),
    );

    // Writes tracker before current_vibe so vibe-engine never double-fires.
    atomic_write(&vibe_tracker_file, vibe_name)?;
    atomic_write(&current_vibe_file, vibe_name)?;

    ensure_rgb_daemon_running().await;

    Ok(())
}

// Executes a vibe helper binary asynchronously and logs non-zero exit status.
async fn run_helper(bin: &Path, args: &[&str]) {
    match Command::new(bin).args(args).status().await {
        Ok(status) if !status.success() => {
            eprintln!("[vibe-manager] {} exited with {}", bin.display(), status);
        }
        Err(e) => {
            eprintln!("[vibe-manager] failed to run {}: {}", bin.display(), e);
        }
        Ok(_) => {}
    }
}

// Ensures the systemd-managed RGB daemon is active.
async fn ensure_rgb_daemon_running() {
    if let Err(e) = Command::new("systemctl")
        .args(["--user", "start", "vibe-rgb.service"])
        .status()
        .await
    {
        eprintln!("[vibe-manager] failed to start vibe-rgb.service: {}", e);
    }
}

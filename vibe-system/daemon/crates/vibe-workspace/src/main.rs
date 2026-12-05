use clap::Parser;
use std::path::PathBuf;
use std::process::Command;

#[derive(Parser)]
struct Args {
    workspace_id: Option<String>,
}

// Prints the assigned wallpaper path for the requested or active workspace.
fn main() {
    let args = Args::parse();
    let cache_dir = PathBuf::from(shellexpand::tilde("~/.cache").to_string());
    let cache_file = cache_dir.join("vibe_state.json");

    let target_ws = args.workspace_id.unwrap_or_else(get_active_workspace);

    if !cache_file.exists() {
        return;
    }

    if let Ok(content) = std::fs::read_to_string(&cache_file) {
        if let Ok(state) = serde_json::from_str::<serde_json::Value>(&content) {
            if let Some(wallpapers) = state.get("wallpapers").and_then(|v| v.as_object()) {
                if let Some(wallpaper_path) = wallpapers.get(&target_ws).and_then(|v| v.as_str()) {
                    println!("{}", wallpaper_path);
                }
            }
        }
    }
}

// Queries Hyprland for the active workspace ID, falling back to "1".
fn get_active_workspace() -> String {
    let output = Command::new("hyprctl")
        .args(["activeworkspace", "-j"])
        .output();

    match output {
        Ok(out) => {
            let json_str = String::from_utf8_lossy(&out.stdout);
            if let Ok(data) = serde_json::from_str::<serde_json::Value>(&json_str) {
                data.get("id")
                    .and_then(|v| v.as_i64())
                    .filter(|&id| id > 0)
                    .map(|id| id.to_string())
                    .unwrap_or_else(|| "1".to_string())
            } else {
                "1".to_string()
            }
        }
        Err(_) => "1".to_string(),
    }
}

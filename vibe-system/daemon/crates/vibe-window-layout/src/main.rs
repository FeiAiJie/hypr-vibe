use std::path::PathBuf;
use tokio::io::{AsyncBufReadExt, BufReader};
use tokio::net::UnixStream;
use tokio::process::Command;
use tokio::time::{sleep, Duration};

const MASTER_SPLIT: f32 = 0.5;

// Runs the Hyprland IPC reconnect loop for automatic layout adjustments.
#[tokio::main]
async fn main() {
    eprintln!("[vibe-window-layout] Starting window layout daemon");

    loop {
        match listen_hyprland().await {
            Ok(_) => sleep(Duration::from_secs(2)).await,
            Err(e) => {
                eprintln!("[vibe-window-layout] Error: {}", e);
                sleep(Duration::from_secs(5)).await;
            }
        }
    }
}

// Resolves the Hyprland event socket path from XDG_RUNTIME_DIR.
fn hyprland_socket_path(runtime_dir: &str, hyprland_sig: &str) -> PathBuf {
    PathBuf::from(runtime_dir)
        .join("hypr")
        .join(hyprland_sig)
        .join(".socket2.sock")
}

// Formats a Hyprland Lua-mode layout dispatcher invocation string.
fn format_layout_dispatch(msg: &str) -> String {
    format!("hl.dsp.layout(\"{}\")", msg)
}

// Matches exact Hyprland IPC events that can alter workspace window counts.
fn is_layout_event(line: &str) -> bool {
    line.starts_with("workspacev2>>")
        || line.starts_with("openwindow>>")
        || line.starts_with("closewindow>>")
        || line.starts_with("movewindowv2>>")
}

// Connects to Hyprland socket2 and reacts to workspace and window events.
async fn listen_hyprland() -> Result<(), Box<dyn std::error::Error>> {
    let runtime_dir = std::env::var("XDG_RUNTIME_DIR")?;
    let hyprland_sig = std::env::var("HYPRLAND_INSTANCE_SIGNATURE")?;
    let socket_path = hyprland_socket_path(&runtime_dir, &hyprland_sig);
    let stream = UnixStream::connect(&socket_path).await?;
    let (reader, _) = stream.into_split();
    let mut reader = BufReader::new(reader);
    let mut line = String::new();

    let mut last_workspace = String::new();
    let mut last_window_count = 0usize;

    loop {
        line.clear();
        let n = reader.read_line(&mut line).await?;
        if n == 0 {
            break;
        }

        if is_layout_event(&line) {
            if let Ok((ws, count)) = get_workspace_info().await {
                if ws != last_workspace || count != last_window_count {
                    apply_layout(&ws, count).await;
                    last_workspace = ws;
                    last_window_count = count;
                }
            }
        }
    }

    Ok(())
}

// Queries active positive workspace ID and window count from Hyprland.
async fn get_workspace_info() -> Result<(String, usize), Box<dyn std::error::Error>> {
    let output = Command::new("hyprctl")
        .args(["activeworkspace", "-j"])
        .output()
        .await?;

    if !output.status.success() {
        return Err("hyprctl activeworkspace failed".into());
    }

    let json_str = String::from_utf8_lossy(&output.stdout);
    let json: serde_json::Value = serde_json::from_str(&json_str)?;

    let workspace_id = json
        .get("id")
        .and_then(|v| v.as_i64())
        .filter(|&id| id > 0)
        .ok_or("No positive workspace ID")?;

    let window_count = json
        .get("windows")
        .and_then(|v| v.as_u64())
        .unwrap_or(0) as usize;

    Ok((format!("{}", workspace_id), window_count))
}

// Reads the active Hyprland general:layout option asynchronously.
async fn active_layout_name() -> Option<String> {
    let output = Command::new("hyprctl")
        .args(["getoption", "general:layout", "-j"])
        .output()
        .await
        .ok()?;
    if !output.status.success() {
        return None;
    }
    let json: serde_json::Value = serde_json::from_slice(&output.stdout).ok()?;
    json.get("str").and_then(|v| v.as_str()).map(str::to_string)
}

// Dispatches layout adjustments matching the active layout and window count.
async fn apply_layout(workspace_id: &str, window_count: usize) {
    let layout = active_layout_name()
        .await
        .unwrap_or_else(|| "dwindle".to_string());
    match (layout.as_str(), window_count) {
        ("dwindle", 2) => {
            if let Err(e) = hyprctl_layout(&format!("splitratio exact {}", MASTER_SPLIT)).await {
                eprintln!("[vibe-window-layout] ws {} error: {}", workspace_id, e);
            }
        }
        ("master", 2) => {
            if let Err(e) = hyprctl_layout(&format!("mfact exact {}", MASTER_SPLIT)).await {
                eprintln!("[vibe-window-layout] ws {} error: {}", workspace_id, e);
            }
        }
        ("master", 3 | 4) => {
            if let Err(e) = hyprctl_layout("orientationright").await {
                eprintln!("[vibe-window-layout] ws {} error: {}", workspace_id, e);
            }
        }
        _ => {}
    }
}

// Runs a Hyprland Lua-mode layout dispatcher and reports non-zero exit status.
async fn hyprctl_layout(msg: &str) -> Result<(), Box<dyn std::error::Error>> {
    let expr = format_layout_dispatch(msg);
    let output = Command::new("hyprctl")
        .args(["dispatch", &expr])
        .output()
        .await?;
    if !output.status.success() {
        let stderr = String::from_utf8_lossy(&output.stderr);
        return Err(format!("hyprctl dispatch '{}' failed: {}", expr, stderr.trim()).into());
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn socket_path_uses_runtime_dir() {
        let p = hyprland_socket_path("/run/user/1001", "sig123");
        assert_eq!(p, PathBuf::from("/run/user/1001/hypr/sig123/.socket2.sock"));
    }

    #[test]
    fn layout_dispatch_uses_lua_syntax_without_double_dispatch() {
        assert_eq!(
            format_layout_dispatch("splitratio exact 0.5"),
            "hl.dsp.layout(\"splitratio exact 0.5\")"
        );
        assert!(!format_layout_dispatch("orientationright").contains("dispatch "));
    }

    #[test]
    fn matches_only_exact_layout_event_prefixes() {
        assert!(is_layout_event("workspacev2>>2,2\n"));
        assert!(is_layout_event("openwindow>>abc,2,kitty,hi\n"));
        assert!(!is_layout_event("windowtitle>>abc,workspace>>2\n"));
    }
}

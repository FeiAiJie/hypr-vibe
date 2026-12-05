use std::path::PathBuf;
use std::process::ExitCode;
use tokio::process::Command;

// Resolves default preset-watcher socket path under XDG_RUNTIME_DIR or UID.
fn default_socket_path() -> String {
    format!(
        "{}/preset-watcher-relay.sock",
        relay_core::default_runtime_dir()
    )
}

// Resolves EasyEffects output preset directory using XDG_DATA_HOME or HOME.
fn watch_dir() -> Option<PathBuf> {
    if let Ok(data_home) = std::env::var("XDG_DATA_HOME") {
        if !data_home.is_empty() {
            return Some(PathBuf::from(data_home).join("easyeffects/output"));
        }
    }
    let home = std::env::var("HOME").ok()?;
    if home.is_empty() {
        return None;
    }
    Some(PathBuf::from(home).join(".local/share/easyeffects/output"))
}

// Runs the EasyEffects preset directory inotifywait broadcast relay.
fn main() -> ExitCode {
    let socket_path_arg = std::env::args().nth(1);
    let default_path = default_socket_path();
    let Some(dir) = watch_dir() else {
        eprintln!("preset-watcher-relay: XDG_DATA_HOME and HOME not set");
        return ExitCode::FAILURE;
    };
    if let Err(e) = std::fs::create_dir_all(&dir) {
        eprintln!(
            "preset-watcher-relay: failed to create {}: {e}",
            dir.display()
        );
        return ExitCode::FAILURE;
    }
    let mut command = Command::new("inotifywait");
    command
        .arg("-m")
        .arg("-e")
        .arg("create,delete,moved_to,moved_from,close_write")
        .arg(&dir);
    relay_core::run_main(
        "preset-watcher-relay",
        command,
        socket_path_arg,
        &default_path,
    )
}

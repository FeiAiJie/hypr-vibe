// Switches EasyEffects output to Steam Link while its sink is present.

use std::io::{BufRead, BufReader};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;

const STEAM_SINK: &str = "steam-streaming-playback";
const DEFAULT_SENTINEL: &str = "__default__";

// Checks whether the Steam Remote Play playback sink is currently loaded.
fn sink_present() -> Option<bool> {
    let out = Command::new("pactl")
        .args(["list", "short", "sinks"])
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    Some(
        String::from_utf8_lossy(&out.stdout)
            .lines()
            .any(|line| line.split('\t').nth(1) == Some(STEAM_SINK)),
    )
}

// Resolves sibling ricectl binary via current_exe or ~/.config fallback.
fn resolve_ricectl(home: &str) -> PathBuf {
    if let Ok(exe) = std::env::current_exe() {
        if let Some(dir) = exe.parent() {
            let sibling = dir.join("ricectl");
            if sibling.is_file() {
                return sibling;
            }
        }
    }
    PathBuf::from(format!("{home}/.config/hypr/scripts/ricectl"))
}

// Atomically writes text to a file via a PID-suffixed temp file and rename.
fn atomic_write(path: &Path, content: &str) -> std::io::Result<()> {
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent)?;
    }
    let tmp = path.with_extension(format!("tmp.{}", std::process::id()));
    std::fs::write(&tmp, content)?;
    std::fs::rename(&tmp, path)
}

// Saves the pre-Steam-Link target without overwriting an existing snapshot.
fn save_prior_target(state_file: &Path, saved_file: &Path) {
    if saved_file.exists() {
        return;
    }
    match std::fs::read_to_string(state_file) {
        Ok(contents) => {
            let trimmed = contents.trim();
            if trimmed.is_empty() {
                let _ = atomic_write(saved_file, DEFAULT_SENTINEL);
            } else if trimmed != STEAM_SINK {
                let _ = atomic_write(saved_file, trimmed);
            }
        }
        Err(_) => {
            let _ = atomic_write(saved_file, DEFAULT_SENTINEL);
        }
    }
}

// Determines the target to restore after streaming ends and clears saved state.
fn take_restore_target(state_file: &Path, saved_file: &Path) -> Option<String> {
    if let Ok(prior) = std::fs::read_to_string(saved_file) {
        let _ = std::fs::remove_file(saved_file);
        let trimmed = prior.trim();
        if trimmed == DEFAULT_SENTINEL || trimmed.is_empty() || trimmed == STEAM_SINK {
            let _ = std::fs::remove_file(state_file);
            return None;
        }
        return Some(trimmed.to_string());
    }
    if let Ok(current) = std::fs::read_to_string(state_file) {
        if current.trim() == STEAM_SINK {
            let _ = std::fs::remove_file(state_file);
        }
    }
    None
}

// Invokes ricectl audio switch-output and logs any failure.
fn switch_output(ricectl: &Path, target: &str) {
    match Command::new(ricectl)
        .args(["audio", "switch-output", target])
        .status()
    {
        Ok(s) if !s.success() => {
            eprintln!("[steam-link-audio-switch] ricectl exited with {s}");
        }
        Err(e) => {
            eprintln!("[steam-link-audio-switch] failed to run ricectl: {e}");
        }
        Ok(_) => {}
    }
}

// Applies the restored sink via ricectl when a non-default target was saved.
fn restore_audio(ricectl: &Path, state_file: &Path, saved_file: &Path) {
    if let Some(target) = take_restore_target(state_file, saved_file) {
        switch_output(ricectl, &target);
    }
}

// Evaluates current sink state and applies transitions on presence change.
fn sync_state(
    was_present: &mut bool,
    ricectl: &Path,
    state_file: &Path,
    saved_file: &Path,
) {
    if let Some(present) = sink_present() {
        if present && !*was_present {
            save_prior_target(state_file, saved_file);
            switch_output(ricectl, STEAM_SINK);
        } else if !present && *was_present {
            restore_audio(ricectl, state_file, saved_file);
        }
        *was_present = present;
    }
}

// Checks whether a pactl subscribe event line reflects sink add or removal.
fn is_sink_lifecycle_event(line: &str) -> bool {
    line.contains(" on sink ") && (line.contains("'new'") || line.contains("'remove'"))
}

// Subscribes to pactl-relay.sock to react to sink events without polling.
fn watch_relay(
    was_present: &mut bool,
    ricectl: &Path,
    state_file: &Path,
    saved_file: &Path,
) -> bool {
    let Ok(rt) = std::env::var("XDG_RUNTIME_DIR") else {
        return false;
    };
    let sock_path = PathBuf::from(rt).join("pactl-relay.sock");
    let Ok(stream) = UnixStream::connect(&sock_path) else {
        return false;
    };
    sync_state(was_present, ricectl, state_file, saved_file);
    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    loop {
        line.clear();
        match reader.read_line(&mut line) {
            Ok(0) | Err(_) => return true,
            Ok(_) => {
                if is_sink_lifecycle_event(&line) {
                    sync_state(was_present, ricectl, state_file, saved_file);
                }
            }
        }
    }
}

fn main() {
    let Ok(home) = std::env::var("HOME") else {
        eprintln!("[steam-link-audio-switch] HOME is unset; exiting");
        return;
    };
    let state_file = PathBuf::from(format!("{home}/.cache/audio-target"));
    let saved_file = PathBuf::from(format!("{home}/.cache/audio-target.pre-steamlink"));
    let ricectl = resolve_ricectl(&home);

    // Recovers any stranded Steam Link state left across a daemon restart.
    let mut was_present = match sink_present() {
        Some(present) => {
            if !present {
                restore_audio(&ricectl, &state_file, &saved_file);
            }
            present
        }
        None => false,
    };

    loop {
        if !watch_relay(&mut was_present, &ricectl, &state_file, &saved_file) {
            sync_state(&mut was_present, &ricectl, &state_file, &saved_file);
            std::thread::sleep(Duration::from_secs(2));
        } else {
            std::thread::sleep(Duration::from_secs(1));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn save_does_not_overwrite_with_steam_sink_on_restart() {
        let dir = std::env::temp_dir().join(format!("steamlink_test_1_{}", std::process::id()));
        let _ = std::fs::create_dir_all(&dir);
        let state = dir.join("audio-target");
        let saved = dir.join("audio-target.pre-steamlink");

        std::fs::write(&state, "alsa_output.usb-headset").unwrap();
        save_prior_target(&state, &saved);
        std::fs::write(&state, STEAM_SINK).unwrap();
        save_prior_target(&state, &saved);

        let restored = take_restore_target(&state, &saved);
        assert_eq!(restored.as_deref(), Some("alsa_output.usb-headset"));
        assert!(!saved.exists());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn missing_initial_state_removes_stranded_steam_target_on_restore() {
        let dir = std::env::temp_dir().join(format!("steamlink_test_2_{}", std::process::id()));
        let _ = std::fs::create_dir_all(&dir);
        let state = dir.join("audio-target");
        let saved = dir.join("audio-target.pre-steamlink");

        save_prior_target(&state, &saved);
        std::fs::write(&state, STEAM_SINK).unwrap();

        let restored = take_restore_target(&state, &saved);
        assert_eq!(restored, None);
        assert!(!state.exists());
        assert!(!saved.exists());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn sink_event_filter_matches_new_and_remove_only() {
        assert!(is_sink_lifecycle_event("Event 'new' on sink #42\n"));
        assert!(is_sink_lifecycle_event("Event 'remove' on sink #42\n"));
        assert!(!is_sink_lifecycle_event("Event 'change' on sink #42\n"));
        assert!(!is_sink_lifecycle_event("Event 'new' on sink-input #7\n"));
    }
}

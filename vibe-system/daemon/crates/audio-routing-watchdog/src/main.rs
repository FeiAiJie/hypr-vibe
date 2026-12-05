// Polls EasyEffects PipeWire links and restores ~/.cache/audio-target on drift.

use std::fs::{File, OpenOptions};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;

const EE_OUT: &str = "ee_soe_output_level";
const HESUVI_IN: &str = "effect_input.virtual-surround-7.1-hesuvi";

// Resolves optional HeSuVi headset sink via HESUVI_SINK env var.
fn hesuvi_sink() -> Option<String> {
    std::env::var("HESUVI_SINK")
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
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

// Reads the desired output sink from ~/.cache/audio-target or fallback.
fn read_target(home: &str, default_sink: Option<&str>) -> Option<String> {
    std::fs::read_to_string(format!("{home}/.cache/audio-target"))
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .or_else(|| default_sink.map(str::to_string))
}

// Acquires a non-blocking shared lock to avoid racing active ricectl calls.
fn try_routing_lock() -> Option<File> {
    let dir = std::env::var("XDG_RUNTIME_DIR").ok()?;
    let lock_path = PathBuf::from(dir).join("audio-routing.lock");
    let file = OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(false)
        .open(&lock_path)
        .ok()?;
    file.try_lock().ok()?;
    Some(file)
}

// Lists PipeWire link destinations for EasyEffects output_FL, or None if down.
fn parse_destinations(text: &str) -> Option<Vec<String>> {
    let header = format!("{EE_OUT}:output_FL");
    let mut found = false;
    let mut dests = Vec::new();
    for line in text.lines() {
        if !found {
            if line == header {
                found = true;
            }
            continue;
        }
        if line.starts_with("  |->") {
            dests.push(line.to_string());
        } else {
            break;
        }
    }
    found.then_some(dests)
}

fn current_destinations() -> Option<Vec<String>> {
    let out = Command::new("pw-link").arg("-l").output().ok()?;
    if !out.status.success() {
        return None;
    }
    parse_destinations(&String::from_utf8_lossy(&out.stdout))
}

// Extracts the destination node name from a `pw-link -l` link line.
fn current_node(dest_line: &str) -> String {
    let port = dest_line.trim_start().trim_start_matches("|->").trim();
    port.rsplit_once(':')
        .map(|(node, _)| node)
        .unwrap_or(port)
        .to_string()
}

// Checks whether sink is managed by an external streaming host (Sunshine).
fn is_external_stream_sink(name: &str) -> bool {
    name.starts_with("sink-sunshine-")
}

// Reads PipeWire's current default sink via pactl.
fn current_default_sink() -> Option<String> {
    let out = Command::new("pactl").arg("get-default-sink").output().ok()?;
    if !out.status.success() {
        return None;
    }
    let name = String::from_utf8_lossy(&out.stdout).trim().to_string();
    (!name.is_empty()).then_some(name)
}

// Checks whether a PipeWire sink with the given name is currently present.
fn sink_exists(target: &str) -> bool {
    let Ok(out) = Command::new("pactl").args(["list", "short", "sinks"]).output() else {
        return false;
    };
    if !out.status.success() {
        return false;
    }
    String::from_utf8_lossy(&out.stdout)
        .lines()
        .any(|line| line.split('\t').nth(1) == Some(target))
}

// Reports whether PipeWire's default sink drifted from target.
fn default_sink_drifted(current_default: Option<&str>, target: &str) -> bool {
    matches!(current_default, Some(cur) if cur != target && !is_external_stream_sink(cur))
}

fn main() {
    let Ok(home) = std::env::var("HOME") else {
        eprintln!("[audio-routing-watchdog] HOME is unset; exiting");
        return;
    };
    let ricectl = resolve_ricectl(&home);
    let default_sink = hesuvi_sink();

    loop {
        if let Some(lock) = try_routing_lock() {
            if let Some(target) = read_target(&home, default_sink.as_deref()) {
                if let Some(dests) = current_destinations() {
                    let expected = if default_sink.as_deref() == Some(target.as_str()) {
                        HESUVI_IN.to_string()
                    } else {
                        target.clone()
                    };
                    let current = dests.first().map(|d| current_node(d)).unwrap_or_default();
                    let link_drifted = dests.len() != 1 || current != expected;
                    let default_drifted = !link_drifted
                        && default_sink_drifted(current_default_sink().as_deref(), &target)
                        && sink_exists(&target);
                    let needs_fix = link_drifted || default_drifted;
                    drop(lock);
                    if needs_fix {
                        run_ricectl(&ricectl, &target);
                    }
                }
            }
        }

        std::thread::sleep(Duration::from_secs(1));
    }
}

// Invokes ricectl audio switch-output and logs any execution failure.
fn run_ricectl(ricectl: &Path, target: &str) {
    match Command::new(ricectl)
        .args(["audio", "switch-output", target])
        .status()
    {
        Ok(s) if !s.success() => {
            eprintln!("[audio-routing-watchdog] ricectl exited with {s}");
        }
        Err(e) => {
            eprintln!("[audio-routing-watchdog] failed to run ricectl: {e}");
        }
        Ok(_) => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_current_node_strips_fl_and_numeric_ports() {
        assert_eq!(
            current_node("  |-> effect_input.virtual-surround-7.1-hesuvi:playback_FL"),
            "effect_input.virtual-surround-7.1-hesuvi"
        );
        assert_eq!(
            current_node("  |-> steam-streaming-playback:playback_1"),
            "steam-streaming-playback"
        );
    }

    #[test]
    fn test_parse_destinations_returns_none_when_easyeffects_absent() {
        assert_eq!(parse_destinations("alsa_output.foo:playback_FL\n"), None);
    }

    #[test]
    fn test_default_sink_drifted_ignores_matching_and_sunshine_sinks() {
        let example_sink = "alsa_output.usb-Example_Headset-00.analog-stereo";
        assert!(!default_sink_drifted(Some(example_sink), example_sink));
        assert!(!default_sink_drifted(Some("sink-sunshine-stereo"), example_sink));
        assert!(!default_sink_drifted(None, example_sink));
        assert!(default_sink_drifted(
            Some("alsa_output.pci-0000_03_00.1.hdmi-stereo-extra1"),
            example_sink
        ));
    }
}

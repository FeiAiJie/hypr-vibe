use std::fs::{self, File, OpenOptions};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;

const EE_OUT: &str = "ee_soe_output_level";
const HESUVI_OUT: &str = "effect_output.virtual-surround-7.1-hesuvi";
const HESUVI_IN: &str = "effect_input.virtual-surround-7.1-hesuvi";

// Resolves optional HeSuVi virtual-surround sink name from HESUVI_SINK env var.
fn hesuvi_sink() -> Option<String> {
    std::env::var("HESUVI_SINK")
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
}

// Prints the active hardware audio sink or source node name.
pub fn resolve_endpoint(mode: &str) {
    if mode != "sink" && mode != "source" {
        return;
    }

    let text = Command::new("pw-link")
        .arg("-l")
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).to_string())
        .unwrap_or_default();

    let found = if mode == "sink" {
        resolve_sink(&text)
    } else {
        resolve_source(&text)
    };

    match found {
        Some(node) => println!("{node}"),
        None => {
            let fallback_arg = if mode == "sink" {
                "get-default-sink"
            } else {
                "get-default-source"
            };
            if let Ok(out) = Command::new("pactl").arg(fallback_arg).output() {
                print!("{}", String::from_utf8_lossy(&out.stdout));
            }
        }
    }
}

// Finds the first linked ALSA or Bluetooth output sink port in pw-link -l.
fn resolve_sink(text: &str) -> Option<String> {
    let mut candidate: Option<String> = None;
    for line in text.lines() {
        if !line.starts_with(char::is_whitespace) {
            candidate = None;
            let is_hw = line.starts_with("alsa_output.") || line.starts_with("bluez_output.");
            if is_hw && line.ends_with(":playback_FL") {
                candidate = Some(line.trim_end_matches(":playback_FL").to_string());
            }
            continue;
        }
        if line.contains("|<-") {
            if let Some(c) = candidate.take() {
                return Some(c);
            }
        }
    }
    None
}

// Finds the first linked ALSA or Bluetooth input source port in pw-link -l.
fn resolve_source(text: &str) -> Option<String> {
    let mut candidate: Option<String> = None;
    for line in text.lines() {
        if !line.starts_with(char::is_whitespace) {
            candidate = None;
            let is_hw = line.starts_with("alsa_input.") || line.starts_with("bluez_input.");
            if is_hw {
                if let Some(node) = line
                    .strip_suffix(":capture_MONO")
                    .or_else(|| line.strip_suffix(":capture_FL"))
                {
                    candidate = Some(node.to_string());
                }
            }
            continue;
        }
        if line.contains("|->") {
            if let Some(c) = candidate.take() {
                return Some(c);
            }
        }
    }
    None
}

// Acquires an advisory cross-process file lock for audio routing mutations.
fn acquire_routing_lock() -> Option<File> {
    let dir = std::env::var("XDG_RUNTIME_DIR").ok()?;
    let lock_path = PathBuf::from(dir).join("audio-routing.lock");
    let file = OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(false)
        .open(&lock_path)
        .ok()?;
    file.lock().ok()?;
    Some(file)
}

// Atomically writes target to ~/.cache/audio-target via sibling tmp + rename.
fn persist_audio_target(target: &str) {
    let Ok(home) = std::env::var("HOME") else {
        return;
    };
    if home.is_empty() {
        return;
    }
    let path = PathBuf::from(&home).join(".cache/audio-target");
    if let Some(parent) = path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let tmp = Path::new(&path).with_file_name(format!(".audio-target.{}.tmp", std::process::id()));
    if fs::write(&tmp, target).is_ok() {
        let _ = fs::rename(&tmp, &path);
    }
}

// Collects existing PipeWire links originating from managed output ports.
fn active_managed_links(pw_links: &str) -> Vec<(String, String)> {
    let managed_sources = [
        format!("{EE_OUT}:output_FL"),
        format!("{EE_OUT}:output_FR"),
        format!("{HESUVI_OUT}:output_FL"),
        format!("{HESUVI_OUT}:output_FR"),
    ];
    let mut current_src: Option<String> = None;
    let mut links = Vec::new();
    for line in pw_links.lines() {
        if !line.starts_with(char::is_whitespace) {
            let trimmed = line.trim();
            current_src = managed_sources
                .iter()
                .find(|s| s.as_str() == trimmed)
                .cloned();
            continue;
        }
        if let Some(src) = &current_src {
            if let Some(rest) = line.trim().strip_prefix("|->") {
                let dest = rest.trim();
                if !dest.is_empty() {
                    links.push((src.clone(), dest.to_string()));
                }
            }
        }
    }
    links
}

// Creates a PipeWire link and logs non-zero exit failures to stderr.
fn create_link(src: &str, dest: &str) {
    match Command::new("pw-link").args([src, dest]).output() {
        Ok(out) if !out.status.success() => {
            let err = String::from_utf8_lossy(&out.stderr);
            eprintln!("ricectl: pw-link {src} -> {dest} failed: {}", err.trim());
        }
        Err(e) => eprintln!("ricectl: failed to spawn pw-link: {e}"),
        Ok(_) => {}
    }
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

// Updates PipeWire's default sink to target when it differs; returns whether it changed.
fn sync_default_sink(target: &str) -> bool {
    if current_default_sink().as_deref() == Some(target) {
        return false;
    }
    match Command::new("pactl").args(["set-default-sink", target]).output() {
        Ok(out) if out.status.success() => true,
        Ok(out) => {
            let err = String::from_utf8_lossy(&out.stderr);
            eprintln!("ricectl: pactl set-default-sink {target} failed: {}", err.trim());
            false
        }
        Err(e) => {
            eprintln!("ricectl: failed to spawn pactl set-default-sink: {e}");
            false
        }
    }
}

// Re-routes PipeWire default sink and EasyEffects output links under a shared routing lock.
pub fn switch_output(target: &str) {
    if target.is_empty() {
        std::process::exit(1);
    }

    let _lock = acquire_routing_lock();
    persist_audio_target(target);

    let hesuvi = hesuvi_sink();
    let use_hesuvi = hesuvi.as_deref() == Some(target);
    let default_changed = sync_default_sink(target);
    if default_changed && use_hesuvi {
        // Let EasyEffects finish reacting to the default-sink change before rewiring through HeSuVi.
        std::thread::sleep(Duration::from_millis(200));
    }

    if let Ok(out) = Command::new("pw-link").arg("-l").output() {
        let text = String::from_utf8_lossy(&out.stdout);
        for (src, dest) in active_managed_links(&text) {
            let _ = Command::new("pw-link").args(["-d", &src, &dest]).output();
        }
    }

    if use_hesuvi {
        create_link(&format!("{HESUVI_OUT}:output_FL"), &format!("{target}:playback_FL"));
        create_link(&format!("{HESUVI_OUT}:output_FR"), &format!("{target}:playback_FR"));
        create_link(&format!("{EE_OUT}:output_FL"), &format!("{HESUVI_IN}:playback_FL"));
        create_link(&format!("{EE_OUT}:output_FR"), &format!("{HESUVI_IN}:playback_FR"));
    } else {
        let (left, right) = resolve_playback_ports(target);
        create_link(&format!("{EE_OUT}:output_FL"), &format!("{target}:{left}"));
        create_link(&format!("{EE_OUT}:output_FR"), &format!("{target}:{right}"));
    }
}

// Detects whether node exposes ALSA FL/FR or generic 1/2 playback ports.
fn resolve_playback_ports(node: &str) -> (&'static str, &'static str) {
    let target_line = format!("{node}:playback_FL");
    let has_fl = Command::new("pw-link")
        .arg("-i")
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).lines().any(|l| l == target_line))
        .unwrap_or(false);
    if has_fl {
        ("playback_FL", "playback_FR")
    } else {
        ("playback_1", "playback_2")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resolve_sink_ignores_unlinked_earlier_alsa_port() {
        let sample = "\
alsa_output.idle_hdmi:playback_FL
other_virtual:playback_FL
  |<- ee_soe_output_level:output_FL
bluez_output.headset:playback_FL
  |<- ee_soe_output_level:output_FL
";
        assert_eq!(resolve_sink(sample), Some("bluez_output.headset".to_string()));
    }

    #[test]
    fn resolve_source_ignores_unlinked_earlier_input() {
        let sample = "\
alsa_input.idle_mic:capture_MONO
other_node:capture_FL
  |-> app:input_FL
alsa_input.active_mic:capture_FL
  |-> app:input_FL
";
        assert_eq!(
            resolve_source(sample),
            Some("alsa_input.active_mic".to_string())
        );
    }
}

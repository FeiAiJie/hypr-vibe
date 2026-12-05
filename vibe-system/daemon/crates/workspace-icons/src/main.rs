// Resolves per-workspace app icon paths from Hyprland clients and .desktop.

use serde_json::Value;
use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::process::Command;

// Extracts StartupWMClass and Icon solely from the [Desktop Entry] section.
fn parse_desktop_entry(text: &str) -> Option<(String, String)> {
    let mut in_desktop_entry = false;
    let mut wm_class = None;
    let mut icon = None;

    for line in text.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if line.starts_with('[') && line.ends_with(']') {
            in_desktop_entry = line == "[Desktop Entry]";
            continue;
        }
        if !in_desktop_entry {
            continue;
        }
        if let Some(v) = line.strip_prefix("StartupWMClass=") {
            let trimmed = v.trim().to_lowercase();
            if !trimmed.is_empty() {
                wm_class = Some(trimmed);
            }
        } else if let Some(v) = line.strip_prefix("Icon=") {
            let trimmed = v.trim();
            if !trimmed.is_empty() {
                icon = Some(trimmed.to_string());
            }
        }
    }

    match (wm_class, icon) {
        (Some(w), Some(i)) => Some((w, i)),
        _ => None,
    }
}

// Collects unique XDG and Flatpak application directories to scan.
fn desktop_dirs() -> Vec<PathBuf> {
    let mut dirs = Vec::new();
    let mut seen = HashSet::new();
    let mut push_dir = |p: PathBuf| {
        if seen.insert(p.clone()) {
            dirs.push(p);
        }
    };
    if let Ok(xdg) = std::env::var("XDG_DATA_DIRS") {
        for base in xdg.split(':').filter(|s| !s.is_empty()) {
            push_dir(PathBuf::from(base).join("applications"));
        }
    }
    push_dir(PathBuf::from("/usr/share/applications"));
    push_dir(PathBuf::from("/var/lib/flatpak/exports/share/applications"));
    if let Ok(home) = std::env::var("HOME") {
        if !home.is_empty() {
            push_dir(PathBuf::from(&home).join(".local/share/applications"));
            push_dir(PathBuf::from(&home).join(".local/share/flatpak/exports/share/applications"));
        }
    }
    dirs
}

// Lazily scans application .desktop files for StartupWMClass->Icon maps.
fn load_desktop_files() -> HashMap<String, String> {
    let mut map = HashMap::new();
    for dir in desktop_dirs() {
        let Ok(entries) = std::fs::read_dir(&dir) else {
            continue;
        };
        for entry in entries.filter_map(|e| e.ok()) {
            let path = entry.path();
            if path.extension().and_then(|e| e.to_str()) != Some("desktop") {
                continue;
            }
            let Ok(text) = std::fs::read_to_string(&path) else {
                continue;
            };
            if let Some((wm_class, icon)) = parse_desktop_entry(&text) {
                map.insert(wm_class, icon);
            }
        }
    }
    map
}

// Resolves an icon name or absolute file path against the active icon theme.
fn lookup_icon(name: &str, theme: &str) -> Option<String> {
    let path = Path::new(name);
    if path.is_absolute() && path.is_file() {
        return Some(name.to_string());
    }
    freedesktop_icons::lookup(name)
        .with_size(48)
        .with_theme(theme)
        .find()
        .map(|p| p.to_string_lossy().to_string())
}

// Finds the best matching icon path, loading .desktop files only on miss.
fn find_icon(
    class_name: &str,
    desktop_files: &mut Option<HashMap<String, String>>,
    theme: &str,
) -> Option<String> {
    if class_name.starts_with("steam_app_") {
        return lookup_icon("steam", theme);
    }

    let lower = class_name.to_lowercase();
    let last_segment = class_name.rsplit('.').next().unwrap_or(class_name);
    let last_segment_lower = last_segment.to_lowercase();

    for candidate in [
        class_name,
        last_segment,
        lower.as_str(),
        last_segment_lower.as_str(),
    ] {
        if let Some(path) = lookup_icon(candidate, theme) {
            return Some(path);
        }
    }

    let map = desktop_files.get_or_insert_with(load_desktop_files);
    for candidate in [lower.as_str(), last_segment_lower.as_str()] {
        if let Some(icon_name) = map.get(candidate) {
            if let Some(path) = lookup_icon(icon_name, theme) {
                return Some(path);
            }
        }
    }

    None
}

fn main() {
    let output = Command::new("hyprctl").args(["-j", "clients"]).output();
    let clients: Vec<Value> = match output {
        Ok(o) => serde_json::from_slice(&o.stdout).unwrap_or_default(),
        Err(_) => {
            println!("{{}}");
            return;
        }
    };

    let mut desktop_files: Option<HashMap<String, String>> = None;
    let theme = Command::new("gsettings")
        .args(["get", "org.gnome.desktop.interface", "icon-theme"])
        .output()
        .ok()
        .and_then(|o| String::from_utf8(o.stdout).ok())
        .map(|s| s.trim().trim_matches('\'').to_string())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "hicolor".to_string());

    let mut workspace_icons: HashMap<String, Vec<String>> = HashMap::new();
    let mut seen = HashSet::new();

    for client in &clients {
        let ws_num = client
            .get("workspace")
            .and_then(|w| w.get("id"))
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let class_name = client.get("class").and_then(Value::as_str).unwrap_or("");
        if class_name.is_empty() || ws_num <= 0 {
            continue;
        }
        let ws_id = ws_num.to_string();

        let key = format!("{ws_id}:{class_name}");
        if !seen.insert(key) {
            continue;
        }

        if let Some(icon_path) = find_icon(class_name, &mut desktop_files, &theme) {
            workspace_icons.entry(ws_id).or_default().push(icon_path);
        }
    }

    println!("{}", serde_json::to_string(&workspace_icons).unwrap());
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn desktop_action_icon_does_not_overwrite_main_entry_icon() {
        let desktop = "\
[Desktop Entry]
Name=Browser
StartupWMClass=my-browser
Icon=my-browser-main

[Desktop Action new-private-window]
Name=Private Window
Icon=document-new
";
        let parsed = parse_desktop_entry(desktop);
        assert_eq!(
            parsed,
            Some(("my-browser".to_string(), "my-browser-main".to_string()))
        );
    }

    #[test]
    fn absolute_icon_path_resolves_directly() {
        let tmp = std::env::temp_dir().join(format!("ws_icon_test_{}.png", std::process::id()));
        std::fs::write(&tmp, b"png").unwrap();
        let tmp_str = tmp.to_string_lossy().to_string();
        assert_eq!(lookup_icon(&tmp_str, "hicolor"), Some(tmp_str));
        let _ = std::fs::remove_file(&tmp);
    }
}

use std::path::Path;
use std::process::Command;

const FCITX: &str = "fcitx5-remote";

// Switches or toggles the active fcitx5 input method and caches last non-EN.
pub fn set(lang: &str) {
    ensure_dbus_env();

    let xdg_cache = std::env::var("XDG_CACHE_HOME")
        .ok()
        .filter(|s| !s.is_empty())
        .or_else(|| {
            std::env::var("HOME")
                .ok()
                .filter(|s| !s.is_empty())
                .map(|h| format!("{h}/.cache"))
        });
    let cache_file = xdg_cache.map(|dir| format!("{dir}/fcitx-last-non-en"));

    match lang {
        "english" => set_im("keyboard-us"),
        "japanese" => {
            set_im("mozc");
            if let Some(ref f) = cache_file {
                remember_non_en(f, "mozc");
            }
        }
        "chinese" => {
            set_im("pinyin");
            if let Some(ref f) = cache_file {
                remember_non_en(f, "pinyin");
            }
        }
        "toggle" => {
            if let Some(ref f) = cache_file {
                toggle_en(f);
            } else {
                set_im("keyboard-us");
            }
        }
        _ => {
            eprintln!("ricectl: unknown IME language '{lang}'");
            std::process::exit(1);
        }
    }
}

// Populates DBUS_SESSION_BUS_ADDRESS from XDG_RUNTIME_DIR or user UID.
fn ensure_dbus_env() {
    if std::env::var("DBUS_SESSION_BUS_ADDRESS").is_err() {
        let rt = std::env::var("XDG_RUNTIME_DIR")
            .ok()
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| {
                let uid = unsafe { getuid() };
                format!("/run/user/{uid}")
            });
        std::env::set_var("DBUS_SESSION_BUS_ADDRESS", format!("unix:path={rt}/bus"));
    }
}

unsafe fn getuid() -> u32 {
    extern "C" {
        fn getuid() -> u32;
    }
    getuid()
}

// Queries the currently active fcitx5 input method name.
fn current_im() -> String {
    Command::new(FCITX)
        .arg("-n")
        .output()
        .ok()
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "keyboard-us".to_string())
}

// Activates fcitx5 and selects the specified input method.
fn set_im(im: &str) {
    let _ = Command::new(FCITX).arg("-o").output();
    let _ = Command::new(FCITX).args(["-s", im]).output();
}

// Atomically persists the last active non-English input method.
fn remember_non_en(cache_file: &str, im: &str) {
    if im == "keyboard-us" {
        return;
    }
    let path = Path::new(cache_file);
    if let Some(parent) = path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    let tmp = format!("{cache_file}.tmp.{}", std::process::id());
    if std::fs::write(&tmp, format!("{im}\n")).is_ok() {
        let _ = std::fs::rename(&tmp, path);
    }
}

// Toggles between keyboard-us and the last remembered non-English IME.
fn toggle_en(cache_file: &str) {
    let current = current_im();
    if current == "keyboard-us" {
        let last = std::fs::read_to_string(cache_file)
            .ok()
            .and_then(|s| s.lines().next().map(|l| l.trim().to_string()))
            .filter(|s| !s.is_empty() && s != "keyboard-us")
            .unwrap_or_else(|| "mozc".to_string());
        set_im(&last);
    } else {
        remember_non_en(cache_file, &current);
        set_im("keyboard-us");
    }
}

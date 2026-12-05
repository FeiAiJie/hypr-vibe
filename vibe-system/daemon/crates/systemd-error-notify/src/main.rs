// Watches failed systemd units and journal errors and emits deduped toasts.

use serde_json::Value;
use std::collections::{HashMap, HashSet};
use std::process::Stdio;
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::io::{AsyncBufReadExt, BufReader};
use tokio::process::Command;
use tokio::sync::Mutex;

const POLL_INTERVAL: Duration = Duration::from_secs(30);
const TOAST_COOLDOWN: Duration = Duration::from_secs(5);
const MAX_TOAST_KEYS: usize = 256;

#[derive(Default)]
struct Toast {
    id: Option<String>,
    count: u32,
    last_sent: Option<Instant>,
}

type Toasts = Arc<Mutex<HashMap<String, Toast>>>;

// Escapes XML/HTML markup characters for notification body text.
fn escape_markup(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for ch in s.chars() {
        match ch {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            _ => out.push(ch),
        }
    }
    out
}

// Builds notify-send arguments with `--` separating flags from text.
fn build_notify_args(replace_id: Option<&str>, title: &str, body: &str) -> Vec<String> {
    let mut args: Vec<String> = vec![
        "-u".into(),
        "critical".into(),
        "-a".into(),
        "systemd".into(),
        "-p".into(),
    ];
    if let Some(id) = replace_id {
        args.push("-r".into());
        args.push(id.to_string());
    }
    args.push("--".into());
    args.push(title.to_string());
    args.push(escape_markup(body));
    args
}

// Sends or replaces a critical desktop toast with rate-limiting and key cap.
async fn send_toast(toasts: &Toasts, key: &str, title: &str, body: &str) {
    let args = {
        let mut map = toasts.lock().await;
        if map.len() >= MAX_TOAST_KEYS && !map.contains_key(key) {
            if let Some(oldest) = map
                .iter()
                .min_by_key(|(_, t)| t.last_sent)
                .map(|(k, _)| k.clone())
            {
                map.remove(&oldest);
            }
        }
        let entry = map.entry(key.to_string()).or_default();
        entry.count = entry.count.saturating_add(1);
        let now = Instant::now();
        if let Some(prev) = entry.last_sent {
            if now.duration_since(prev) < TOAST_COOLDOWN {
                return;
            }
        }
        entry.last_sent = Some(now);
        let full_body = if entry.count > 1 {
            format!("{body}\n(failed x{})", entry.count)
        } else {
            body.to_string()
        };
        build_notify_args(entry.id.as_deref(), title, &full_body)
    };

    match Command::new("notify-send").args(&args).output().await {
        Ok(output) => {
            let new_id = String::from_utf8_lossy(&output.stdout).trim().to_string();
            if new_id.chars().all(|c| c.is_ascii_digit()) && !new_id.is_empty() {
                let mut map = toasts.lock().await;
                if let Some(entry) = map.get_mut(key) {
                    entry.id = Some(new_id);
                }
            }
        }
        Err(e) => eprintln!("[systemd-error-notify] notify-send failed: {e}"),
    }
}

// Queries a unit's current systemd InvocationID to deduplicate poll hits.
async fn get_invocation_id(unit: &str, user_scope: bool) -> Option<String> {
    let mut cmd = Command::new("systemctl");
    if user_scope {
        cmd.arg("--user");
    }
    cmd.args(["show", unit, "-p", "InvocationID", "--value"]);
    let out = cmd.output().await.ok()?;
    let s = String::from_utf8_lossy(&out.stdout).trim().to_string();
    if s.is_empty() {
        None
    } else {
        Some(s)
    }
}

// Polls failed system and user units, pruning resolved unit invocations.
async fn poll_failed_units(toasts: &Toasts, last_invocation: &mut HashMap<(String, bool), String>) {
    let mut seen_failed: HashSet<(String, bool)> = HashSet::new();
    let mut any_poll_failed = false;

    for user_scope in [false, true] {
        let mut cmd = Command::new("systemctl");
        if user_scope {
            cmd.arg("--user");
        }
        cmd.args([
            "list-units",
            "--type=service,timer,socket,mount",
            "--state=failed",
            "--no-legend",
            "--plain",
        ]);
        let out = match cmd.output().await {
            Ok(o) => o,
            Err(e) => {
                eprintln!("[systemd-error-notify] poll failed: {e}");
                any_poll_failed = true;
                continue;
            }
        };
        let stdout = String::from_utf8_lossy(&out.stdout);
        for line in stdout.lines() {
            let Some(unit) = line.split_whitespace().next() else {
                continue;
            };
            let scope_key = (unit.to_string(), user_scope);
            seen_failed.insert(scope_key.clone());
            let Some(inv) = get_invocation_id(unit, user_scope).await else {
                continue;
            };
            if last_invocation.get(&scope_key) == Some(&inv) {
                continue;
            }
            last_invocation.insert(scope_key, inv);
            let scope_label = if user_scope { "user" } else { "system" };
            send_toast(
                toasts,
                &format!("unit:{scope_label}:{unit}"),
                &format!("Unit failed: {unit}"),
                &format!("{scope_label} unit entered failed state."),
            )
            .await;
        }
    }

    if !any_poll_failed {
        last_invocation.retain(|k, _| seen_failed.contains(k));
    }
}

// Streams journal emerg..err JSON events with automatic restart on exit.
async fn watch_journal(toasts: Toasts) {
    loop {
        let mut child = match Command::new("journalctl")
            .args(["-f", "-p", "emerg..err", "-o", "json", "-n", "0"])
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .kill_on_drop(true)
            .spawn()
        {
            Ok(c) => c,
            Err(e) => {
                eprintln!("[systemd-error-notify] failed to spawn journalctl: {e}");
                tokio::time::sleep(Duration::from_secs(5)).await;
                continue;
            }
        };
        let Some(stdout) = child.stdout.take() else {
            let _ = child.kill().await;
            let _ = child.wait().await;
            tokio::time::sleep(Duration::from_secs(5)).await;
            continue;
        };
        let mut reader = BufReader::new(stdout);
        let mut raw = Vec::new();

        loop {
            raw.clear();
            match reader.read_until(b'\n', &mut raw).await {
                Ok(0) | Err(_) => break,
                Ok(_) => {
                    let line = String::from_utf8_lossy(&raw);
                    let Ok(entry) = serde_json::from_str::<Value>(line.trim()) else {
                        continue;
                    };
                    let ident = entry
                        .get("SYSLOG_IDENTIFIER")
                        .and_then(Value::as_str)
                        .unwrap_or("journal");
                    let msg = match entry.get("MESSAGE") {
                        Some(Value::String(s)) => s.clone(),
                        Some(Value::Array(arr)) => {
                            let bytes: Vec<u8> = arr
                                .iter()
                                .filter_map(|v| v.as_u64())
                                .filter_map(|b| u8::try_from(b).ok())
                                .collect();
                            String::from_utf8_lossy(&bytes).into_owned()
                        }
                        _ => String::new(),
                    };
                    let key_msg: String = msg.chars().take(80).collect();
                    let key = format!("journal:{ident}:{key_msg}");
                    let body: String = msg.chars().take(200).collect();
                    send_toast(&toasts, &key, &format!("System error: {ident}"), &body).await;
                }
            }
        }

        let _ = child.kill().await;
        let _ = child.wait().await;
        tokio::time::sleep(Duration::from_secs(5)).await;
    }
}

#[tokio::main(flavor = "current_thread")]
async fn main() {
    let toasts: Toasts = Arc::new(Mutex::new(HashMap::new()));

    tokio::spawn(watch_journal(toasts.clone()));

    let mut last_invocation: HashMap<(String, bool), String> = HashMap::new();
    loop {
        poll_failed_units(&toasts, &mut last_invocation).await;
        tokio::time::sleep(POLL_INTERVAL).await;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn escape_markup_sanitizes_html_chars() {
        assert_eq!(escape_markup("<b>a & c</b>"), "&lt;b&gt;a &amp; c&lt;/b&gt;");
    }

    #[test]
    fn build_notify_args_places_double_dash_before_text() {
        let args = build_notify_args(Some("42"), "-t 0", "<script>");
        let dd = args.iter().position(|a| a == "--").unwrap();
        assert_eq!(args[dd + 1], "-t 0");
        assert_eq!(args[dd + 2], "&lt;script&gt;");
    }
}

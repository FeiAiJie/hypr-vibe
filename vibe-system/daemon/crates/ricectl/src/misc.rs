use std::collections::HashMap;
use std::io::Write;
use std::process::Command;
use std::time::Duration;

#[derive(Clone, Debug, PartialEq, Eq)]
struct WifiEntry {
    in_use: bool,
    ssid: String,
    signal: i32,
    secured: bool,
}

// Parses nmcli multiline output keeping connected or strongest BSSID per SSID.
fn parse_wifi_entries(text: &str) -> Vec<WifiEntry> {
    let mut ssid = String::new();
    let mut signal: i32 = 0;
    let mut secured = false;
    let mut best: HashMap<String, WifiEntry> = HashMap::new();

    for line in text.lines() {
        let Some(idx) = line.find(':') else { continue };
        let key = &line[..idx];
        let val = &line[idx + 1..];
        match key {
            "SSID" => {
                ssid = val
                    .chars()
                    .map(|c| match c {
                        '|' | '\r' | '\n' => ' ',
                        _ => c,
                    })
                    .collect();
            }
            "SIGNAL" => signal = val.parse().unwrap_or(0),
            "SECURITY" => secured = val != "--" && !val.is_empty(),
            "IN-USE" => {
                let in_use = val == "*";
                if !ssid.is_empty() {
                    let candidate = WifiEntry {
                        in_use,
                        ssid: ssid.clone(),
                        signal,
                        secured,
                    };
                    let replace = match best.get(&ssid) {
                        None => true,
                        Some(existing) => {
                            (candidate.in_use && !existing.in_use)
                                || (candidate.in_use == existing.in_use
                                    && candidate.signal > existing.signal)
                        }
                    };
                    if replace {
                        best.insert(ssid.clone(), candidate);
                    }
                }
                ssid.clear();
                signal = 0;
                secured = false;
            }
            _ => {}
        }
    }

    let mut entries: Vec<WifiEntry> = best.into_values().collect();
    entries.sort_by(|a, b| {
        b.in_use
            .cmp(&a.in_use)
            .then_with(|| b.signal.cmp(&a.signal))
            .then_with(|| a.ssid.cmp(&b.ssid))
    });
    entries
}

// Scans Wi-Fi networks and emits deduplicated in_use|ssid|signal|secured rows.
pub fn wifi_list() {
    let _ = Command::new("nmcli").args(["dev", "wifi", "rescan"]).output();
    std::thread::sleep(Duration::from_secs(2));

    let out = Command::new("nmcli")
        .args([
            "-t",
            "-m",
            "multiline",
            "-f",
            "SSID,SIGNAL,SECURITY,IN-USE",
            "dev",
            "wifi",
            "list",
        ])
        .output();
    let Ok(out) = out else { return };
    let text = String::from_utf8_lossy(&out.stdout);

    let stdout = std::io::stdout();
    let mut out = stdout.lock();

    for entry in parse_wifi_entries(&text) {
        if writeln!(
            out,
            "{}|{}|{}|{}",
            entry.in_use as u8, entry.ssid, entry.signal, entry.secured as u8
        )
        .is_err()
        {
            return;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn prefers_connected_and_stronger_bssid_and_resets_state() {
        let sample = "\
SSID:Corp|Net
SIGNAL:40
SECURITY:WPA2
IN-USE:
SSID:Corp|Net
SIGNAL:82
SECURITY:WPA2
IN-USE:*
SSID:OpenCafe
SIGNAL:65
SECURITY:--
IN-USE:
";
        let entries = parse_wifi_entries(sample);
        assert_eq!(entries.len(), 2);
        assert_eq!(entries[0].ssid, "Corp Net");
        assert!(entries[0].in_use);
        assert_eq!(entries[0].signal, 82);
        assert_eq!(entries[1].ssid, "OpenCafe");
        assert!(!entries[1].secured);
    }
}

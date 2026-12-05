use std::collections::HashSet;
use std::io::Write;
use std::process::Command;

// Parses Device lines from bluetoothctl output into (mac, name) tuples.
fn parse_device_lines(output: &str) -> Vec<(String, String)> {
    let mut rows = Vec::new();
    for line in output.lines() {
        let Some(rest) = line.trim().strip_prefix("Device ") else {
            continue;
        };
        let mut parts = rest.splitn(2, ' ');
        let Some(mac) = parts.next() else { continue };
        if mac.is_empty() {
            continue;
        }
        let raw_name = parts.next().unwrap_or("").trim();
        let name: String = raw_name
            .chars()
            .map(|c| match c {
                '|' | '\r' | '\n' => ' ',
                _ => c,
            })
            .collect();
        rows.push((mac.to_string(), name));
    }
    rows
}

// Prints known Bluetooth devices as mac|name|connected|paired lines.
pub fn devices() {
    let connected: HashSet<String> = parse_device_lines(&run_bluetoothctl(&["devices", "Connected"]))
        .into_iter()
        .map(|(m, _)| m)
        .collect();
    let paired: HashSet<String> = parse_device_lines(&run_bluetoothctl(&["devices", "Paired"]))
        .into_iter()
        .map(|(m, _)| m)
        .collect();
    let all = parse_device_lines(&run_bluetoothctl(&["devices"]));

    let stdout = std::io::stdout();
    let mut out = stdout.lock();

    for (mac, name) in all {
        let is_connected = connected.contains(&mac);
        let is_paired = paired.contains(&mac);
        if writeln!(
            out,
            "{mac}|{name}|{}|{}",
            is_connected as u8, is_paired as u8
        )
        .is_err()
        {
            return;
        }
    }
}

fn run_bluetoothctl(args: &[&str]) -> String {
    Command::new("bluetoothctl")
        .args(args)
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).to_string())
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_only_device_lines_and_sanitizes_pipe() {
        let sample = "Controller AA:BB:CC:DD:EE:FF Host\nDevice 11:22:33:44:55:66 Foo|Bar Buds\n";
        let rows = parse_device_lines(sample);
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0].0, "11:22:33:44:55:66");
        assert_eq!(rows[0].1, "Foo Bar Buds");
    }
}

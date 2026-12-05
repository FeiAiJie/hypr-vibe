// Bridges horizontal (left/right) dead zones between adjacent physical monitors.
// Never warps on top/bottom edges or outer boundaries with no neighbor.

use serde_json::Value;
use std::io::{Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::{Duration, SystemTime};

const EDGE_PX: i32 = 3;
const LAND_OFFSET_PX: i32 = 4;
const NEAR_PX: i32 = 200;
const ADJACENT_TOLERANCE_PX: i32 = 2;
const INTERVAL: Duration = Duration::from_millis(40);
const INTERVAL_FAR: Duration = Duration::from_millis(150);
const MONITOR_REFRESH: Duration = Duration::from_secs(5);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Geometry {
    x: i32,
    y: i32,
    width: i32,
    height: i32,
}

impl Geometry {
    fn right(self) -> i32 {
        self.x + self.width
    }

    fn bottom(self) -> i32 {
        self.y + self.height
    }

    fn contains(self, x: i32, y: i32) -> bool {
        x >= self.x && x < self.right() && y >= self.y && y < self.bottom()
    }
}

// Extracts monitor position and size fields from a JSON geometry object.
fn parse_geometry(v: &Value) -> Option<Geometry> {
    let width = v.get("width")?.as_i64()? as i32;
    let height = v.get("height")?.as_i64()? as i32;
    if width <= 0 || height <= 0 {
        return None;
    }
    Some(Geometry {
        x: v.get("x")?.as_i64()? as i32,
        y: v.get("y")?.as_i64()? as i32,
        width,
        height,
    })
}

// Parses physical (non-headless, non-disabled, non-mirrored) monitors from `j/monitors`.
fn parse_monitors_json(raw: &str) -> Vec<Geometry> {
    let Ok(Value::Array(items)) = serde_json::from_str::<Value>(raw) else {
        return Vec::new();
    };
    let mut monitors = Vec::new();
    for item in items {
        if item
            .get("disabled")
            .and_then(|v| v.as_bool())
            .unwrap_or(false)
        {
            continue;
        }
        let name = item.get("name").and_then(|v| v.as_str()).unwrap_or("");
        if name.starts_with("HEADLESS-") {
            continue;
        }
        let backend = item
            .get("hardwareDetails")
            .and_then(|d| d.get("backend"))
            .and_then(|v| v.as_str())
            .unwrap_or("");
        if backend == "headless" {
            continue;
        }
        let mirror_of = item
            .get("mirrorOf")
            .and_then(|v| v.as_str())
            .unwrap_or("none");
        if !mirror_of.is_empty() && mirror_of != "none" {
            continue;
        }

        let Some(x) = item.get("x").and_then(|v| v.as_i64()) else {
            continue;
        };
        let Some(y) = item.get("y").and_then(|v| v.as_i64()) else {
            continue;
        };
        let Some(raw_w) = item.get("width").and_then(|v| v.as_i64()) else {
            continue;
        };
        let Some(raw_h) = item.get("height").and_then(|v| v.as_i64()) else {
            continue;
        };
        let scale = item
            .get("scale")
            .and_then(|v| v.as_f64())
            .filter(|s| *s > 0.0)
            .unwrap_or(1.0);
        let transform = item.get("transform").and_then(|v| v.as_i64()).unwrap_or(0);
        let (phys_w, phys_h) = if transform % 2 != 0 {
            (raw_h, raw_w)
        } else {
            (raw_w, raw_h)
        };
        let width = (phys_w as f64 / scale).round() as i32;
        let height = (phys_h as f64 / scale).round() as i32;
        if width <= 0 || height <= 0 {
            continue;
        }
        monitors.push(Geometry {
            x: x as i32,
            y: y as i32,
            width,
            height,
        });
    }
    monitors.sort_by_key(|m| (m.x, m.y));
    monitors
}

// Fallback: reads main and secondary monitor geometries from display.json.
fn load_display_json_monitors() -> Vec<Geometry> {
    let Some(home) = std::env::var("HOME").ok() else {
        return Vec::new();
    };
    let path = PathBuf::from(home).join(".config/hypr/display.json");
    let Ok(text) = std::fs::read_to_string(path) else {
        return Vec::new();
    };
    let Ok(data) = serde_json::from_str::<Value>(&text) else {
        return Vec::new();
    };
    let mut out = Vec::new();
    if let Some(mg) = data.get("main_geometry").and_then(parse_geometry) {
        out.push(mg);
    }
    if let Some(sg) = data.get("secondary_geometry").and_then(parse_geometry) {
        out.push(sg);
    }
    out.sort_by_key(|m| (m.x, m.y));
    out
}

// Calls libc getuid() to construct a fallback XDG_RUNTIME_DIR path.
unsafe fn libc_getuid() -> u32 {
    extern "C" {
        fn getuid() -> u32;
    }
    getuid()
}

// Manages a cached Hyprland IPC socket path with live discovery on errors.
struct HyprIpc {
    cached_path: Option<PathBuf>,
}

impl HyprIpc {
    fn new() -> Self {
        Self { cached_path: None }
    }

    // Enumerates candidate Hyprland IPC sockets ordered by newest mtime.
    fn candidate_sockets() -> Vec<PathBuf> {
        let rt = std::env::var("XDG_RUNTIME_DIR")
            .unwrap_or_else(|_| format!("/run/user/{}", unsafe { libc_getuid() }));
        let mut out = Vec::new();
        if let Ok(sig) = std::env::var("HYPRLAND_INSTANCE_SIGNATURE") {
            if !sig.is_empty() {
                out.push(PathBuf::from(format!("{rt}/hypr/{sig}/.socket.sock")));
            }
        }
        let mut discovered: Vec<(SystemTime, PathBuf)> = Vec::new();
        if let Ok(entries) = std::fs::read_dir(format!("{rt}/hypr")) {
            for entry in entries.filter_map(|e| e.ok()) {
                let sock = entry.path().join(".socket.sock");
                if let Ok(meta) = std::fs::metadata(&sock) {
                    let mtime = meta.modified().unwrap_or(SystemTime::UNIX_EPOCH);
                    discovered.push((mtime, sock));
                }
            }
        }
        discovered.sort_by_key(|item| std::cmp::Reverse(item.0));
        for (_, sock) in discovered {
            if !out.contains(&sock) {
                out.push(sock);
            }
        }
        out
    }

    // Connects to the cached Hyprland socket or discovers a live replacement.
    fn connect(&mut self) -> Option<UnixStream> {
        if let Some(path) = &self.cached_path {
            if let Ok(stream) = UnixStream::connect(path) {
                return Some(stream);
            }
            self.cached_path = None;
        }
        for path in Self::candidate_sockets() {
            if let Ok(stream) = UnixStream::connect(&path) {
                self.cached_path = Some(path);
                return Some(stream);
            }
        }
        None
    }

    // Sends a single Hyprland IPC command and returns its trimmed response.
    fn send(&mut self, cmd: &str) -> String {
        let Some(mut stream) = self.connect() else {
            return String::new();
        };
        let _ = stream.set_read_timeout(Some(Duration::from_millis(300)));
        let _ = stream.set_write_timeout(Some(Duration::from_millis(300)));
        if stream.write_all(cmd.as_bytes()).is_err() {
            self.cached_path = None;
            return String::new();
        }
        let mut data = Vec::new();
        let mut buf = [0u8; 4096];
        loop {
            match stream.read(&mut buf) {
                Ok(0) => break,
                Ok(n) => data.extend_from_slice(&buf[..n]),
                Err(_) => break,
            }
        }
        String::from_utf8_lossy(&data).trim().to_string()
    }

    // Queries the current global cursor position from Hyprland.
    fn cursor_pos(&mut self) -> Option<(i32, i32)> {
        let raw = self.send("/cursorpos");
        let (a, b) = raw.split_once(',')?;
        Some((a.trim().parse().ok()?, b.trim().parse().ok()?))
    }

    // Queries live physical monitor geometries from Hyprland.
    fn monitors(&mut self) -> Vec<Geometry> {
        let raw = self.send("j/monitors");
        parse_monitors_json(&raw)
    }

    // Checks whether the currently active window is fullscreen.
    fn active_window_is_fullscreen(&mut self) -> bool {
        let raw = self.send("j/activewindow");
        serde_json::from_str::<Value>(&raw)
            .ok()
            .and_then(|v| v.get("fullscreen")?.as_i64())
            .map(|f| f != 0)
            .unwrap_or(false)
    }
}

// Vertical distance from `y` to the inclusive range `[g.y, g.bottom() - 1]`.
fn vertical_distance(y: i32, g: Geometry) -> i32 {
    let top = g.y;
    let max_y = g.bottom() - 1;
    if y < top {
        top - y
    } else if y > max_y {
        y - max_y
    } else {
        0
    }
}

// Finds the closest physical monitor strictly to the right of `cur`.
fn closest_right_neighbor(
    cur_idx: usize,
    y: i32,
    monitors: &[Geometry],
) -> Option<Geometry> {
    let cur = monitors[cur_idx];
    let cur_right = cur.right();
    monitors
        .iter()
        .enumerate()
        .filter(|&(i, m)| i != cur_idx && m.x >= cur_right - ADJACENT_TOLERANCE_PX)
        .min_by_key(|&(_, m)| ((m.x - cur_right).max(0), vertical_distance(y, *m)))
        .map(|(_, &m)| m)
}

// Finds the closest physical monitor strictly to the left of `cur`.
fn closest_left_neighbor(
    cur_idx: usize,
    y: i32,
    monitors: &[Geometry],
) -> Option<Geometry> {
    let cur = monitors[cur_idx];
    monitors
        .iter()
        .enumerate()
        .filter(|&(i, m)| i != cur_idx && m.right() <= cur.x + ADJACENT_TOLERANCE_PX)
        .min_by_key(|&(_, m)| ((cur.x - m.right()).max(0), vertical_distance(y, *m)))
        .map(|(_, &m)| m)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct EvalResult {
    in_edge_band: bool,
    near_edge: bool,
    target: Option<(i32, i32)>,
}

// Evaluates left/right edge proximity and dead-zone warp target across all physical monitors.
// Top and bottom edges never trigger warps; outer edges without a horizontal neighbor never warp.
fn evaluate_cursor_multi(x: i32, y: i32, monitors: &[Geometry]) -> EvalResult {
    let Some(cur_idx) = monitors.iter().position(|m| m.contains(x, y)) else {
        return EvalResult {
            in_edge_band: false,
            near_edge: false,
            target: None,
        };
    };
    let cur = monitors[cur_idx];

    let right_nbr = closest_right_neighbor(cur_idx, y, monitors);
    let left_nbr = closest_left_neighbor(cur_idx, y, monitors);

    let near_right = right_nbr.is_some() && x >= cur.right() - NEAR_PX;
    let near_left = left_nbr.is_some() && x < cur.x + NEAR_PX;
    let near_edge = near_right || near_left;

    // Check right edge first if a right neighbor exists.
    if let Some(nbr) = right_nbr {
        if x >= cur.right() - EDGE_PX {
            let nbr_top = nbr.y;
            let nbr_max = nbr.bottom() - 1;
            let in_dead = y < nbr_top || y > nbr_max;
            let has_gap = nbr.x > cur.right();
            if in_dead || has_gap {
                let tx = (nbr.x + LAND_OFFSET_PX).min(nbr.right() - 1);
                let ty = y.clamp(nbr_top, nbr_max);
                return EvalResult {
                    in_edge_band: true,
                    near_edge: true,
                    target: Some((tx, ty)),
                };
            }
            return EvalResult {
                in_edge_band: true,
                near_edge: true,
                target: None,
            };
        }
    }

    // Check left edge if a left neighbor exists.
    if let Some(nbr) = left_nbr {
        if x < cur.x + EDGE_PX {
            let nbr_top = nbr.y;
            let nbr_max = nbr.bottom() - 1;
            let in_dead = y < nbr_top || y > nbr_max;
            let has_gap = nbr.right() < cur.x;
            if in_dead || has_gap {
                let tx = (nbr.right() - 1 - LAND_OFFSET_PX).max(nbr.x);
                let ty = y.clamp(nbr_top, nbr_max);
                return EvalResult {
                    in_edge_band: true,
                    near_edge: true,
                    target: Some((tx, ty)),
                };
            }
            return EvalResult {
                in_edge_band: true,
                near_edge: true,
                target: None,
            };
        }
    }

    EvalResult {
        in_edge_band: false,
        near_edge,
        target: None,
    }
}

fn load_monitors(ipc: &mut HyprIpc) -> Vec<Geometry> {
    let live = ipc.monitors();
    if !live.is_empty() {
        return live;
    }
    load_display_json_monitors()
}

fn main() {
    let mut ipc = HyprIpc::new();
    let mut monitors = load_monitors(&mut ipc);
    let mut last_refresh = std::time::Instant::now();
    // Armed only after observing the cursor outside any trigger edge band,
    // so startup or sliding vertically along an overlap edge won't misfire.
    let mut armed = false;

    loop {
        if last_refresh.elapsed() >= MONITOR_REFRESH {
            last_refresh = std::time::Instant::now();
            let updated = load_monitors(&mut ipc);
            if !updated.is_empty() && updated != monitors {
                monitors = updated;
                armed = false;
            }
        }

        let near_edge = if monitors.len() >= 2 {
            if let Some((x, y)) = ipc.cursor_pos() {
                let eval = evaluate_cursor_multi(x, y, &monitors);
                if !eval.in_edge_band {
                    armed = true;
                } else if armed {
                    if let Some((tx, ty)) = eval.target {
                        if !ipc.active_window_is_fullscreen() {
                            ipc.send(&format!(
                                "dispatch hl.dsp.cursor.move({{x={tx}, y={ty}}})"
                            ));
                        }
                    }
                    armed = false;
                }
                eval.near_edge
            } else {
                false
            }
        } else {
            false
        };

        std::thread::sleep(if near_edge { INTERVAL } else { INTERVAL_FAR });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dual_monitors_with_headless() -> Vec<Geometry> {
        vec![
            // HDMI-A-1: 4K TV (leftmost)
            Geometry {
                x: 0,
                y: 0,
                width: 3840,
                height: 2160,
            },
            // DP-2: ViewSonic 1080p (middle)
            Geometry {
                x: 3840,
                y: 0,
                width: 1920,
                height: 1080,
            },
            // DP-3: Samsung 49" Ultrawide (rightmost)
            Geometry {
                x: 5760,
                y: 0,
                width: 3840,
                height: 1080,
            },
        ]
    }

    #[test]
    fn leftmost_4k_left_edge_never_warps() {
        let mons = dual_monitors_with_headless();
        for y in [0, 500, 1080, 1600, 2159] {
            let eval = evaluate_cursor_multi(0, y, &mons);
            assert_eq!(eval.target, None, "left edge of 4K at y={y} must not warp");
            assert!(!eval.in_edge_band);
        }
    }

    #[test]
    fn rightmost_ultrawide_right_edge_never_warps() {
        let mons = dual_monitors_with_headless();
        for y in [0, 540, 1079] {
            let eval = evaluate_cursor_multi(9599, y, &mons);
            assert_eq!(eval.target, None, "right edge of DP-3 at y={y} must not warp");
            assert!(!eval.in_edge_band);
        }
    }

    #[test]
    fn top_and_bottom_edges_never_warp_on_any_monitor() {
        let mons = dual_monitors_with_headless();
        let points = [
            // Top & bottom of 4K TV
            (1920, 0),
            (1920, 2159),
            // Top & bottom of ViewSonic
            (4800, 0),
            (4800, 1079),
            // Top & bottom of Ultrawide
            (7680, 0),
            (7680, 1079),
        ];
        for (x, y) in points {
            let eval = evaluate_cursor_multi(x, y, &mons);
            assert_eq!(eval.target, None, "({x},{y}) must not warp");
        }
    }

    #[test]
    fn four_k_right_dead_zone_warps_to_closest_right_neighbor_dp2() {
        let mons = dual_monitors_with_headless();
        let eval = evaluate_cursor_multi(3839, 1500, &mons);
        assert!(eval.in_edge_band);
        assert!(eval.near_edge);
        // Must land on DP-2's left edge (3844, 1079), NOT DP-3 or middle of DP-2.
        assert_eq!(eval.target, Some((3844, 1079)));
    }

    #[test]
    fn four_k_right_overlap_band_does_not_warp() {
        let mons = dual_monitors_with_headless();
        let eval = evaluate_cursor_multi(3839, 500, &mons);
        assert!(eval.in_edge_band);
        assert!(eval.near_edge);
        assert_eq!(eval.target, None);
    }

    #[test]
    fn left_edge_dead_zone_warps_to_closest_left_neighbor() {
        // Right monitor taller than left monitor
        let mons = vec![
            Geometry {
                x: 0,
                y: 0,
                width: 1920,
                height: 1080,
            },
            Geometry {
                x: 1920,
                y: 0,
                width: 3840,
                height: 2160,
            },
        ];
        let eval = evaluate_cursor_multi(1920, 1600, &mons);
        assert!(eval.in_edge_band);
        assert_eq!(eval.target, Some((1915, 1079)));
    }

    #[test]
    fn parse_monitors_excludes_headless_and_disabled() {
        let json = r#"[
            {"name":"HDMI-A-1","x":0,"y":0,"width":3840,"height":2160,"scale":1,"transform":0,"disabled":false,"mirrorOf":"none","hardwareDetails":{"backend":"drm"}},
            {"name":"DP-2","x":3840,"y":0,"width":1920,"height":1080,"scale":1,"transform":0,"disabled":false,"mirrorOf":"none","hardwareDetails":{"backend":"drm"}},
            {"name":"DP-3","x":5760,"y":0,"width":3840,"height":1080,"scale":1,"transform":0,"disabled":false,"mirrorOf":"none","hardwareDetails":{"backend":"drm"}},
            {"name":"HEADLESS-1","x":9600,"y":0,"width":960,"height":480,"scale":1,"transform":0,"disabled":false,"mirrorOf":"none","hardwareDetails":{"backend":"headless"}},
            {"name":"DP-4","x":9600,"y":0,"width":1920,"height":1080,"scale":1,"transform":0,"disabled":true,"mirrorOf":"none","hardwareDetails":{"backend":"drm"}}
        ]"#;
        let parsed = parse_monitors_json(json);
        assert_eq!(parsed, dual_monitors_with_headless());
    }

    #[test]
    fn parse_monitors_handles_scale_and_rotation() {
        let json = r#"[
            {"name":"DP-1","x":0,"y":0,"width":3840,"height":2160,"scale":2.0,"transform":0,"disabled":false,"mirrorOf":"none"},
            {"name":"DP-2","x":1920,"y":0,"width":1920,"height":1080,"scale":1.0,"transform":1,"disabled":false,"mirrorOf":"none"}
        ]"#;
        let parsed = parse_monitors_json(json);
        assert_eq!(
            parsed,
            vec![
                Geometry {
                    x: 0,
                    y: 0,
                    width: 1920,
                    height: 1080,
                },
                Geometry {
                    x: 1920,
                    y: 0,
                    width: 1080,
                    height: 1920,
                },
            ]
        );
    }

    #[test]
    fn dead_zone_with_horizontal_gap_warps_into_closest_neighbor() {
        let mons = vec![
            Geometry {
                x: 0,
                y: 0,
                width: 3440,
                height: 1440,
            },
            Geometry {
                x: 3500,
                y: 180,
                width: 1920,
                height: 1080,
            },
        ];
        let eval = evaluate_cursor_multi(3438, 40, &mons);
        assert!(eval.in_edge_band);
        assert_eq!(eval.target, Some((3504, 180)));
    }
}

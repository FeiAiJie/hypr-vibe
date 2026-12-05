// Generates Kitty, btop, and Fastfetch themes from the active vibe palette.

use clap::Parser;
use serde_json::json;
use std::path::{Path, PathBuf};
use std::process::Command;
use vibe_common::{atomic_write, hsv_to_rgb, lerp, rgb_to_hsv, RGBColor};

#[derive(Parser)]
struct Args {
    vibe_name: String,
    accent: String,
    time_accent: String,
    bg: String,
    fg: String,
}

fn main() {
    let args = Args::parse();
    let home = PathBuf::from(shellexpand::tilde("~").to_string());
    let config = home.join(".config");

    let bg_c = RGBColor::from_hex(&args.bg).unwrap_or(RGBColor::new(15, 12, 26));
    let fg_c = RGBColor::from_hex(&args.fg).unwrap_or(RGBColor::new(237, 225, 255));
    let accent_c = RGBColor::from_hex(&args.accent).unwrap_or(RGBColor::new(137, 180, 250));
    let time_c = RGBColor::from_hex(&args.time_accent).unwrap_or(RGBColor::new(250, 179, 135));

    apply_btop(bg_c, fg_c, accent_c, time_c, &config);
    apply_kitty(bg_c, fg_c, accent_c, &config);
    apply_fastfetch(accent_c, time_c, &config);
    apply_hyprland(bg_c, accent_c, time_c);
}

// Updates live Hyprland window borders and glow via Lua eval.
fn apply_hyprland(bg_c: RGBColor, accent_c: RGBColor, time_c: RGBColor) {
    if std::env::var_os("HYPRLAND_INSTANCE_SIGNATURE").is_none() {
        return;
    }
    let acc = accent_c.to_hex();
    let acc_h = acc.trim_start_matches('#');
    let time = time_c.to_hex();
    let time_h = time.trim_start_matches('#');
    let bg = bg_c.to_hex();
    let bg_h = bg.trim_start_matches('#');
    let lua = format!(
        "hl.config({{general={{['col.active_border']={{colors={{'rgba({acc_h}ff)','rgba({time_h}ff)'}},angle=45}},\
['col.inactive_border']='rgba({bg_h}aa)'}},\
decoration={{glow={{color='rgba({acc_h}bb)',color_inactive='rgba({bg_h}00)'}}}}}})"
    );
    let _ = Command::new("hyprctl").args(["eval", &lua]).status();
}

// Writes full CurrentVibe.theme for btop from the active vibe palette.
fn apply_btop(bg_c: RGBColor, fg_c: RGBColor, accent_c: RGBColor, time_c: RGBColor, config: &Path) {
    let out = config.join("btop/themes/CurrentVibe.theme");
    let bg = bg_c.to_hex();
    let fg = fg_c.to_hex();
    let accent = accent_c.to_hex();
    let time = time_c.to_hex();
    let inactive = lerp(bg_c, fg_c, 0.45).to_hex();
    let div_line = lerp(bg_c, accent_c, 0.35).to_hex();
    let sel_bg = lerp(bg_c, accent_c, 0.25).to_hex();
    let meter_bg = lerp(bg_c, accent_c, 0.14).to_hex();
    let mid_accent = lerp(accent_c, time_c, 0.5).to_hex();
    let soft_accent = lerp(accent_c, fg_c, 0.25).to_hex();
    let (_, accent_s, accent_v) = rgb_to_hsv(accent_c);
    let sat = accent_s.clamp(0.55, 0.85);
    let val = accent_v.clamp(0.70, 0.90);
    let hex_hue = |h: f32| {
        let (r, g, b) = hsv_to_rgb(h, sat, val);
        RGBColor::new(r, g, b).to_hex()
    };
    let ok_col = hex_hue(130.0);
    let warn_col = hex_hue(45.0);
    let hot_col = hex_hue(350.0);
    let cyan_col = hex_hue(190.0);
    let mag_col = hex_hue(285.0);

    let content = format!(
        "theme[main_bg]=\"{bg}\"\n\
theme[main_fg]=\"{fg}\"\n\
theme[title]=\"{accent}\"\n\
theme[hi_fg]=\"{time}\"\n\
theme[selected_bg]=\"{sel_bg}\"\n\
theme[selected_fg]=\"{fg}\"\n\
theme[inactive_fg]=\"{inactive}\"\n\
theme[graph_text]=\"{soft_accent}\"\n\
theme[meter_bg]=\"{meter_bg}\"\n\
theme[proc_misc]=\"{cyan_col}\"\n\
theme[cpu_box]=\"{accent}\"\n\
theme[mem_box]=\"{ok_col}\"\n\
theme[net_box]=\"{time}\"\n\
theme[proc_box]=\"{mag_col}\"\n\
theme[div_line]=\"{div_line}\"\n\
theme[temp_start]=\"{ok_col}\"\n\
theme[temp_mid]=\"{warn_col}\"\n\
theme[temp_end]=\"{hot_col}\"\n\
theme[cpu_start]=\"{cyan_col}\"\n\
theme[cpu_mid]=\"{accent}\"\n\
theme[cpu_end]=\"{mag_col}\"\n\
theme[free_start]=\"{ok_col}\"\n\
theme[free_mid]=\"{cyan_col}\"\n\
theme[free_end]=\"{accent}\"\n\
theme[cached_start]=\"{cyan_col}\"\n\
theme[cached_mid]=\"{accent}\"\n\
theme[cached_end]=\"{soft_accent}\"\n\
theme[available_start]=\"{ok_col}\"\n\
theme[available_mid]=\"{cyan_col}\"\n\
theme[available_end]=\"{accent}\"\n\
theme[used_start]=\"{warn_col}\"\n\
theme[used_mid]=\"{time}\"\n\
theme[used_end]=\"{hot_col}\"\n\
theme[download_start]=\"{cyan_col}\"\n\
theme[download_mid]=\"{accent}\"\n\
theme[download_end]=\"{mag_col}\"\n\
theme[upload_start]=\"{time}\"\n\
theme[upload_mid]=\"{mid_accent}\"\n\
theme[upload_end]=\"{accent}\"\n\
theme[process_start]=\"{cyan_col}\"\n\
theme[process_mid]=\"{accent}\"\n\
theme[process_end]=\"{mag_col}\"\n"
    );

    if let Err(e) = atomic_write(&out, &content) {
        eprintln!("[vibe-ui] failed to write {}: {}", out.display(), e);
    }
}

// Writes Kitty's current-theme.conf with validated hex colors and ANSI slots.
fn apply_kitty(bg_c: RGBColor, fg_c: RGBColor, accent_c: RGBColor, config: &Path) {
    let out = config.join("kitty/current-theme.conf");
    let (_, accent_s, accent_v) = rgb_to_hsv(accent_c);

    let sat = accent_s.clamp(0.55, 0.85);
    let val_normal = accent_v.clamp(0.65, 0.85);
    let val_bright = (val_normal + 0.15_f32).min(1.0);

    let make_hex = |h: f32, v: f32| {
        let (r, g, b) = hsv_to_rgb(h, sat, v);
        RGBColor::new(r, g, b).to_hex()
    };

    // Semantic hues: red, green, yellow, blue, magenta, cyan.
    let hues = [355.0_f32, 115.0, 45.0, 215.0, 285.0, 185.0];
    let normals: Vec<String> = hues.iter().map(|h| make_hex(*h, val_normal)).collect();
    let brights: Vec<String> = hues.iter().map(|h| make_hex(*h, val_bright)).collect();

    let bg = bg_c.to_hex();
    let fg = fg_c.to_hex();
    let accent = accent_c.to_hex();
    let color0 = bg.clone();
    let color7 = lerp(bg_c, fg_c, 0.75).to_hex();
    let color8 = lerp(bg_c, fg_c, 0.35).to_hex();
    let color15 = fg.clone();

    let content = format!(
        "background {bg}\nforeground {fg}\ncursor {accent}\ncursor_text_color {bg}\n\
selection_background {accent}\nselection_foreground {bg}\nurl_color {accent}\n\
active_border_color {accent}\ninactive_border_color {c8}\n\
scrollbar_handle_color {accent}\nscrollbar_track_color {c8}\n\n\
color0  {c0}\ncolor1  {r}\ncolor2  {g}\ncolor3  {y}\ncolor4  {b}\ncolor5  {m}\ncolor6  {cy}\ncolor7  {c7}\n\
color8  {c8}\ncolor9  {br}\ncolor10 {bg2}\ncolor11 {by}\ncolor12 {bb}\ncolor13 {bm}\ncolor14 {bcy}\ncolor15 {c15}\n",
        bg = bg,
        fg = fg,
        accent = accent,
        c0 = color0,
        c7 = color7,
        c8 = color8,
        c15 = color15,
        r = normals[0],
        g = normals[1],
        y = normals[2],
        b = normals[3],
        m = normals[4],
        cy = normals[5],
        br = brights[0],
        bg2 = brights[1],
        by = brights[2],
        bb = brights[3],
        bm = brights[4],
        bcy = brights[5],
    );

    if let Err(e) = atomic_write(&out, &content) {
        eprintln!("[vibe-ui] failed to write {}: {}", out.display(), e);
    }
}

// Formats an RGBColor as a Fastfetch 24-bit ANSI SGR foreground sequence.
fn sgr_fg(c: RGBColor) -> String {
    format!("38;2;{};{};{}", c.r, c.g, c.b)
}

// Serializes Fastfetch's config.jsonc via serde_json with valid schema keys.
fn apply_fastfetch(accent_c: RGBColor, time_c: RGBColor, config: &Path) {
    let out = config.join("fastfetch/config.jsonc");
    let logo_str = "~/.config/fastfetch/logo_current";

    let ic_os = "\u{f303} ";
    let ic_ker = "\u{f17c} ";
    let ic_up = "\u{f017} ";
    let ic_pkg = "\u{f187} ";
    let ic_sh = "\u{f120} ";
    let ic_wm = "\u{f2d0} ";
    let ic_cpu = "\u{f4bc} ";
    let ic_gpu = "\u{f08ae} ";
    let ic_mem = "\u{f538} ";
    let ic_dsk = "\u{f0a0} ";
    let ic_net = "\u{f09e} ";

    let disk_folders = if Path::new("/mnt/storage").exists() {
        "/:/mnt/storage"
    } else {
        "/"
    };

    let payload = json!({
        "logo": {
            "source": logo_str,
            "type": "auto",
            "width": 32,
            "height": 16,
            "preserveAspectRatio": true
        },
        "display": {
            "color": {
                "keys": sgr_fg(accent_c),
                "title": sgr_fg(time_c)
            }
        },
        "modules": [
            "break", "title", "separator",
            { "type": "os",       "key": ic_os },
            { "type": "kernel",   "key": ic_ker },
            { "type": "uptime",   "key": ic_up },
            { "type": "packages", "key": ic_pkg },
            { "type": "shell",    "key": ic_sh },
            { "type": "wm",       "key": ic_wm },
            "break",
            { "type": "cpu",      "key": ic_cpu },
            { "type": "gpu",      "key": ic_gpu },
            { "type": "memory",   "key": ic_mem },
            { "type": "disk",     "key": ic_dsk, "folders": disk_folders },
            "break",
            { "type": "localip",  "key": ic_net }
        ]
    });

    match serde_json::to_string_pretty(&payload) {
        Ok(mut content) => {
            content.push('\n');
            if let Err(e) = atomic_write(&out, &content) {
                eprintln!("[vibe-ui] failed to write {}: {}", out.display(), e);
            }
        }
        Err(e) => eprintln!("[vibe-ui] failed to serialize fastfetch config: {}", e),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn generates_valid_btop_kitty_and_fastfetch_configs() {
        let dir = std::env::temp_dir().join(format!("vibe_ui_test_{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let bg = RGBColor::new(0x19, 0x13, 0x0b);
        let fg = RGBColor::new(0xfe, 0xf8, 0xe9);
        let accent = RGBColor::new(0x89, 0xb4, 0xfa);
        let time = RGBColor::new(0xfa, 0xb3, 0x87);

        apply_btop(bg, fg, accent, time, &dir);
        apply_kitty(bg, fg, accent, &dir);
        apply_fastfetch(accent, time, &dir);

        let btop = std::fs::read_to_string(dir.join("btop/themes/CurrentVibe.theme")).unwrap();
        assert!(btop.contains("theme[main_bg]=\"#19130b\""));
        assert!(btop.contains("theme[title]=\"#89b4fa\""));
        assert!(btop.contains("theme[hi_fg]=\"#fab387\""));
        assert!(btop.contains("theme[process_end]="));
        assert!(btop.lines().count() >= 42);

        let kitty = std::fs::read_to_string(dir.join("kitty/current-theme.conf")).unwrap();
        assert!(kitty.contains("cursor #89b4fa"));
        assert!(kitty.contains("cursor_text_color #19130b"));
        assert!(kitty.contains("scrollbar_handle_color #89b4fa"));
        assert!(kitty.contains("scrollbar_track_color "));

        let ff_raw = std::fs::read_to_string(dir.join("fastfetch/config.jsonc")).unwrap();
        let ff: serde_json::Value = serde_json::from_str(&ff_raw).unwrap();
        assert_eq!(ff["display"]["color"]["keys"], "38;2;137;180;250");
        assert_eq!(ff["display"]["color"]["title"], "38;2;250;179;135");
        assert!(ff.get("colors").is_none());
        let disk = ff["modules"]
            .as_array()
            .unwrap()
            .iter()
            .find(|m| m.get("type").and_then(|t| t.as_str()) == Some("disk"))
            .unwrap();
        let expected_folders = if Path::new("/mnt/storage").exists() {
            "/:/mnt/storage"
        } else {
            "/"
        };
        assert_eq!(disk["folders"], expected_folders);
        assert!(disk.get("dirs").is_none());

        let _ = std::fs::remove_dir_all(&dir);
    }
}

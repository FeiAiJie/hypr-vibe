use std::collections::HashMap;

pub struct PaletteColors {
    pub accent: String,
    pub time_accent: String,
    pub bg: String,
    pub fg: String,
}

const COOL_FG: (u8, u8, u8) = (0xe8, 0xee, 0xf5);

lazy_static::lazy_static! {
    static ref TIME_ACCENTS: HashMap<&'static str, &'static str> = {
        let mut m = HashMap::new();
        m.insert("dawn", "ff79c6");
        m.insert("morning", "f9e2af");
        m.insert("afternoon", "fab387");
        m.insert("dusk", "fe640b");
        m.insert("evening", "c084fc");
        m.insert("night", "89b4fa");
        m
    };

    static ref TIME_BASES: HashMap<&'static str, (&'static str, &'static str)> = {
        let mut m = HashMap::new();
        m.insert("dawn", ("190c12", "ffe8f0"));
        m.insert("morning", ("1a1208", "fff4d6"));
        m.insert("afternoon", ("1c1308", "fff8e8"));
        m.insert("dusk", ("1a0c07", "ffe4d0"));
        m.insert("evening", ("100a1a", "ede0ff"));
        m.insert("night", ("080810", "e8eeff"));
        m
    };

    static ref WEATHER_ACCENTS: HashMap<&'static str, &'static str> = {
        let mut m = HashMap::new();
        m.insert("clear", "89dceb");
        m.insert("cloudy", "cba6f7");
        m.insert("overcast", "89b4fa");
        m.insert("fog", "94e2d5");
        m.insert("foggy", "94e2d5");
        m.insert("rain", "74c7ec");
        m.insert("snow", "b4befe");
        m.insert("storm", "f38ba8");
        m
    };

    static ref WEATHER_BG_TINTS: HashMap<&'static str, (u8, u8, u8, f32, f32)> = {
        let mut m = HashMap::new();
        m.insert("snow", (0x08, 0x14, 0x28, 0.65, 0.50));
        m.insert("storm", (0x12, 0x04, 0x1e, 0.60, 0.25));
        m.insert("rain", (0x06, 0x10, 0x26, 0.50, 0.20));
        m.insert("fog", (0x08, 0x16, 0x1c, 0.40, 0.12));
        m.insert("foggy", (0x08, 0x16, 0x1c, 0.40, 0.12));
        m.insert("cloudy", (0x10, 0x0c, 0x1e, 0.28, 0.06));
        m.insert("overcast", (0x0c, 0x12, 0x18, 0.20, 0.04));
        m.insert("clear", (0x00, 0x00, 0x00, 0.00, 0.00));
        m
    };
}

fn blend(a: u8, b: u8, t: f32) -> u8 {
    (a as f32 * (1.0 - t) + b as f32 * t).round() as u8
}

fn tint_bg(base_hex: &str, weather_part: &str) -> (String, f32) {
    let r = u8::from_str_radix(&base_hex[0..2], 16).unwrap_or(0);
    let g = u8::from_str_radix(&base_hex[2..4], 16).unwrap_or(0);
    let b = u8::from_str_radix(&base_hex[4..6], 16).unwrap_or(0);

    let (tr, tg, tb, strength, fg_cool) = WEATHER_BG_TINTS
        .get(weather_part)
        .copied()
        .unwrap_or((0, 0, 0, 0.0, 0.0));

    let new_r = blend(r, tr, strength);
    let new_g = blend(g, tg, strength);
    let new_b = blend(b, tb, strength);

    (format!("{:02x}{:02x}{:02x}", new_r, new_g, new_b), fg_cool)
}

fn tint_fg(base_hex: &str, fg_cool: f32) -> String {
    if fg_cool <= 0.0 {
        return base_hex.to_string();
    }

    let r = u8::from_str_radix(&base_hex[0..2], 16).unwrap_or(0);
    let g = u8::from_str_radix(&base_hex[2..4], 16).unwrap_or(0);
    let b = u8::from_str_radix(&base_hex[4..6], 16).unwrap_or(0);

    let (cr, cg, cb) = COOL_FG;

    let new_r = blend(r, cr, fg_cool);
    let new_g = blend(g, cg, fg_cool);
    let new_b = blend(b, cb, fg_cool);

    format!("{:02x}{:02x}{:02x}", new_r, new_g, new_b)
}

pub fn get_colors(vibe_name: &str) -> PaletteColors {
    let vibe_name = vibe_name.to_lowercase().trim().to_string();

    let (mut selected_bg, mut selected_fg) = TIME_BASES.get("night").copied().unwrap_or(("080810", "e8eeff"));
    let mut selected_accent = WEATHER_ACCENTS.get("clear").copied().unwrap_or("89dceb");
    let mut selected_time_accent = TIME_ACCENTS.get("night").copied().unwrap_or("89b4fa");
    let mut weather_part = "";

    let parts: Vec<&str> = vibe_name.split('-').collect();

    if parts.len() >= 2 {
        weather_part = parts[0];
        let time_part = parts[1];

        if let Some((bg, fg)) = TIME_BASES.get(time_part) {
            selected_bg = *bg;
            selected_fg = *fg;
        }
        if let Some(accent) = WEATHER_ACCENTS.get(weather_part) {
            selected_accent = *accent;
        }
        if let Some(time_accent) = TIME_ACCENTS.get(time_part) {
            selected_time_accent = *time_accent;
        }
    } else {
        if let Some((bg, fg)) = TIME_BASES.get(vibe_name.as_str()) {
            selected_bg = *bg;
            selected_fg = *fg;
            selected_time_accent = TIME_ACCENTS.get(vibe_name.as_str()).copied().unwrap_or("89b4fa");
        } else if let Some(accent) = WEATHER_ACCENTS.get(vibe_name.as_str()) {
            selected_accent = *accent;
            weather_part = &vibe_name;
        }
    }

    let (tinted_bg, fg_cool) = tint_bg(selected_bg, weather_part);
    let tinted_fg = tint_fg(selected_fg, fg_cool);

    PaletteColors {
        accent: format!("#{}", selected_accent),
        time_accent: format!("#{}", selected_time_accent),
        bg: format!("#{}", tinted_bg),
        fg: format!("#{}", tinted_fg),
    }
}

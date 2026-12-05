#[derive(Clone, Copy, Debug, PartialEq, Default)]
pub struct RGBColor {
    pub r: u8,
    pub g: u8,
    pub b: u8,
}

impl RGBColor {
    pub fn new(r: u8, g: u8, b: u8) -> Self {
        RGBColor { r, g, b }
    }

    // Parses an optional-# 6-digit ASCII hex color safely without panicking.
    pub fn from_hex(hex: &str) -> Option<Self> {
        let hex = hex.strip_prefix('#').unwrap_or(hex);
        if hex.len() != 6 || !hex.is_ascii() {
            return None;
        }
        let r = u8::from_str_radix(&hex[0..2], 16).ok()?;
        let g = u8::from_str_radix(&hex[2..4], 16).ok()?;
        let b = u8::from_str_radix(&hex[4..6], 16).ok()?;
        Some(RGBColor { r, g, b })
    }

    pub fn to_hex(&self) -> String {
        format!("#{:02x}{:02x}{:02x}", self.r, self.g, self.b)
    }
}

// Boosts saturation to at least 0.85 and value to 1.0 while keeping hue.
pub fn vibrant(color: RGBColor) -> RGBColor {
    let (h, s, _) = rgb_to_hsv(color);
    let (r, g, b) = hsv_to_rgb(h, s.max(0.85), 1.0);
    RGBColor::new(r, g, b)
}

// Linearly interpolates between two RGB colors with clamped t and rounding.
pub fn lerp(c1: RGBColor, c2: RGBColor, t: f32) -> RGBColor {
    let t = t.clamp(0.0, 1.0);
    RGBColor::new(
        (c1.r as f32 + (c2.r as f32 - c1.r as f32) * t).round() as u8,
        (c1.g as f32 + (c2.g as f32 - c1.g as f32) * t).round() as u8,
        (c1.b as f32 + (c2.b as f32 - c1.b as f32) * t).round() as u8,
    )
}

// Converts an RGB triple to HSV (hue 0..360, saturation/value 0..1).
pub fn rgb_to_hsv(color: RGBColor) -> (f32, f32, f32) {
    let r = color.r as f32 / 255.0;
    let g = color.g as f32 / 255.0;
    let b = color.b as f32 / 255.0;

    let max = r.max(g).max(b);
    let min = r.min(g).min(b);
    let delta = max - min;

    let h = if delta == 0.0 {
        0.0
    } else if max == r {
        (60.0 * (((g - b) / delta) % 6.0) + 360.0) % 360.0
    } else if max == g {
        60.0 * (((b - r) / delta) + 2.0)
    } else {
        60.0 * (((r - g) / delta) + 4.0)
    };

    let s = if max == 0.0 { 0.0 } else { delta / max };
    let v = max;

    (h, s, v)
}

// Converts normalized HSV values into an 8-bit RGB triple.
pub fn hsv_to_rgb(h: f32, s: f32, v: f32) -> (u8, u8, u8) {
    let h = h.rem_euclid(360.0);
    let s = s.clamp(0.0, 1.0);
    let v = v.clamp(0.0, 1.0);
    let c = v * s;
    let x = c * (1.0 - ((h / 60.0) % 2.0 - 1.0).abs());
    let m = v - c;

    let (r, g, b) = if h < 60.0 {
        (c, x, 0.0)
    } else if h < 120.0 {
        (x, c, 0.0)
    } else if h < 180.0 {
        (0.0, c, x)
    } else if h < 240.0 {
        (0.0, x, c)
    } else if h < 300.0 {
        (x, 0.0, c)
    } else {
        (c, 0.0, x)
    };

    (
        ((r + m) * 255.0).round() as u8,
        ((g + m) * 255.0).round() as u8,
        ((b + m) * 255.0).round() as u8,
    )
}

// Blends media color over base color weighted by media saturation.
pub fn blend_weighted(base: RGBColor, media: RGBColor, saturation: f32) -> RGBColor {
    let weight = (0.3 + saturation * 0.5).clamp(0.3, 0.8);
    lerp(base, media, weight)
}

// Scales HSV brightness by factor clamped to [0.0, 1.0].
pub fn scale_value(color: RGBColor, factor: f32) -> RGBColor {
    let (h, s, v) = rgb_to_hsv(color);
    let (r, g, b) = hsv_to_rgb(h, s, (v * factor).clamp(0.0, 1.0));
    RGBColor::new(r, g, b)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_hex_parsing() {
        let color = RGBColor::from_hex("#74c7ec").unwrap();
        assert_eq!(color.r, 0x74);
        assert_eq!(color.g, 0xc7);
        assert_eq!(color.b, 0xec);
    }

    #[test]
    fn test_hex_parsing_rejects_multibyte_utf8_and_extra_hashes() {
        assert_eq!(RGBColor::from_hex("a🦀b"), None);
        assert_eq!(RGBColor::from_hex("###74c7ec"), None);
    }

    #[test]
    fn test_vibrant_preserves_high_saturation() {
        let pure_red = RGBColor::new(255, 0, 0);
        assert_eq!(vibrant(pure_red), pure_red);
    }

    #[test]
    fn test_color_lerp() {
        let c1 = RGBColor::new(0, 0, 0);
        let c2 = RGBColor::new(255, 255, 255);
        let mid = lerp(c1, c2, 0.5);
        assert_eq!(mid.r, 128);
        assert_eq!(lerp(c1, c2, -1.0), c1);
        assert_eq!(lerp(c1, c2, 2.0), c2);
    }

    #[test]
    fn test_blend_weighted_low_saturation_barely_shifts() {
        let base = RGBColor::new(100, 100, 100);
        let media = RGBColor::new(255, 0, 0);
        let blended = blend_weighted(base, media, 0.0);
        let expected = lerp(base, media, 0.3);
        assert_eq!(blended, expected);
    }

    #[test]
    fn test_blend_weighted_high_saturation_pulls_harder() {
        let base = RGBColor::new(100, 100, 100);
        let media = RGBColor::new(255, 0, 0);
        let blended = blend_weighted(base, media, 1.0);
        let expected = lerp(base, media, 0.8);
        assert_eq!(blended, expected);
    }

    #[test]
    fn test_blend_weighted_mid_saturation() {
        let base = RGBColor::new(0, 0, 0);
        let media = RGBColor::new(200, 200, 200);
        let blended = blend_weighted(base, media, 0.5);
        let expected = lerp(base, media, 0.55);
        assert_eq!(blended, expected);
    }

    #[test]
    fn test_scale_value_brightens() {
        let color = RGBColor::new(100, 50, 50);
        let brighter = scale_value(color, 1.5);
        let (_, _, v_before) = rgb_to_hsv(color);
        let (_, _, v_after) = rgb_to_hsv(brighter);
        assert!(v_after > v_before);
    }

    #[test]
    fn test_scale_value_clamps_at_full_brightness() {
        let color = RGBColor::new(255, 200, 200);
        let scaled = scale_value(color, 3.0);
        let (_, _, v) = rgb_to_hsv(scaled);
        assert!(v <= 1.001);
    }

    #[test]
    fn test_scale_value_preserves_hue_and_saturation() {
        let color = RGBColor::new(200, 50, 50);
        let (h_before, s_before, _) = rgb_to_hsv(color);
        let scaled = scale_value(color, 0.7);
        let (h_after, s_after, _) = rgb_to_hsv(scaled);
        assert!((h_before - h_after).abs() < 1.0);
        assert!((s_before - s_after).abs() < 0.02);
    }
}

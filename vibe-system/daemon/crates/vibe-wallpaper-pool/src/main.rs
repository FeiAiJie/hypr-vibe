use clap::Parser;
use rand::distributions::{Distribution, WeightedIndex};
use rand::seq::SliceRandom;
use serde_json::json;
use std::collections::HashSet;
use std::path::PathBuf;
use vibe_common::{atomic_write, RGBColor};

mod color_cache;

#[derive(Parser)]
#[command(name = "vibe-wallpaper-pool")]
struct Args {
    vibe_name: String,
    #[arg(long)]
    prefer_color: Option<String>,
}

// Builds a 10-workspace wallpaper pool and saves it to vibe_state.json.
fn main() {
    let args = Args::parse();
    let prefer = args.prefer_color.as_deref().and_then(RGBColor::from_hex);

    let wallpapers = build_pool(&args.vibe_name, prefer);
    save_pool(&wallpapers);
}

// Sanitizes a vibe folder segment to safe lowercase ASCII alphanumeric chars.
fn sanitize_segment(raw: &str, fallback: &str) -> String {
    let cleaned = raw.trim().to_ascii_lowercase();
    if !cleaned.is_empty()
        && cleaned
            .chars()
            .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_')
    {
        cleaned
    } else {
        fallback.to_string()
    }
}

// Computes hue distance with a saturation penalty for monochrome images.
fn color_distance(candidate: RGBColor, prefer: RGBColor) -> f32 {
    let (hc, sc, _) = vibe_common::rgb_to_hsv(candidate);
    let (hp, sp, _) = vibe_common::rgb_to_hsv(prefer);
    if sp > 0.25 && sc < 0.15 {
        return 120.0;
    }
    let d = (hc - hp).abs();
    d.min(360.0 - d)
}

// Samples one wallpaper weighted inversely by color distance to prefer.
fn weighted_pick_one(candidates: &[(String, RGBColor)], prefer: RGBColor) -> String {
    let weights: Vec<f64> = candidates
        .iter()
        .map(|(_, c)| 1.0 / (1.0 + color_distance(*c, prefer) as f64))
        .collect();
    let dist = WeightedIndex::new(&weights).expect("non-empty, non-negative weights");
    let mut rng = rand::thread_rng();
    candidates[dist.sample(&mut rng)].0.clone()
}

// Collects image files from a single wallpaper subdirectory into pool.
fn collect_dir(dir: PathBuf, pool: &mut Vec<String>, used: &mut HashSet<PathBuf>) {
    if let Ok(entries) = std::fs::read_dir(dir) {
        for entry in entries.flatten() {
            if let Some(filename) = entry.file_name().to_str() {
                if is_image(filename) {
                    let path = entry.path();
                    if used.insert(path.clone()) {
                        pool.push(path.to_string_lossy().to_string());
                    }
                }
            }
        }
    }
}

// Builds up to 10 wallpapers for vibe_name, optionally biased toward prefer.
fn build_pool(vibe_name: &str, prefer: Option<RGBColor>) -> Vec<String> {
    let parts: Vec<&str> = vibe_name.trim().split('-').collect();
    let weather = sanitize_segment(parts.first().copied().unwrap_or(""), "clear");
    let time = sanitize_segment(parts.get(1).copied().unwrap_or(""), "night");

    let wallpaper_base = PathBuf::from(shellexpand::tilde("~/Pictures/Wallpapers").to_string());
    let mut pool = Vec::new();
    let mut used = HashSet::new();

    collect_dir(wallpaper_base.join(&weather), &mut pool, &mut used);
    collect_dir(wallpaper_base.join(&time), &mut pool, &mut used);

    if let Some(prefer_color) = prefer {
        let mut cache = color_cache::ColorCache::load_default();
        let mut candidates: Vec<(String, RGBColor)> = pool
            .iter()
            .filter_map(|p| {
                cache
                    .get_or_compute(p, extract_color_for_wallpaper)
                    .map(|c| (p.clone(), c))
            })
            .collect();
        cache.flush();

        if !candidates.is_empty() {
            let mut picked = Vec::new();
            let mut picked_set = HashSet::new();
            while picked.len() < 10 && !candidates.is_empty() {
                let choice = weighted_pick_one(&candidates, prefer_color);
                if picked_set.insert(choice.clone()) {
                    picked.push(choice.clone());
                }
                candidates.retain(|(p, _)| *p != choice);
            }
            return picked;
        }
    }

    let mut rng = rand::thread_rng();
    pool.shuffle(&mut rng);
    pool.into_iter().take(10).collect()
}

// Downsamples a wallpaper and extracts its dominant RGB color via color-thief.
fn extract_color_for_wallpaper(path: &str) -> Option<RGBColor> {
    let img = image::open(path).ok()?.thumbnail(128, 128).to_rgb8();
    let pixels = img.into_raw();
    let palette = color_thief::get_palette(&pixels, color_thief::ColorFormat::Rgb, 10, 2).ok()?;
    let dominant = palette.first()?;
    Some(RGBColor::new(dominant.r, dominant.g, dominant.b))
}

fn is_image(filename: &str) -> bool {
    let lower = filename.to_lowercase();
    lower.ends_with(".jpg")
        || lower.ends_with(".jpeg")
        || lower.ends_with(".png")
        || lower.ends_with(".webp")
}

// Atomically updates the wallpapers map inside ~/.cache/vibe_state.json.
fn save_pool(wallpapers: &[String]) {
    if wallpapers.is_empty() {
        eprintln!("[vibe-wallpaper-pool] empty pool; preserving existing wallpapers");
        return;
    }
    let cache_dir = PathBuf::from(shellexpand::tilde("~/.cache").to_string());
    let state_file = cache_dir.join("vibe_state.json");

    if !state_file.exists() {
        eprintln!("[vibe-wallpaper-pool] state file missing: {:?}", state_file);
        return;
    }

    let Ok(content) = std::fs::read_to_string(&state_file) else {
        eprintln!("[vibe-wallpaper-pool] failed to read {:?}", state_file);
        return;
    };
    let Ok(mut state) = serde_json::from_str::<serde_json::Value>(&content) else {
        eprintln!("[vibe-wallpaper-pool] failed to parse {:?}", state_file);
        return;
    };

    let mut wallpaper_map = serde_json::json!({});
    for (idx, wallpaper) in wallpapers.iter().enumerate() {
        wallpaper_map[(idx + 1).to_string()] = json!(wallpaper);
    }

    state["wallpapers"] = wallpaper_map;
    if let Ok(json_str) = serde_json::to_string_pretty(&state) {
        if let Err(e) = atomic_write(&state_file, json_str) {
            eprintln!("[vibe-wallpaper-pool] failed to save state: {e}");
        }
    }
}

#[cfg(test)]
mod selection_tests {
    use super::*;

    #[test]
    fn test_sanitize_segment_blocks_traversal_and_empty() {
        assert_eq!(sanitize_segment("/etc", "clear"), "clear");
        assert_eq!(sanitize_segment("../../Private", "night"), "night");
        assert_eq!(sanitize_segment("", "clear"), "clear");
        assert_eq!(sanitize_segment("Rain ", "clear"), "rain");
    }

    #[test]
    fn test_color_distance_penalizes_gray_for_chromatic_target() {
        let red = RGBColor::new(255, 0, 0);
        let gray = RGBColor::new(128, 128, 128);
        let orange = RGBColor::new(255, 60, 0);
        assert!(color_distance(orange, red) < color_distance(gray, red));
    }

    #[test]
    fn test_color_distance_opposite_hues_is_large() {
        let red = RGBColor::new(255, 0, 0);
        let cyan = RGBColor::new(0, 255, 255);
        let d = color_distance(red, cyan);
        assert!(d > 150.0 && d <= 180.0);
    }

    #[test]
    fn test_weighted_pick_favors_closer_color_statistically() {
        let candidates = vec![
            ("close".to_string(), RGBColor::new(250, 10, 10)),
            ("far".to_string(), RGBColor::new(10, 250, 10)),
        ];
        let prefer = RGBColor::new(255, 0, 0);

        let mut close_wins = 0;
        for _ in 0..200 {
            let picked = weighted_pick_one(&candidates, prefer);
            if picked == "close" {
                close_wins += 1;
            }
        }
        assert!(
            close_wins > 140,
            "expected close match to win most draws, got {}/200",
            close_wins
        );
    }
}

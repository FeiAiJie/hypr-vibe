use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::path::PathBuf;
use vibe_common::{atomic_write, RGBColor};

#[derive(Serialize, Deserialize)]
struct CacheEntry {
    mtime: u64,
    hex: String,
}

// Disk-backed dominant-color cache keyed by path to prevent stale key growth.
pub struct ColorCache {
    path: PathBuf,
    entries: HashMap<String, CacheEntry>,
    dirty: bool,
}

impl ColorCache {
    // Loads the default wallpaper color cache from ~/.cache.
    pub fn load_default() -> Self {
        let path = PathBuf::from(
            shellexpand::tilde("~/.cache/vibe_wallpaper_colors.json").to_string(),
        );
        Self::load_from(path)
    }

    // Loads color cache JSON, migrating legacy "path|mtime" keys if found.
    pub fn load_from(path: PathBuf) -> Self {
        let mut entries = HashMap::new();
        let mut migrated = false;
        if let Ok(raw) = std::fs::read_to_string(&path) {
            if let Ok(parsed) = serde_json::from_str::<HashMap<String, CacheEntry>>(&raw) {
                entries = parsed;
            } else if let Ok(legacy) = serde_json::from_str::<HashMap<String, String>>(&raw) {
                for (k, hex) in legacy {
                    if let Some((img_path, mtime_s)) = k.rsplit_once('|') {
                        if let Ok(mtime) = mtime_s.parse::<u64>() {
                            entries.insert(img_path.to_string(), CacheEntry { mtime, hex });
                            migrated = true;
                        }
                    }
                }
            }
        }
        Self {
            path,
            entries,
            dirty: migrated,
        }
    }

    // Returns cached color for path/mtime or computes and updates in place.
    pub fn get_or_compute(
        &mut self,
        path: &str,
        extractor: impl Fn(&str) -> Option<RGBColor>,
    ) -> Option<RGBColor> {
        let mtime = mtime_secs(path)?;
        if let Some(entry) = self.entries.get(path) {
            if entry.mtime == mtime {
                if let Some(c) = RGBColor::from_hex(&entry.hex) {
                    return Some(c);
                }
            }
        }
        let color = extractor(path)?;
        self.entries.insert(
            path.to_string(),
            CacheEntry {
                mtime,
                hex: color.to_hex(),
            },
        );
        self.dirty = true;
        Some(color)
    }

    // Atomically writes updated cache entries to disk when modified.
    pub fn flush(&mut self) {
        if !self.dirty {
            return;
        }
        if let Ok(json) = serde_json::to_string(&self.entries) {
            if atomic_write(&self.path, json).is_ok() {
                self.dirty = false;
            }
        }
    }
}

fn mtime_secs(path: &str) -> Option<u64> {
    std::fs::metadata(path)
        .and_then(|m| m.modified())
        .ok()
        .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
        .map(|d| d.as_secs())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_cache_miss_calls_extractor_and_caches_in_temp_file() {
        let base = std::env::temp_dir().join(format!("vibe_cc_test_{}", std::process::id()));
        let _ = std::fs::create_dir_all(&base);
        let tmp_img = base.join("img.txt");
        let tmp_cache = base.join("store.json");
        let _ = std::fs::remove_file(&tmp_cache);
        std::fs::write(&tmp_img, "fake image bytes").unwrap();
        let img_str = tmp_img.to_str().unwrap();

        let calls = std::cell::Cell::new(0);
        let mut cache = ColorCache::load_from(tmp_cache.clone());
        let color = cache.get_or_compute(img_str, |_| {
            calls.set(calls.get() + 1);
            Some(RGBColor::new(10, 20, 30))
        });
        assert_eq!(color, Some(RGBColor::new(10, 20, 30)));
        assert_eq!(calls.get(), 1);
        cache.flush();

        let mut cache2 = ColorCache::load_from(tmp_cache.clone());
        let color2 = cache2.get_or_compute(img_str, |_| {
            calls.set(calls.get() + 1);
            Some(RGBColor::new(99, 99, 99))
        });
        assert_eq!(color2, Some(RGBColor::new(10, 20, 30)));
        assert_eq!(calls.get(), 1);

        let _ = std::fs::remove_dir_all(&base);
    }

    #[test]
    fn test_missing_file_returns_none() {
        let base = std::env::temp_dir().join(format!("vibe_cc_miss_{}", std::process::id()));
        let mut cache = ColorCache::load_from(base.join("unused.json"));
        let color = cache.get_or_compute(
            base.join("missing.txt").to_str().unwrap(),
            |_| Some(RGBColor::new(1, 2, 3)),
        );
        assert_eq!(color, None);
    }
}

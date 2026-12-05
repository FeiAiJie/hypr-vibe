use reqwest::redirect::Policy;
use std::net::IpAddr;
use std::time::Duration;
use vibe_common::RGBColor;

const MAX_ART_BYTES: usize = 10 * 1024 * 1024;
const HTTP_TIMEOUT: Duration = Duration::from_secs(5);

// Extracts dominant RGB accent and saturation from a local or HTTP(S) art URL.
pub async fn extract_accent(art_url: &str) -> Option<(RGBColor, f32)> {
    let bytes = load_bytes(art_url).await?;
    tokio::task::spawn_blocking(move || extract_from_bytes(&bytes))
        .await
        .ok()
        .flatten()
}

// Decodes and downsamples image bytes to compute dominant color and saturation.
fn extract_from_bytes(bytes: &[u8]) -> Option<(RGBColor, f32)> {
    let img = image::load_from_memory(bytes).ok()?.thumbnail(128, 128).to_rgb8();
    let pixels = img.into_raw();
    let palette = color_thief::get_palette(&pixels, color_thief::ColorFormat::Rgb, 10, 2).ok()?;
    let dominant = palette.first()?;
    let color = RGBColor::new(dominant.r, dominant.g, dominant.b);
    let (_, saturation, _) = vibe_common::rgb_to_hsv(color);
    Some((color, saturation))
}

// Decodes percent-encoded UTF-8 sequences in a file:// path.
fn percent_decode(input: &str) -> Option<String> {
    let bytes = input.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            let hex = std::str::from_utf8(&bytes[i + 1..i + 3]).ok()?;
            if let Ok(val) = u8::from_str_radix(hex, 16) {
                if val == 0 {
                    return None;
                }
                out.push(val);
                i += 3;
                continue;
            }
        }
        if bytes[i] == 0 {
            return None;
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8(out).ok()
}

// Rejects non-HTTP(S) schemes and local/private network hosts against SSRF.
fn is_allowed_http_url(url_str: &str) -> bool {
    let Ok(url) = reqwest::Url::parse(url_str) else {
        return false;
    };
    if !matches!(url.scheme(), "http" | "https") {
        return false;
    }
    let Some(host) = url.host_str() else {
        return false;
    };
    let lower = host.to_ascii_lowercase();
    if lower == "localhost" || lower.ends_with(".localhost") || lower.ends_with(".local") {
        return false;
    }
    if let Ok(ip) = host.trim_matches(['[', ']']).parse::<IpAddr>() {
        return match ip {
            IpAddr::V4(v4) => {
                !v4.is_loopback()
                    && !v4.is_private()
                    && !v4.is_link_local()
                    && !v4.is_unspecified()
                    && !v4.is_broadcast()
            }
            IpAddr::V6(v6) => {
                !v6.is_loopback()
                    && !v6.is_unspecified()
                    && !v6.is_unique_local()
                    && !v6.is_unicast_link_local()
            }
        };
    }
    true
}

// Loads bounded image bytes from file:// or validated public http(s):// URLs.
async fn load_bytes(art_url: &str) -> Option<Vec<u8>> {
    if let Some(raw_path) = art_url.strip_prefix("file://") {
        let path = percent_decode(raw_path)?;
        return tokio::task::spawn_blocking(move || {
            let meta = std::fs::metadata(&path).ok()?;
            if meta.len() as usize > MAX_ART_BYTES {
                return None;
            }
            std::fs::read(&path).ok()
        })
        .await
        .ok()
        .flatten();
    }
    if !is_allowed_http_url(art_url) {
        return None;
    }
    let client = reqwest::Client::builder()
        .timeout(HTTP_TIMEOUT)
        .redirect(Policy::limited(3))
        .build()
        .ok()?;
    let mut resp = client.get(art_url).send().await.ok()?;
    if !resp.status().is_success() {
        return None;
    }
    if !is_allowed_http_url(resp.url().as_str()) {
        return None;
    }
    if let Some(len) = resp.content_length() {
        if len as usize > MAX_ART_BYTES {
            return None;
        }
    }
    let mut buf = Vec::new();
    while let Some(chunk) = resp.chunk().await.ok()? {
        if buf.len() + chunk.len() > MAX_ART_BYTES {
            return None;
        }
        buf.extend_from_slice(&chunk);
    }
    Some(buf)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn write_test_png(path: &str, r: u8, g: u8, b: u8) {
        let img = image::RgbImage::from_fn(8, 8, |_, _| image::Rgb([r, g, b]));
        img.save(path).unwrap();
    }

    #[tokio::test]
    async fn test_extract_accent_from_local_file_url() {
        let path = "/tmp/vibe_media_daemon_test_art red.png";
        write_test_png(path, 220, 20, 20);

        let url = "file:///tmp/vibe_media_daemon_test_art%20red.png";
        let result = extract_accent(url).await;
        assert!(result.is_some());
        let (color, saturation) = result.unwrap();
        assert!(color.r > 150 && color.g < 80 && color.b < 80);
        assert!(saturation > 0.5);

        std::fs::remove_file(path).ok();
    }

    #[tokio::test]
    async fn test_extract_accent_missing_file_returns_none() {
        let result = extract_accent("file:///tmp/vibe_media_daemon_test_nonexistent_99999.png").await;
        assert!(result.is_none());
    }

    #[tokio::test]
    async fn test_extract_accent_unsupported_scheme_returns_none() {
        let result = extract_accent("not-a-real-scheme://whatever").await;
        assert!(result.is_none());
    }

    #[test]
    fn test_ssrf_blocks_loopback_and_private_urls() {
        assert!(!is_allowed_http_url("http://127.0.0.1:8080/art.png"));
        assert!(!is_allowed_http_url("http://localhost/secret"));
        assert!(!is_allowed_http_url("http://192.168.1.1/admin"));
        assert!(!is_allowed_http_url("http://169.254.169.254/latest"));
        assert!(is_allowed_http_url("https://i.scdn.co/image/abc123"));
    }

    #[tokio::test]
    async fn test_extract_accent_corrupt_image_returns_none() {
        let path = "/tmp/vibe_media_daemon_test_corrupt.png";
        std::fs::write(path, b"this is not a real png file").unwrap();
        let url = format!("file://{}", path);
        let result = extract_accent(&url).await;
        assert!(result.is_none());
        std::fs::remove_file(path).ok();
    }
}

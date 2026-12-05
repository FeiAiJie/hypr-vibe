# Vibe SDDM Theme

Custom SDDM login theme integrated with the `vibe-system` ambient theming engine (wallpaper + color sync, kanji clock, and water-drop login ripple shader).

Layout originally based on [Pixie SDDM](https://github.com/xCaptaiN09/pixie-sddm) by xCaptaiN09 (MIT licensed); substantially diverged since.

## Prerequisites (System Fonts)

This theme does **not** bundle font files — it uses your system-installed fonts configured in `theme.conf`:

- `fontFamily` (default: `Noto Serif CJK JP`) — install `noto-fonts-cjk` or set any system font you prefer.
- `iconFontFamily` (default: `Symbols Nerd Font`) — install `ttf-nerd-fonts-symbols` (or any Nerd Font such as `ttf-jetbrains-mono-nerd`) for the session, battery, and power glyphs.

## Adding Your Own Images (Optional)

No personal avatar or wallpaper images are bundled in this repository:

- **Avatar**: SDDM automatically loads your user face icon from AccountsService (`/var/lib/AccountsService/icons/<username>`) or `~/.face.icon`, falling back to a clean initial badge if none is set. You can also place a custom `avatar.jpg` in `sddm-theme-vibe/assets/` before running `install.sh`.
- **Background**: `sync-sddm-theme.py` automatically syncs your active workspace 1 wallpaper to `/usr/share/sddm/themes/hypr-vibe/assets/vibe-bg.jpg` on every vibe switch. To seed an initial fallback background before the first vibe switch, place a `background.jpg` in `sddm-theme-vibe/assets/` before running `install.sh` (otherwise the greeter renders a solid `backgroundColor`).

## Deploy

Run `sudo ./install.sh` to install static theme files (`Main.qml`, `components/`, `shaders/`, `metadata.desktop`, and any optional images you placed in `assets/`) into `/usr/share/sddm/themes/hypr-vibe/`, owned by root. Files are copied rather than symlinked so the `sddm` user never needs permission to traverse into a home directory.

`theme.conf` and `assets/vibe-bg.jpg` are runtime-updated by `~/.config/hypr/scripts/sync-sddm-theme.py` on every vibe switch (seeded from `theme.conf.template` on first install).

Enable the theme in `/etc/sddm.conf.d/theme.conf`:

```ini
[Theme]
Current=hypr-vibe
```

## Shader

`shaders/login-ripple.frag` is a single-source variant of Quickshell's wallpaper ripple shader (`quickshell/modules/Widgets/shaders/ripple.frag`). Recompile after editing:

```bash
qsb --qt6 -o shaders/login-ripple.frag.qsb shaders/login-ripple.frag
```

# hypr-vibe

A [weather](#3-configure-weather--location-centralized) or [Material (Matugen)](DESIGN.md#dual-theming-ambient-weather--material-3-matugen-theme) driven Rice built around [**Hyprland**](#hyprland), [**Quickshell**](#architecture), [**SDDM**](#sddm-login-theme), and a suite of [**Rust** background daemons](DESIGN.md#shell-scripts--compiled-rust-workspace-19-crates) ([`vibe-system`](DESIGN.md#2-evolution-of-the-theming-engine-vibe-system--matugen)).

There are two modes, Vibe and Matugen:
- [Vibe System](DESIGN.md#2-evolution-of-the-theming-engine-vibe-system--matugen): Utilizes user set [Location data](#3-configure-weather--location-centralized) to poll [Weather](DESIGN.md#weather-data-reliability-journey) to drive theme changes. It utilizes the user's wallpapers defined within a [specific folder structure](#2-import-your-own-media-wallpapers--avatar).
- [Matugen](DESIGN.md#dual-theming-ambient-weather--material-3-matugen-theme): Simple material based color picker for themes, pulls colors from set wallpaper.

---

## Screenshots

<p align="center">
  <img src="assets/screenshots/showcase.webp" alt="hypr-vibe Weather Shaders, Matugen Theming, Workspace Wheel, and Control Panel Carousel" width="100%" />
</p>

<details>
<summary>Browse all 14 individual screenshots</summary>

#### Clean Desktop & Top Islands Bar
![Desktop with Top Islands Bar](assets/screenshots/desktop.webp)

#### Weather System — Snow & Drift Shader Overlay
![Weather Snow Shader Overlay](assets/screenshots/weather-snow.webp)

#### Weather System — Rain & Condensation Shader Overlay
![Weather Rain Shader Overlay](assets/screenshots/weather-rain.webp)

#### Workspace Selector Wheel
![Workspace Selector Wheel](assets/screenshots/workspace-wheel.webp)

#### Matugen & Vibe Engine — Live Theme Switcher
![Control Panel Theme & Matugen](assets/screenshots/controlpanel-theme.webp)

#### Weather & Time Wallpaper Categories Gallery
![Control Panel Wallpapers](assets/screenshots/controlpanel-wallpaper.webp)

#### Control Panel — Appearance & Style
![Control Panel Appearance](assets/screenshots/controlpanel-appearance.webp)

#### Control Panel — Multi-Display Settings
![Control Panel Displays](assets/screenshots/controlpanel-display.webp)

#### Control Panel — Inline Fuzzy Command Search (`SUPER + P`)
![Control Panel Command Search](assets/screenshots/controlpanel-search.webp)

#### Control Panel — App Drawer
![Control Panel App Drawer](assets/screenshots/controlpanel-appdrawer.webp)

#### Control Panel — System Usage & Top Processes
![Control Panel Usage](assets/screenshots/controlpanel-usage.webp)

#### Control Panel — Audio Devices, EQ & Echo Show Speaker
![Control Panel Audio](assets/screenshots/controlpanel-audio.webp)

#### Control Panel — Live Keybinds Cheatsheet (`SUPER + /`)
![Control Panel Keybinds](assets/screenshots/controlpanel-keybinds.webp)

#### Control Panel — Power Profile & Session Actions
![Control Panel Power](assets/screenshots/controlpanel-power.webp)

</details>

---

## Architecture

> For a deep dive into the design philosophy, theories tested, retired approaches, and engineering lessons behind this stack, see **[DESIGN.md](DESIGN.md)**.

```
hypr-vibe/
├── DESIGN.md             # Design philosophy, architectural evolution, and engineering lessons
├── hypr/                 # Modular Hyprland Lua config, hypridle, display/sync scripts
├── nano/                 # GNU nano config with syntax highlighting and Kitty ANSI theme mapping
├── quickshell/           # Glassmorphism top/side bar, Control Panel, widgets, shaders, standalone lockscreen
├── pam/                  # Minimal PAM config for standalone Quickshell lockscreen
├── polkit/               # Optional polkit rule allowing wheel power actions under inhibitors/multi-session
├── vibe-system/daemon/   # Rust workspace (19 crates: vibe-engine, vibe-manager, ricectl, relays, daemons)
├── sddm-theme-vibe/      # Vibe-synced SDDM greeter with kanji clock and ripple shader
├── scripts/              # matugen-theme and sync-obsidian-theme palette controllers
├── systemd/              # Portable systemd --user service units
└── install.sh            # Builds Rust binaries and installs configs + units
```

---

## Prerequisites

### Hyprland
This rice is designed around Hyprland.

### Core Dependencies
- **Compositor & Shell**: `hyprland`, `hypridle`, `quickshell` (Qt 6.8+), `sddm`
- **Build**: `rust` / `cargo`
- **Core Utilities**: `jq`, `python`, `curl`, `pipewire`, `pipewire-pulse`, `wireplumber`, `playerctl`, `cliphist`, `wl-clipboard`, `libnotify`, `zenity`, `kitty`
- **Material 3 Theming**: [`matugen`](DESIGN.md#dual-theming-ambient-weather--material-3-matugen-theme), `ffmpeg` (for GIF/MP4 wallpaper frame extraction)

Any deviations will require manual setup. This rice is meant to be lean and extensible with as little dependencies as possible.

### System Fonts (No Fonts Bundled)
This repository does **not** bundle proprietary or third-party font files — it uses your system-installed fonts:
- **UI / Monospace / Icons**: `ttf-jetbrains-mono-nerd` (or `ttf-meslo-nerd`), `ttf-nerd-fonts-symbols`, `ttf-material-symbols-variable` (or Material Symbols Outlined), `inter-font`, `noto-fonts-cjk`
- **Optional weather-mood typography** (used by `vibe-manager` when installed, with clean fallbacks): `Rubik`, `Lexend`, `Manrope`, `Karla`, `Sora`, `Space Grotesk`, `Outfit`, `Archivo`, `Bebas Neue`

### Optional Integrations
- **Audio Visualizer / EQ**: [`cava`](DESIGN.md#audio-reactive-rgb-pipe-stall), [`easyeffects`](#optional-services--configuration)
- [**RGB Hardware Sync**](#optional-services--configuration): [`openrgb`](DESIGN.md#openrgb-openlinkhub-protocol-drift), `ckb-next`, Govee LAN-enabled lamps, [`OpenLinkHub`](DESIGN.md#openrgb-openlinkhub-protocol-drift) (Corsair peripheral battery)
> **Note:** This may change in the future, there is a desire to make a central peripheral and rgb management system. 
- [**Gamepad Workspace Wheel**](#optional-services--configuration): `python-evdev`
- [**SDDM Wallpaper Conversion**](#sddm-login-theme): `python-pillow` (falls back to raw copy if absent)
- [**Lockscreen AI Taunts**](#standalone-lockscreen): local `ollama` serving `qwen3:0.6b` on `localhost:11434` (falls back to built-in lines if absent)

---

## Installation

```bash
git clone https://github.com/FeiAiJie/hypr-vibe.git
cd hypr-vibe
./install.sh
```

[`install.sh`](install.sh) builds the [Rust workspace](DESIGN.md#shell-scripts--compiled-rust-workspace-19-crates) in release mode, installs binaries into `~/.config/hypr/scripts/` (and `get_workspace_icons` into `~/.config/quickshell/scripts/`), installs [`matugen-theme`](DESIGN.md#dual-theming-ambient-weather--material-3-matugen-theme) and [`sync-obsidian-theme`](#obsidian-live-theme-sync) to `~/.local/bin/`, copies configs without overwriting existing machine-specific files, installs [systemd user units](#optional-services--configuration), and creates the [wallpaper category folders](#2-import-your-own-media-wallpapers--avatar) under `~/Pictures/Wallpapers/`.

### 1. Generate Display & Workspace Configs
Once inside Hyprland, [auto-detect monitors](DESIGN.md#monitor-topology-portability) and generate `monitors.lua`, `workspaces.lua`, and `display.json`:

```bash
~/.config/hypr/scripts/setup-display-config.sh
hyprctl reload
```

> **Note:** Only `.example` templates are tracked in git for `monitors.lua`, `workspaces.lua`, `display.json`, `weather-vibes.conf`, `rgb-devices.conf`, and `presets.json`.

### 2. Import Your Own Media (Wallpapers & Avatar)
No personal images or wallpapers are bundled in this repository:

- **Wallpapers**: Drop images (`.png`, `.jpg`, `.webp`, `.gif`, or `.mp4` loops) into the folders created under `~/Pictures/Wallpapers/`:
  ```
  ~/Pictures/Wallpapers/
  ├── clear/  cloudy/  overcast/  rain/  fog/  snow/  storm/
  └── morning/  day/  dusk/  evening/  night/
  ```
  `vibe-wallpaper-pool` picks up to 10 workspace wallpapers matching the active `<weather>-<time>` vibe. Save custom per-workspace [Matugen](DESIGN.md#dual-theming-ambient-weather--material-3-matugen-theme) presets using the [Control Panel](#keybinds) (see [presets.json.example](quickshell/presets.json.example)).
- **Profile Avatar**: Open **Control Panel (`SUPER + Y`) → Profile** to pick any image from disk or copy the avatar to `~/.config/quickshell/avatar.png`. Without an image, Quickshell displays a clean fallback icon.
- <a id="standalone-lockscreen"></a>**Standalone Lockscreen (Quickshell)**: Runs as an [isolated process](DESIGN.md#retiring-expandedpane) (`quickshell -n -p ~/.config/quickshell/lockscreen.qml`) decoupled from the main `shell.qml` bar/widgets so shell crashes or post-wake restarts never drop the session lock. Install the [PAM service](pam/quickshell-lockscreen) once:
  ```bash
  sudo install -m 644 pam/quickshell-lockscreen /etc/pam.d/quickshell-lockscreen
  ```
  Drop any audio files (`.mp3`, `.ogg`, `.opus`, `.flac`, `.wav`, `.m4a`) into `~/.config/quickshell/sounds/`, then choose your **Ambient** and **Lockout / Breach** tracks in **Control Panel (`SUPER + Y`) → Audio → Lockscreen Audio** (adding files to that folder automatically expands the available selections).
- <a id="sddm-login-theme"></a>**SDDM Login Theme (Optional)**: See [sddm-theme-vibe/README.md](sddm-theme-vibe/README.md) for installing with `sudo ./sddm-theme-vibe/install.sh` and supplying optional fallback `avatar.jpg` / `background.jpg`.

### 3. Configure Weather & Location (Centralized)
Location is managed centrally through Quickshell and stored in `~/.config/hypr/weather-vibes.conf` (read by [`vibe-engine`](DESIGN.md#weather-data-reliability-journey), Quickshell weather widgets, and the [precipitation overlay](DESIGN.md#retiring-wrain--hyprsnow--precipitationoverlayqml)):

- **Automatic**: On first launch without configured coordinates, Quickshell automatically detects approximate city via IP geolocation and populates `~/.config/hypr/weather-vibes.conf`.
- **Manual Search**: Open **Control Panel (`SUPER + Y`) → Time & Location** to search for any city (Open-Meteo geocoding) or enter custom `LAT` / `LON` coordinates.

---

## Keybinds

| Bind | Action |
|---|---|
| `SUPER + Return` | Open Kitty terminal |
| `SUPER + Grave` | Open floating Kitty terminal |
| `SUPER + B` | Launch browser (`qutebrowser`) |
| `SUPER + Space` | Toggle App Launcher |
| `SUPER + Y` | Toggle Control Panel |
| `SUPER + P` | Open Control Panel inline Fuzzy Search |
| `SUPER + /` | Open Live Keybinds Cheatsheet |
| `SUPER + Escape` | Toggle [Power Menu](#polkit-power-rule) |
| `SUPER + Shift + L` | [Lock screen](#standalone-lockscreen) |
| `SUPER + Shift + A` | Toggle desktop widget edit/drag mode |
| `SUPER + Mouse Wheel` | Open / step Workspace Selector Wheel |
| `SUPER + Q` / `SUPER + V` | Close window / toggle floating |
| `SUPER + H/J/K/L` | Focus left / down / up / right |
| `SUPER + Arrow Keys` | Smart swap / split vertical-horizontal |
| `SUPER + 1..0` | Switch workspace 1–10 |
| `SUPER + Shift + 1..0` | Move active window to workspace 1–10 |
| `SUPER + Ctrl + 1..0` | Silently move active window to workspace 1–10 |
| `Print` | Open Quickshell Screenshot Dialog |

---

## Optional Services & Configuration

Enable any optional systemd user services you want after running [`./install.sh`](#installation):

```bash
# OpenRGB / Govee LAN / ckb-next vibe sync (also set OPENRGB_ENABLED=1 in ~/.config/hypr/rgb-devices.conf)
systemctl --user enable --now vibe-rgb.service

# EasyEffects preset watcher for Quickshell audio menu
systemctl --user enable --now preset-watcher-relay.service

# EasyEffects PipeWire routing watchdog (set HESUVI_SINK=... in the unit if using HeSuVi 7.1)
systemctl --user enable --now audio-routing-watchdog.service

# Automatic Steam Link audio switching
systemctl --user enable --now steam-link-audio-switch.service

# Gamepad D-pad/stick Workspace Selector Wheel listener
systemctl --user enable --now workspace-wheel-gamepad.service
```

- <a id="obsidian-live-theme-sync"></a>**Obsidian Live Theme Sync**: [`sync-obsidian-theme`](scripts/sync-obsidian-theme) automatically discovers vaults from `~/.config/obsidian/obsidian.json` (or `OBSIDIAN_VAULTS=/path/a:/path/b`), writes `.obsidian/snippets/hypr-vibe-live.css` (compatible with both core Obsidian tokens and AnuPpuccin `--ctp-custom-*`), and enables the snippet on every [Matugen/Vibe](DESIGN.md#dual-theming-ambient-weather--material-3-matugen-theme) palette change.
- **GNU nano Theming**: [`nano/nanorc`](nano/nanorc) (seeded to `~/.nanorc` by [`install.sh`](install.sh) when no user nano config exists) enables bundled syntax highlighting and maps nano UI elements onto Kitty's live Vibe/Matugen ANSI slots (`color0`–`color15`).
- <a id="polkit-power-rule"></a>**Polkit Rule for Power Actions (Optional, Recommended without a GUI Polkit Agent)**: If ran without a GUI polkit agent and want Shutdown/Reboot/Suspend/Hibernate buttons to work reliably when [inhibitors or secondary SSH sessions](DESIGN.md#lua-hyprland-and-power-resilience) are active:
  ```bash
  sudo install -m 644 polkit/05-wheel-power.rules /etc/polkit-1/rules.d/05-wheel-power.rules
  ```
- **Secondary storage mount**: System storage widgets automatically monitor `/` plus the first mounted drive under `/mnt/`, `/media/`, or `/run/media/`. Set `VIBE_STORAGE_MOUNT=/path/to/mount` to pin a specific mount point.
- **HDR / Multi-GPU**: See commented opt-in toggles in [`hypr/conf.d/render.lua`](hypr/conf.d/render.lua) (HDR) and [`hypr/conf.d/misc.lua`](hypr/conf.d/misc.lua) (`no_hardware_cursors`).

---

## Companion Projects

- **[echo-show-panel](https://github.com/FeiAiJie/echo-show-panel)**: Dedicated 1st Gen Amazon Echo Show 5 (`960×480`) touch companion panel running over an isolated Hermes-KMS + Weston kiosk session with live Vibe/Matugen theme sync, Apps/Games launchers, MPRIS/Cava media controls, embedded YouTube, PipeWire speaker routing, and Star-Rain clock screensaver.

---

## Feedback & Contributions

Recommendations, ideas, and feedback are always welcome! If installed and a bug is found, something breaks (i.e. hit an edge case for hardware), or have a feature request, please don't hesitate to [open an issue](https://github.com/FeiAiJie/hypr-vibe/issues).

---

## Development Note

This project was developed with AI assistance for architecture, coding, refactoring, debugging, and convenience. All the features were tested and verified live on hardware, two different AMD systems. Doing this all by hand would've taken forever and there are videogames that need playing.

---

## Credits & License

- SDDM layout originally inspired by [Pixie SDDM](https://github.com/xCaptaiN09/pixie-sddm) by xCaptaiN09 (MIT).
- Released under the [MIT License](LICENSE) — Copyright (c) 2026 FeiAiJie.

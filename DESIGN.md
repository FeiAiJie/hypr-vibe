# hypr-vibe — Design & Engineering Architecture

This document explains the [`hypr-vibe`](README.md) structure. Design theories tested, the approaches that failed, and architectural decisions that shaped the [Hyprland](README.md#hyprland) + [Quickshell](#5-shell-evolution-from-monolithic-drawer-to-modular-surfaces) + [Rust](#shell-scripts--compiled-rust-workspace-19-crates) desktop stack.

---

## 1. Layered Design Philosophy

`hypr-vibe` is built as a five-layer dependency stack rather than a loose collection of dotfiles:

```text
Display Physics (mixed-DPI multi-monitor geometry & roles)
       │
       ▼
Palette & State Engine (vibe-system Rust daemons + matugen-theme)
       │   └─ single source of truth: ~/.cache/vibe_state.json & matugen_theme.json
       ▼
Visual Language (Material You glassmorphism: tonal surface ladder + GlassSheen + Hyprland blur)
       │
       ▼
Shell Structure & Motion (plugin TopBar, AOD/OSD/Menu split, Control Panel, Workspace Wheel)
       │
       ▼
Implementation Constraints (physicalPixelDensity scaling, Material easing, isolated lockscreen)
```

Every layer constrains the one above it:
- **[Glassmorphism](#4-visual-language--blur-tuning) reads live state, not static colors.** Rather than creating a standalone theme wrapper (`GlassSurface.qml`) that would duplicate color logic, the shell derives its entire tonal ladder (`surfaceContainerLowest` through `surfaceContainerHighest`, `surfaceAod`, `surfaceOsd`, `surfaceMenu`, `sheenHighlight`, `sheenShadow`) directly from [`VibeColors.qml`](quickshell/modules/bar/VibeColors.qml). Swapping between [weather-driven vibes](#2-evolution-of-the-theming-engine-vibe-system--matugen) and [Material 3 wallpaper themes](#dual-theming-ambient-weather--material-3-matugen-theme).
- **Physical pixel density prevents mixed-DPI drift.** Sizing QML chrome in flat pixels produces noticeably different sizes on high-density ultrawide vs. standard 1080p monitors. Every bar, popup, dialog, and [shader](#3-native-wallpaper--weather-shaders-retiring-external-daemons) scales through a shared `screenScale` factor derived from each monitor's physical pixel density.

---

## 2. Evolution of the Theming Engine (`vibe-system` & Matugen)

### Shell Scripts → Compiled Rust Workspace (19 Crates)
The Vibe engine began as Python and shell scripts. It was rewritten into a Cargo workspace ([`vibe-system/daemon/`](vibe-system/daemon/)) of standalone Rust binaries ([`vibe-engine`](vibe-system/daemon/crates/vibe-engine), [`vibe-manager`](vibe-system/daemon/crates/vibe-manager), [`vibe-ui`](vibe-system/daemon/crates/vibe-ui), [`vibe-rgb-daemon`](vibe-system/daemon/crates/vibe-rgb-daemon), [`vibe-media-daemon`](vibe-system/daemon/crates/vibe-media-daemon), [`vibe-wallpaper-pool`](vibe-system/daemon/crates/vibe-wallpaper-pool), [`vibe-workspace`](vibe-system/daemon/crates/vibe-workspace), [`vibe-window-layout`](vibe-system/daemon/crates/vibe-window-layout), [`vibe-notify`](vibe-system/daemon/crates/vibe-notify), [`ricectl`](vibe-system/daemon/crates/ricectl), [`cursor-edge-warp`](vibe-system/daemon/crates/cursor-edge-warp) (not necessary if monitors are the same size), [`systemd-error-notify`](vibe-system/daemon/crates/systemd-error-notify), and PipeWire/EasyEffects relays):
- **Zombie reaping lesson:** Early loop-based daemons called `std::process::Command::spawn()` without retaining or reaping the `Child` handle, leaking one zombie process per trigger. Migrating long-running daemons to `tokio::process::Command` eliminated process leaks.
- **CLI consolidation (`ricectl`):** Eighteen one-shot helper scripts under `hypr/scripts/` were audited and consolidated into a single Rust CLI (`ricectl`) covering audio routing, Bluetooth, IME, and silent workspace window moves.

### Weather Data Reliability Journey
Three real-world bugs forced the weather pipeline to evolve:
1. **Unconfigured geolocation fallback:** An early weather widget queried `wttr.in/?format=j1` without explicit coordinates, silently resolving to an ISP geolocation ~25 miles away from the configured `LAT`/`LON` in `weather-vibes.conf`. Centralizing location in `weather-vibes.conf` (populated via Open-Meteo geocoding or IP fallback in [Quickshell's Time & Location menu](README.md#3-configure-weather--location-centralized)) unified every consumer.
2. **False-positive rain triggers:** `wttr.in` reports `"Patchy rain nearby"` up to 30 minutes before actual precipitation, which matched naive substring checks (`contains("rain")`) and prematurely launched [rain effects](#retiring-wrain--hyprsnow--precipitationoverlayqml) on dry days. Mapping `"patchy"` explicitly to `overcast` fixed premature transitions.
3. **Stale upstream weather provider:** When `wttr.in`'s upstream feed repeatedly reported rain under clear skies, `vibe-engine` was switched to **Open-Meteo** (keyless WMO weather codes) as its primary source, keeping `wttr.in` strictly as a fallback. Cold-boot blank cards were fixed by having weather widgets read `~/.cache/weather_full.json` immediately on startup via `FileView` before the first live fetch completes.

### Dual Theming: Ambient Weather + Material 3 (`matugen-theme`)
To support both atmospheric weather/time rotation and per-workspace wallpaper theming without tearing apart the palette contract:
- **[`matugen-theme`](scripts/matugen-theme)** generates Material 3 palettes per workspace (supporting `tonal-spot`, `fidelity`, `expressive`, `vibrant`, `content`, and `monochrome` in dark or light mode) and pre-warms palettes into `~/.cache/matugen_palettes.json` keyed by path, mtime, scheme, and mode so switching curated presets is instantaneous.
- **Live compositor sync without full reloads:** [`VibeColors.qml`](quickshell/modules/bar/VibeColors.qml), [`matugen-theme`](scripts/matugen-theme), and [`vibe-ui`](vibe-system/daemon/crates/vibe-ui) push border/glow updates directly to Hyprland via `hyprctl eval`, while [`colors.lua`](hypr/conf.d/colors.lua) reads the same JSON state files at startup/reload.
- **Downstream palette parity:**
  - **Kitty**: Early versions only updated background/foreground, leaving the 16-color ANSI table static. `vibe-ui` now synthesizes a full semantic ANSI palette using HSV saturation/value derived from the active accent while keeping semantic hues readable.
  - **SDDM ([`sddm-theme-vibe`](sddm-theme-vibe/README.md))**: [`install.sh`](sddm-theme-vibe/install.sh) sets setgid group ownership on `assets/` and user ownership on the two dynamic files (`vibe-bg.jpg`, `theme.conf`) because Python's `shutil.copy()` invokes `chmod` (`copymode`), which requires file ownership rather than group write alone.
  - **Obsidian ([`sync-obsidian-theme`](scripts/sync-obsidian-theme))**: Discovers vaults from `~/.config/obsidian/obsidian.json` (or `OBSIDIAN_VAULTS`), writes a live `.obsidian/snippets/hypr-vibe-live.css` targeting both core Obsidian HSL tokens and AnuPpuccin `--ctp-custom-*` variables, and relies on Obsidian's file watcher for zero-restart theme transitions.

---

## 3. Native Wallpaper & Weather Shaders (Retiring External Daemons)

### Retiring `awww` + `vibe-listener` → `Wallpaper.qml`
External wallpaper daemons (`awww-daemon` + a Hyprland IPC listener binary) introduced race conditions across mixed-aspect monitors and could not share Quickshell's transition or fit state. Moving wallpaper rendering directly into Quickshell ([`Wallpaper.qml`](quickshell/modules/Widgets/Wallpaper.qml), one `WlrLayer.Background` window per monitor reading `~/.cache/vibe_state.json`) unlocked:
- **Water-drop ripple shader transitions ([`ripple.frag`](quickshell/modules/Widgets/shaders/ripple.frag)):** Uses explicit `ShaderEffectSource` providers and computes exact `farCorner` reach so the ripple clears even 32:9 / 21:9 ultrawides smoothly.
- **Unified fit modes (`cover`, `smart`, `fit`, `stretch`):** Including ambient-blurred Smart framing for mismatched aspect ratios, GIFs, and MP4 loops.

### Retiring `wrain` & `hyprsnow` → `PrecipitationOverlay.qml`
Third-party particle overlays (`wrain-bin`, `hyprsnow`) were replaced by native Qt 6 GLSL fragment shaders ([`rain.frag`](quickshell/modules/Widgets/shaders/rain.frag), [`snow.frag`](quickshell/modules/Widgets/shaders/snow.frag)) rendered on a [`WlrLayer.Background` surface](quickshell/modules/Widgets/PrecipitationOverlay.qml):
- Driven by live [`weather_full.json`](#weather-data-reliability-journey) wind direction, precipitation intensity, and astronomical sun-position calculations (producing real directional specular/Fresnel glints on droplets and snowflakes).
- Frost vignettes and bottom-edge snow drift accumulate purely inside the shader as a function of elapsed time and intensity — zero persisted state, zero external daemon processes, and automatic fullscreen suppression.
> **NOTE:** There may be changes to these shaders in the near future as they are tested.

---

## 4. Visual Language & Blur Tuning

A dedicated glassmorphism pass unified every surface without altering readability math:
- **Alpha separation by elevation:** Base scrim colors kept their `bg`-weighted contrast ratios while dropping surface alpha to `0.60–0.80` (with higher opacity on stacked dropdowns to avoid double-translucency legibility loss).
- **[`GlassSheen.qml`](quickshell/modules/Widgets/GlassSheen.qml):** A lightweight top-highlight / bottom-shade gradient overlay mirroring parent corner radii gives surfaces subtle physical depth.
- **Selective Hyprland blur-behind:** A wildcard [`quickshell-.*` layer rule](hypr/conf.d/rules.lua) enables blur (`ignore_alpha = 0.05`) across bars, popups, and OSDs, paired with explicit `blur = false` overrides for fullscreen transparent layers (`quickshell-wallpaper`, `quickshell-precipitation`, `quickshell-controlpanel`, `quickshell-workspacewheel`) so full-screen overlays never cast unwanted rectangular blur halos around rounded cards.
- **Layer enum verification:** `qmllint` caught `WlrLayershell.Overlay` / `WlrLayershell.Top` evaluating to `undefined` in Quickshell; all surfaces were standardized onto `WlrLayer.Overlay` / `WlrLayer.Top` / `WlrLayer.Bottom` / `WlrLayer.Background`.

---

## 5. Shell Evolution: From Monolithic Drawer to Modular Surfaces

### Retiring `ExpandedPane`
Early iterations crammed media, notifications, workspaces, weather, calendar, connectivity, stats, and power into one floating notch drawer (`ExpandedPane.qml`). That design was retired in favor of three clear interaction classes:
1. **AOD ([`WidgetBase.qml`](quickshell/modules/Widgets/base/WidgetBase.qml), `WlrLayer.Bottom`)**: Glanceable, non-occluding, static, desktop widgets (Clock, Calendar, Weather, System Usage/Temps/Storage, Now Playing + Cava visualizer, Notes, Flashcards, Calculator, Coffee Timer) with per-monitor positioning and [`SUPER + Shift + A`](README.md#keybinds) drag editing.
2. **OSD ([`OsdBase.qml`](quickshell/modules/Widgets/base/OsdBase.qml), `WlrLayer.Overlay`)**: Transient auto-dismissing feedback ([`VolumeOsd.qml`](quickshell/modules/Widgets/VolumeOsd.qml)) that never steals focus.
3. **Interactive Menus ([`ControlPanel.qml`](quickshell/modules/Widgets/ControlPanel.qml), [`WorkspaceWheelOverlay.qml`](quickshell/modules/Widgets/WorkspaceWheelOverlay.qml), [`PowerConfirm.qml`](quickshell/modules/bar/PowerConfirm.qml))**:
   - **Plugin-driven TopBar ([`PluginRegistry.qml`](quickshell/modules/bar/PluginRegistry.qml) + [`bar.json`](quickshell/bar.json))**: Inspired by Omarchy's modular bar architecture, every bar pill is a self-contained plugin (`manifest.json` + `BarWidget.qml`) arranged across five configurable zones (`left`, `centerLeft`, `center`, `centerRight`, `right`) with selectable bar styles (`hug`, `float`, `rect`, `islands`) and layout presets.
   - **Consolidated Control Panel ([`SUPER + Y`](README.md#keybinds))**: Replaced scattered popups with a two-pane Control Center using staged Accept/Discard drafts and **inline full-tree fuzzy Command Search ([`SUPER + P`](README.md#keybinds), [`CommandSearchView.qml`](quickshell/modules/Widgets/controlpanel/CommandSearchView.qml))** embedded directly inside the Control Panel rather than spawning a separate overlay window.
   - **Workspace Selector Wheel (`SUPER + Scroll` / [gamepad](README.md#optional-services--configuration))**: Radial Kanji workspace previewer with live switching and [zero compositor blur halo](#4-visual-language--blur-tuning).
   - **[Standalone PAM Lockscreen](README.md#standalone-lockscreen) ([`lockscreen.qml`](quickshell/lockscreen.qml))**: Intentionally launched as an isolated `quickshell -n` process decoupled from [`shell.qml`](quickshell/shell.qml), so main-shell restarts, QML hot-reloads, or post-wake crashes can never drop an active screen lock. This was mostly a gag/joke design that was kept in the system.

---

## 6. Hardware, Audio & Portability Engineering Lessons

- <a id="openrgb-openlinkhub-protocol-drift"></a>**OpenRGB vs. OpenLinkHub SDK Protocol Drift:** Upgrading OpenRGB to `1.1` (SDK protocol v6) broke `openrgb2 0.3.0`'s `ZoneFlags` parsing, while bumping globally to protocol v6 broke OpenLinkHub's Go bridge (which implements protocol v5 and hangs silently on v6 handshakes). `OpenRGBClient::connect()` now takes an explicit per-server protocol version (v6 for OpenRGB on `6742`, v5 for OpenLinkHub on `6743`) with 3-second timeouts, dynamic controller discovery by count/name, and an `ExecStartPre` readiness poll on `openrgb --list-devices` (raw TCP port checks succeeded before SMBus RAM enumeration finished).
- <a id="audio-reactive-rgb-pipe-stall"></a>**Audio-Reactive RGB Pipe Stall & Auto-Gain:** [`vibe-rgb-daemon`](vibe-system/daemon/crates/vibe-rgb-daemon) initially read 1 line per 50 ms tick from a 60 FPS `cava` stream (~3 lines/tick), filling the kernel pipe buffer after multi-day uptime and freezing RGB reactivity on stale audio. Draining up to 16 buffered lines per tick and normalizing against a slow-decaying recent `min`/`max` envelope (`level_min`/`level_max`) keeps both loud mastered music and quiet game SFX equally dynamic.
- <a id="monitor-topology-portability"></a>**Monitor-Topology Portability:** Hardcoded connector names (`DP-2`, `HDMI-A-3`) were eliminated via [`setup-display-config.sh`](hypr/scripts/setup-display-config.sh), which uses the same resolution-first heuristic as [`shell.qml`](quickshell/shell.qml) to generate `monitors.lua`, `workspaces.lua`, and `display.json`.
- <a id="lua-hyprland-and-power-resilience"></a>**Lua Hyprland Fork & [Power Action](README.md#polkit-power-rule) Resilience:** Dispatcher calls use the Lua Hyprland syntax (`hl.dsp.focus(...)`, `hl.dsp.window.move(...)`, `hl.dsp.exit()`, `hl.dsp.dpms(...)`) with clean fallbacks to vanilla `hyprctl dispatch` syntax. Power actions run `systemctl <verb> || systemctl <verb> -i`, capture `stderr` into critical notifications so failures are never silent, and ship an optional [`polkit/05-wheel-power.rules`](polkit/05-wheel-power.rules) for setups without a GUI polkit authentication agent.

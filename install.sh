#!/usr/bin/env bash
# Builds Rust binaries and installs hypr-vibe configs, scripts, and user units.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HYPR_DEST="$HOME/.config/hypr"
QS_DEST="$HOME/.config/quickshell"
BIN_DEST="$HOME/.local/bin"
SYSTEMD_DEST="$HOME/.config/systemd/user"
WALLPAPER_ROOT="$HOME/Pictures/Wallpapers"

SKIP_BUILD=0
NO_ENABLE=0

for arg in "$@"; do
    case "$arg" in
        --skip-build) SKIP_BUILD=1 ;;
        --no-enable)  NO_ENABLE=1 ;;
        -h|--help)
            cat <<'EOF'
Usage: ./install.sh [--skip-build] [--no-enable]

  --skip-build  Skip compiling the Rust workspace in vibe-system/daemon
  --no-enable   Install systemd user units without enabling/starting them
EOF
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

echo "==> Checking dependencies"
missing_req=()
for cmd in cargo hyprctl quickshell jq python3 curl pactl; do
    command -v "$cmd" >/dev/null 2>&1 || missing_req+=("$cmd")
done
if [[ ${#missing_req[@]} -gt 0 ]]; then
    echo "Warning: missing recommended tools: ${missing_req[*]}"
fi

missing_opt=()
for cmd in matugen ffmpeg playerctl cliphist wl-paste hypridle cava zenity openrgb easyeffects; do
    command -v "$cmd" >/dev/null 2>&1 || missing_opt+=("$cmd")
done
if [[ ${#missing_opt[@]} -gt 0 ]]; then
    echo "Note: optional tools not installed: ${missing_opt[*]}"
fi

# 1. Build Rust binaries.
DAEMON_DIR="$REPO_DIR/vibe-system/daemon"
if [[ "$SKIP_BUILD" -eq 0 ]]; then
    if ! command -v cargo >/dev/null 2>&1; then
        echo "Error: cargo is required to build vibe-system binaries (or pass --skip-build)." >&2
        exit 1
    fi
    echo "==> Building vibe-system Rust workspace (release)"
    cargo build --release --manifest-path "$DAEMON_DIR/Cargo.toml"
fi

# 2. Install Hyprland configuration without overwriting user-generated files.
echo "==> Installing Hyprland config to $HYPR_DEST"
mkdir -p "$HYPR_DEST/conf.d" "$HYPR_DEST/scripts"
for f in hyprland.lua hypridle.conf hl.meta.lua .luarc.json; do
    cp "$REPO_DIR/hypr/$f" "$HYPR_DEST/$f"
done
for f in "$REPO_DIR/hypr/conf.d/"*.lua; do
    cp "$f" "$HYPR_DEST/conf.d/$(basename "$f")"
done
for f in "$REPO_DIR/hypr/conf.d/"*.example "$REPO_DIR/hypr/"*.example; do
    [[ -e "$f" ]] || continue
    rel="${f#"$REPO_DIR/hypr/"}"
    cp "$f" "$HYPR_DEST/$rel"
done

# Seed machine-specific configs from examples only when absent.
seed_if_missing() {
    local src="$1" dst="$2"
    if [[ ! -e "$dst" ]]; then
        cp "$src" "$dst"
        echo "    Seeded $dst from example"
    fi
}
seed_if_missing "$REPO_DIR/hypr/conf.d/monitors.lua.example" "$HYPR_DEST/conf.d/monitors.lua"
seed_if_missing "$REPO_DIR/hypr/conf.d/workspaces.lua.example" "$HYPR_DEST/conf.d/workspaces.lua"
seed_if_missing "$REPO_DIR/hypr/display.json.example" "$HYPR_DEST/display.json"
seed_if_missing "$REPO_DIR/hypr/weather-vibes.conf.example" "$HYPR_DEST/weather-vibes.conf"
seed_if_missing "$REPO_DIR/hypr/rgb-devices.conf.example" "$HYPR_DEST/rgb-devices.conf"

# Copy shell/python scripts into ~/.config/hypr/scripts.
for f in "$REPO_DIR/hypr/scripts/"*; do
    [[ -f "$f" ]] || continue
    install -m 0755 "$f" "$HYPR_DEST/scripts/$(basename "$f")"
done

# 3. Install Quickshell configuration without overwriting personal layouts/presets.
echo "==> Installing Quickshell config to $QS_DEST"
mkdir -p "$QS_DEST/scripts" "$QS_DEST/sounds"
cp -r "$REPO_DIR/quickshell/modules" "$QS_DEST/"
cp -r "$REPO_DIR/quickshell/docs" "$QS_DEST/"
cp "$REPO_DIR/quickshell/shell.qml" "$QS_DEST/shell.qml"
cp "$REPO_DIR/quickshell/lockscreen.qml" "$QS_DEST/lockscreen.qml"
cp "$REPO_DIR/quickshell/presets.json.example" "$QS_DEST/presets.json.example"
cp "$REPO_DIR/quickshell/notification_filters.json.example" "$QS_DEST/notification_filters.json.example"
for f in "$REPO_DIR/quickshell/scripts/"*; do
    [[ -f "$f" ]] || continue
    install -m 0755 "$f" "$QS_DEST/scripts/$(basename "$f")"
done
for f in bar.json widget.json flashcards-japanese.json flashcards-mandarin.json; do
    seed_if_missing "$REPO_DIR/quickshell/$f" "$QS_DEST/$f"
done

# 4. Install compiled Rust binaries.
RELEASE_DIR="$DAEMON_DIR/target/release"
if [[ -d "$RELEASE_DIR" ]]; then
    echo "==> Installing compiled binaries"
    HYPR_BINS=(
        audio-routing-watchdog
        cursor-edge-warp
        pactl-relay
        preset-watcher-relay
        ricectl
        steam-link-audio-switch
        systemd-error-notify
        vibe-engine
        vibe-manager
        vibe-media-daemon
        vibe-notify
        vibe-rgb-daemon
        vibe-ui
        vibe-wallpaper-pool
        vibe-window-layout
        vibe-workspace
    )
    for bin in "${HYPR_BINS[@]}"; do
        if [[ -x "$RELEASE_DIR/$bin" ]]; then
            install -m 0755 "$RELEASE_DIR/$bin" "$HYPR_DEST/scripts/$bin"
        fi
    done
    if [[ -x "$RELEASE_DIR/workspace-icons" ]]; then
        install -m 0755 "$RELEASE_DIR/workspace-icons" "$QS_DEST/scripts/get_workspace_icons"
    fi
else
    echo "Note: $RELEASE_DIR not found; skipped installing compiled binaries."
fi

# 5. Install matugen-theme and sync-obsidian-theme controllers into ~/.local/bin.
echo "==> Installing theme controllers to $BIN_DEST/"
mkdir -p "$BIN_DEST"
install -m 0755 "$REPO_DIR/scripts/matugen-theme" "$BIN_DEST/matugen-theme"
install -m 0755 "$REPO_DIR/scripts/sync-obsidian-theme" "$BIN_DEST/sync-obsidian-theme"

# Seed nano config with syntax highlighting and Kitty ANSI palette mapping if absent.
if [[ ! -e "$HOME/.nanorc" && ! -e "$HOME/.config/nano/nanorc" ]]; then
    cp "$REPO_DIR/nano/nanorc" "$HOME/.nanorc"
    echo "    Seeded $HOME/.nanorc"
fi

# 6. Install systemd user units.
echo "==> Installing systemd user units to $SYSTEMD_DEST"
mkdir -p "$SYSTEMD_DEST"
for unit in "$REPO_DIR/systemd/"*.service; do
    [[ -f "$unit" ]] || continue
    cp "$unit" "$SYSTEMD_DEST/$(basename "$unit")"
done

if [[ "$NO_ENABLE" -eq 0 ]] && command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
    systemctl --user daemon-reload
    CORE_UNITS=(
        pactl-relay.service
        vibe-media.service
        vibe-window-layout.service
        systemd-error-notify.service
    )
    for u in "${CORE_UNITS[@]}"; do
        systemctl --user enable --now "$u" 2>/dev/null || true
    done
fi

# 7. Create empty wallpaper category folders so users know where to place images.
echo "==> Ensuring wallpaper category folders exist under $WALLPAPER_ROOT"
for cat in clear cloudy overcast rain fog snow storm morning day dusk evening night; do
    mkdir -p "$WALLPAPER_ROOT/$cat"
done

cat <<'EOF'

Done! Next steps:
  1. Inside Hyprland, generate your monitor & workspace configs:
       ~/.config/hypr/scripts/setup-display-config.sh && hyprctl reload
  2. Add your wallpapers into ~/Pictures/Wallpapers/<weather|time>/
     (and optionally pick your profile avatar in Control Panel -> Profile
     or drop an image at ~/.config/quickshell/avatar.png).
  3. Open Control Panel (SUPER + Y) -> Time & Location to search/set your city
     (auto-location runs automatically on first launch if unconfigured).
  4. Install the PAM service for the standalone Quickshell lockscreen:
       sudo install -m 644 pam/quickshell-lockscreen /etc/pam.d/quickshell-lockscreen
  5. Optional: install the SDDM login theme:
       sudo ./sddm-theme-vibe/install.sh
  6. Optional systemd user units installed (enable if you use that hardware/tool):
       vibe-rgb.service, preset-watcher-relay.service,
       audio-routing-watchdog.service, steam-link-audio-switch.service,
       workspace-wheel-gamepad.service
EOF

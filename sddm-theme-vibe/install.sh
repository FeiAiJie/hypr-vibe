#!/usr/bin/env bash
# Installs the hypr-vibe SDDM theme into /usr/share/sddm/themes/hypr-vibe.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_DIR="/usr/share/sddm/themes/hypr-vibe"

# Re-exec as root if needed.
if [[ $EUID -ne 0 ]]; then
    exec sudo bash "$SCRIPT_DIR/$(basename "$0")" "$@"
fi

mkdir -p "$THEME_DIR"

# Copy core QML, shaders, and metadata into the theme directory.
for item in Main.qml components shaders metadata.desktop; do
    rm -rf "$THEME_DIR/$item"
    cp -r "$SCRIPT_DIR/$item" "$THEME_DIR/$item"
done

# Copy optional user-supplied static theme assets into assets/.
mkdir -p "$THEME_DIR/assets"
for item in avatar.jpg background.jpg; do
    src="$SCRIPT_DIR/assets/$item"
    if [[ -e "$src" ]]; then
        rm -rf "$THEME_DIR/assets/$item"
        cp -r "$src" "$THEME_DIR/assets/$item"
    fi
done

# Seed theme.conf from template if absent; reject symlinked targets.
if [[ -L "$THEME_DIR/theme.conf" ]]; then
    rm -f "$THEME_DIR/theme.conf"
fi
if [[ ! -f "$THEME_DIR/theme.conf" ]]; then
    cp "$SCRIPT_DIR/theme.conf.template" "$THEME_DIR/theme.conf"
fi

# Remove any symlinked vibe-bg.jpg and seed from background.jpg if absent.
if [[ -L "$THEME_DIR/assets/vibe-bg.jpg" ]]; then
    rm -f "$THEME_DIR/assets/vibe-bg.jpg"
fi
if [[ ! -f "$THEME_DIR/assets/vibe-bg.jpg" && -f "$SCRIPT_DIR/assets/background.jpg" ]]; then
    cp "$SCRIPT_DIR/assets/background.jpg" "$THEME_DIR/assets/vibe-bg.jpg"
fi

# Set root ownership and world-read permissions without following symlinks.
chown -hR root:root "$THEME_DIR"
chmod -R go+rX "$THEME_DIR"

# Grant installing user ownership of runtime-synced theme.conf and vibe-bg.jpg.
INSTALL_USER="${SUDO_USER:-$(logname 2>/dev/null || true)}"
INSTALL_GROUP=""
if [[ -n "$INSTALL_USER" && "$INSTALL_USER" != "root" ]] && id -u "$INSTALL_USER" >/dev/null 2>&1; then
    INSTALL_GROUP="$(id -gn "$INSTALL_USER" 2>/dev/null || true)"
fi
if [[ -n "$INSTALL_GROUP" ]]; then
    chgrp -h "$INSTALL_GROUP" "$THEME_DIR" "$THEME_DIR/assets"
    chmod g+ws "$THEME_DIR" "$THEME_DIR/assets"
    if [[ -f "$THEME_DIR/assets/vibe-bg.jpg" && ! -L "$THEME_DIR/assets/vibe-bg.jpg" ]]; then
        chown -h "$INSTALL_USER:$INSTALL_GROUP" "$THEME_DIR/assets/vibe-bg.jpg"
    fi
    if [[ -f "$THEME_DIR/theme.conf" && ! -L "$THEME_DIR/theme.conf" ]]; then
        chown -h "$INSTALL_USER:$INSTALL_GROUP" "$THEME_DIR/theme.conf"
    fi
else
    echo "Warning: could not determine installing user's group — sync-sddm-theme.py will need manual permission fixup on $THEME_DIR/assets and $THEME_DIR/theme.conf" >&2
fi

echo "Installed hypr-vibe theme to $THEME_DIR"
echo "Set it in /etc/sddm.conf.d/*.conf: [Theme] Current=hypr-vibe"

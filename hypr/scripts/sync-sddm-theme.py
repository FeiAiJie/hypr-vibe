#!/usr/bin/env python3
"""Syncs hypr-vibe SDDM wallpaper and colors from vibe_state.json."""
import json
import os
import re
import shutil
import tempfile

HOME = os.path.expanduser("~")
STATE_FILE = f"{HOME}/.cache/vibe_state.json"
THEME_DIR = "/usr/share/sddm/themes/hypr-vibe"
THEME_CONF = f"{THEME_DIR}/theme.conf"
THEME_BG = f"{THEME_DIR}/assets/vibe-bg.jpg"

DEFAULT_COLORS = {
    "background": "#0f0c1a",
    "foreground": "#ede1ff",
    "accent": "#89b4fa",
}


# Loads vibe_state.json and returns an empty dict on error.
def load_state():
    try:
        with open(STATE_FILE, encoding="utf-8") as f:
            data = json.load(f)
            return data if isinstance(data, dict) else {}
    except (FileNotFoundError, json.JSONDecodeError, OSError):
        return {}


# Atomically writes world-readable bytes to dest via a sibling temp file.
def atomic_write_bytes(dest, data):
    parent = os.path.dirname(dest)
    fd, tmp_path = tempfile.mkstemp(prefix=".sddm-sync-", dir=parent)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp_path, 0o644)
        os.replace(tmp_path, dest)
    except Exception:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)
        raise


# Copies or converts a wallpaper to a world-readable JPEG at THEME_BG.
def sync_wallpaper(src, dest):
    parent = os.path.dirname(dest)
    fd, tmp_path = tempfile.mkstemp(prefix=".vibe-bg-", dir=parent)
    os.close(fd)
    try:
        converted = False
        try:
            from PIL import Image
            with Image.open(src) as img:
                img.convert("RGB").save(tmp_path, format="JPEG", quality=92)
            converted = True
        except Exception:
            converted = False
        if not converted:
            shutil.copyfile(src, tmp_path)
        os.chmod(tmp_path, 0o644)
        os.replace(tmp_path, dest)
    except Exception:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)
        raise


# Updates SDDM wallpaper and color keys atomically from vibe state.
def main():
    state = load_state()
    raw_colors = state.get("colors") or {}
    colors = {**DEFAULT_COLORS, **{k: v for k, v in raw_colors.items() if v}}
    wallpapers = state.get("wallpapers") or {}
    wallpaper = wallpapers.get("1", "")

    if wallpaper and os.path.isfile(wallpaper):
        try:
            sync_wallpaper(wallpaper, THEME_BG)
        except OSError:
            pass

    if not os.path.isfile(THEME_CONF):
        return

    try:
        with open(THEME_CONF, encoding="utf-8") as f:
            conf = f.read()
    except OSError:
        return

    replacements = {
        "backgroundColor": colors["background"],
        "textColor": colors["foreground"],
        "accentColor": colors["accent"],
    }
    for key, value in replacements.items():
        conf, count = re.subn(
            rf"^{re.escape(key)}=.*$",
            lambda _, k=key, v=value: f"{k}={v}",
            conf,
            flags=re.MULTILINE,
        )
        if count == 0:
            if not conf.endswith("\n"):
                conf += "\n"
            conf += f"{key}={value}\n"

    try:
        atomic_write_bytes(THEME_CONF, conf.encode("utf-8"))
    except OSError:
        pass


if __name__ == "__main__":
    main()

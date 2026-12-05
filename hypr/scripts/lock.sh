#!/usr/bin/env bash
# Launches the isolated standalone Quickshell lockscreen process.
set -euo pipefail

LOCK_QML="$HOME/.config/quickshell/lockscreen.qml"
sig="${HYPRLAND_INSTANCE_SIGNATURE:-default}"
runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
pid_file="$runtime_dir/quickshell-lock-${sig}.pid"

if [[ ! -f "$LOCK_QML" ]]; then
    echo "lock.sh: standalone lockscreen not found at $LOCK_QML" >&2
    notify-send -u critical "Lock Screen Error" "Missing $LOCK_QML" 2>/dev/null || true
    exit 1
fi

# Exit cleanly if the standalone lockscreen is already running.
if [[ -f "$pid_file" ]]; then
    existing_pid=$(cat "$pid_file" 2>/dev/null || true)
    if [[ "$existing_pid" =~ ^[0-9]+$ ]] && kill -0 "$existing_pid" 2>/dev/null; then
        exit 0
    fi
fi

mkdir -p "$HOME/.cache"
env QT_LOGGING_RULES="qt.text.font.db=false" \
    quickshell -n -p "$LOCK_QML" </dev/null >>"$HOME/.cache/quickshell-lock.log" 2>&1 &
lock_pid=$!
printf '%s\n' "$lock_pid" > "$pid_file"

# Brief check that the lockscreen process did not crash immediately on startup.
sleep 0.25
if ! kill -0 "$lock_pid" 2>/dev/null; then
    rm -f "$pid_file"
    # Exit 0 if another instance won the -n single-instance race.
    if pgrep -u "$USER" -f "quickshell.*lockscreen\.qml" >/dev/null 2>&1; then
        exit 0
    fi
    echo "lock.sh: standalone Quickshell lockscreen exited immediately" >&2
    notify-send -u critical "Lock Screen Error" "Check ~/.cache/quickshell-lock.log" 2>/dev/null || true
    exit 1
fi

#!/usr/bin/env bash
# Recovers display power, OpenRGB, main Quickshell shell, and standalone lockscreen after wake.

# Re-enables displays after suspend.
hyprctl dispatch 'hl.dsp.dpms("on")'

sleep 1

# Restarts OpenRGB and its dependent vibe-rgb service without holding FDs.
systemctl --user restart openrgb.service </dev/null >/dev/null 2>&1 &

# Spreads concurrent Hyprland TTY wakeups before restarting main Quickshell.
sig="${HYPRLAND_INSTANCE_SIGNATURE:-default}"
jitter=$(( $(printf '%s' "$sig" | cksum | cut -d' ' -f1) % 5 ))
sleep "$jitter"

# Terminates only the main Quickshell shell belonging to this Hyprland instance
# (never touching the isolated standalone lockscreen.qml process).
pid_file="${XDG_RUNTIME_DIR:-/tmp}/quickshell-${sig}.pid"
if [[ -f "$pid_file" ]]; then
    qs_pid=$(cat "$pid_file" 2>/dev/null || true)
    if [[ "$qs_pid" =~ ^[0-9]+$ ]] && kill -0 "$qs_pid" 2>/dev/null; then
        kill "$qs_pid" 2>/dev/null || true
    fi
elif [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    for proc_dir in /proc/[0-9]*; do
        comm=$(cat "$proc_dir/comm" 2>/dev/null || true)
        if [[ "$comm" == "quickshell" ]] && \
           ! tr '\0' ' ' < "$proc_dir/cmdline" 2>/dev/null | grep -q "lockscreen\.qml" && \
           tr '\0' '\n' < "$proc_dir/environ" 2>/dev/null | grep -qx "HYPRLAND_INSTANCE_SIGNATURE=$HYPRLAND_INSTANCE_SIGNATURE"; then
            kill "${proc_dir##*/}" 2>/dev/null || true
        fi
    done
fi
sleep 1
sh ~/.config/hypr/scripts/quickshell-launch.sh </dev/null >/dev/null 2>&1 &

# Ensures the standalone lockscreen is active after wake without waiting on main shell IPC.
lock_pid_file="${XDG_RUNTIME_DIR:-/tmp}/quickshell-lock-${sig}.pid"
lock_alive=0
if [[ -f "$lock_pid_file" ]]; then
    lp=$(cat "$lock_pid_file" 2>/dev/null || true)
    if [[ "$lp" =~ ^[0-9]+$ ]] && kill -0 "$lp" 2>/dev/null; then
        lock_alive=1
    fi
fi
if [[ "$lock_alive" -eq 0 ]]; then
    hyprctl eval 'hl.clear_crashed_lockscreen()' >/dev/null 2>&1 || true
    ~/.config/hypr/scripts/lock.sh </dev/null >/dev/null 2>&1 &
fi

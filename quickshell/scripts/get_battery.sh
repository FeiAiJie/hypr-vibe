#!/usr/bin/env bash
# Prints "LEVEL,STATUS" for the first system battery, or nothing on desktops.
shopt -s nullglob

bat=""
for dev in /sys/class/power_supply/*; do
    [ -r "$dev/type" ] || continue
    read -r dev_type < "$dev/type" || continue
    [ "$dev_type" = "Battery" ] || continue
    if [ -r "$dev/scope" ]; then
        read -r dev_scope < "$dev/scope" || dev_scope=""
        [ "$dev_scope" = "Device" ] && continue
    fi
    bat="$dev"
    break
done

if [ -z "$bat" ]; then
    for dev in /sys/class/power_supply/BAT*; do
        bat="$dev"
        break
    done
fi

[ -z "$bat" ] && exit 0
read -r level < "$bat/capacity" 2>/dev/null || exit 0
read -r status < "$bat/status" 2>/dev/null || status="Unknown"
[ -n "$level" ] && printf '%s,%s\n' "$level" "$status"
exit 0

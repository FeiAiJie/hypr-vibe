#!/bin/sh
# Waits for Hyprland monitors to stabilize and supervises Quickshell startup.

sig="${HYPRLAND_INSTANCE_SIGNATURE:-default}"
runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
lock_file="$runtime_dir/quickshell-${sig}.lock"
pid_file="$runtime_dir/quickshell-${sig}.pid"

# Prevents concurrent launch loops for the same Hyprland instance.
if command -v flock >/dev/null 2>&1; then
    exec 9>"$lock_file"
    flock -n 9 || exit 0
fi

cleanup() {
    rm -f "$pid_file"
}
trap cleanup EXIT INT TERM

mkdir -p "$HOME/.cache"
log="$HOME/.cache/quickshell-boot.log"
[ -f "$log" ] && mv "$log" "$log.prev"
: > "$log"

# Polls until a non-zero monitor count remains unchanged for 3 checks.
deadline=$(($(date +%s) + 15))
stable_count=0
last_count=-1
while [ "$(date +%s)" -lt "$deadline" ]; do
    count=$(hyprctl monitors -j 2>/dev/null | jq 'length' 2>/dev/null)
    if [ -n "$count" ] && [ "$count" -gt 0 ] && [ "$count" = "$last_count" ]; then
        stable_count=$((stable_count + 1))
        if [ "$stable_count" -ge 3 ]; then
            echo "$(date -Is) monitor count stable at $count" >> "$log"
            break
        fi
    elif [ -n "$count" ] && [ "$count" -gt 0 ]; then
        stable_count=1
    else
        stable_count=0
    fi
    last_count=$count
    sleep 0.3
done

# Retries early boot crashes without respawning clean or signaled exits.
attempt=0
max_attempts=5
while [ "$attempt" -lt "$max_attempts" ]; do
    attempt=$((attempt + 1))
    start_ts=$(date +%s)
    echo "$(date -Is) launching quickshell (attempt $attempt)" >> "$log"
    # 9>&- closes the lock fd for quickshell (and anything it spawns) so an
    # app it launches can't keep holding the lock after quickshell itself dies.
    env QT_LOGGING_RULES="qt.text.font.db=false" quickshell 9>&- >> "$log" 2>&1 &
    qs_pid=$!
    printf '%s\n' "$qs_pid" > "$pid_file"
    wait "$qs_pid"
    exit_code=$?
    rm -f "$pid_file"
    end_ts=$(date +%s)
    echo "$(date -Is) quickshell exited (code $exit_code, ran $((end_ts - start_ts))s)" >> "$log"

    if [ "$exit_code" -eq 0 ] || [ "$exit_code" -eq 130 ] || [ "$exit_code" -eq 143 ]; then
        exit "$exit_code"
    fi
    if [ $((end_ts - start_ts)) -ge 10 ]; then
        exit "$exit_code"
    fi
    sleep 1
done

echo "$(date -Is) giving up after $max_attempts failed attempts" >> "$log"

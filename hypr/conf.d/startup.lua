-- Autostarts Quickshell, session daemons, and initial vibe state on login.
hl.on("hyprland.start", function()
    -- Exports Wayland and Hyprland session variables to D-Bus and systemd.
    hl.dispatch(hl.dsp.exec_cmd(
        "dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE"
    ))

    -- Starts Quickshell desktop shell and wallpaper renderer.
    hl.dispatch(hl.dsp.exec_cmd("sh ~/.config/hypr/scripts/quickshell-launch.sh"))

    -- Starts singleton MPRIS aggregator and idle lock daemon.
    hl.dispatch(hl.dsp.exec_cmd("sh -c 'pgrep -xu \"$USER\" playerctld >/dev/null || exec playerctld'"))
    hl.dispatch(hl.dsp.exec_cmd("sh -c 'pgrep -xu \"$USER\" hypridle >/dev/null || exec hypridle'"))

    -- Starts clipboard history watchers for text and image selections.
    hl.dispatch(hl.dsp.exec_cmd("wl-paste --type text --watch cliphist store"))
    hl.dispatch(hl.dsp.exec_cmd("wl-paste --type image --watch cliphist store"))

    -- Starts singleton dual-monitor dead-zone cursor warper.
    hl.dispatch(hl.dsp.exec_cmd("sh -c 'pgrep -fu \"$USER\" \"^[^ ]*/cursor-edge-warp$\" >/dev/null || exec \"$HOME/.config/hypr/scripts/cursor-edge-warp\"'"))

    -- Applies initial vibe before launching singleton vibe daemons.
    hl.dispatch(hl.dsp.exec_cmd(
        "sh -c 'v=$(tr -d \"\\r\\n\" < \"$HOME/.cache/current_vibe\" 2>/dev/null); " ..
        "\"$HOME/.config/hypr/scripts/vibe-manager\" \"${v:-clear-morning}\"; " ..
        "(pgrep -xu \"$USER\" vibe-engine >/dev/null || \"$HOME/.config/hypr/scripts/vibe-engine\" &); " ..
        "(pgrep -xu \"$USER\" vibe-kde-sync >/dev/null || \"$HOME/.config/hypr/scripts/vibe-kde-sync\" --daemon &)'"
    ))
end)

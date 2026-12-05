hl.config({
    misc = {
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        vrr                      = 2,
        focus_on_activate        = false,
        mouse_move_focuses_monitor = true,
        animate_manual_resizes   = true,
        animate_mouse_windowdragging = true,
        -- Prevents closing a fullscreen window from leaving the workspace stuck fullscreen.
        exit_window_retains_fullscreen = false,
    },
    cursor = {
        -- Enable if a hybrid/multi-GPU secondary display hits hardware cursor plane issues.
        no_hardware_cursors = false,
    }
})

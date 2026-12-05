-- Generic window and layer rules for browsers, media, terminals, and Quickshell.

hl.window_rule({
    match = { class = "org.qutebrowser.qutebrowser" },
    opacity = "1.0 override 1.0 override",
})

hl.window_rule({
    match = { class = "vlc" },
    opacity = "1.0 override 1.0 override",
})

hl.window_rule({
    match = { class = "mpv" },
    opacity = "1.0 override 1.0 override",
})

hl.window_rule({
    match = { class = "discord" },
    opacity = "1.0 override 1.0 override",
    float = true,
    size = { 1280, 920 },
    center = true,
})

hl.window_rule({
    match = { class = "[Ss]team.*" },
    opacity = "1.0 override 1.0 override",
})

hl.window_rule({
    match = { class = "heroic" },
    opacity = "1.0 override 1.0 override",
})

hl.window_rule({
    match = { class = "[Zz]oom.*" },
    opacity = "1.0 override 1.0 override",
})

hl.window_rule({
    match = { class = "pavucontrol-qt" },
    float = true,
    size = { 800, 500 },
    center = true,
})

hl.window_rule({
    match = { class = "quickshell" },
    no_focus = true,
    float = true,
})

-- Enables glassmorphism blur on Quickshell panels and overlays.
hl.layer_rule({ match = { namespace = "quickshell-.*" }, no_anim = true, blur = true, ignore_alpha = 0.05 })

-- Disables compositor blur on full-screen wallpaper and effect layers.
hl.layer_rule({ match = { namespace = "quickshell-wallpaper" }, no_anim = true, blur = false })
hl.layer_rule({ match = { namespace = "quickshell-precipitation" }, no_anim = true, blur = false })
hl.layer_rule({ match = { namespace = "quickshell-controlpanel" }, no_anim = true, blur = false })
hl.layer_rule({ match = { namespace = "quickshell-workspacewheel" }, no_anim = true, blur = false })

-- Keeps Kitty readable unfocused and prevents stale fullscreen state.
hl.window_rule({
    match = { class = "kitty" },
    opacity = "1.0 override 0.9 override",
    fullscreen_state = "0 0",
})

hl.window_rule({
    match = { class = "jetbrains-.*" },
    opacity = "1.0 override 1.0 override",
})

-- Example per-game fullscreen rule (uncomment and customize Steam App IDs):
-- hl.window_rule({
--     match = { class = "steam_app_123456" },
--     opacity = "1.0 override 1.0 override",
--     idle_inhibit = "always",
--     workspace = "1",
--     fullscreen = true,
--     rounding = 0,
--     border_size = 0,
-- })

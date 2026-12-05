hl.config({ animations = { enabled = true } })

-- Animation timing curves for workspaces, windows, and layer transitions.
hl.curve("rain",   { type = "bezier", points = { {0.2, 0.0}, {0.0, 1.0} } })
hl.curve("flow",   { type = "bezier", points = { {0.4, 0.0}, {0.2, 1.0} } })
hl.curve("swift",  { type = "bezier", points = { {0.0, 0.0}, {0.2, 1.0} } })
hl.curve("settle", { type = "spring", mass = 1, stiffness = 80, dampening = 16 })

-- Global parent animation defaults.
hl.animation({ leaf = "global",        enabled = true, speed = 10,  bezier = "default" })

-- Window enter, move, and exit animations.
hl.animation({ leaf = "windowsIn",     enabled = true, speed = 3,   spring = "settle", style = "popin 88%" })
hl.animation({ leaf = "windowsMove",   enabled = true, speed = 3,   bezier = "flow" })
hl.animation({ leaf = "windowsOut",    enabled = true, speed = 2,   bezier = "swift",  style = "popin 88%" })

-- Opacity fade animations.
hl.animation({ leaf = "fadeIn",        enabled = true, speed = 3,   bezier = "flow" })
hl.animation({ leaf = "fadeOut",       enabled = true, speed = 2,   bezier = "swift" })
hl.animation({ leaf = "fade",          enabled = true, speed = 3,   bezier = "flow" })

-- Workspace slide animations.
hl.animation({ leaf = "workspaces",    enabled = true, speed = 5,   bezier = "rain",  style = "slide" })
hl.animation({ leaf = "workspacesIn",  enabled = true, speed = 5,   bezier = "rain",  style = "slide" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 5,   bezier = "rain",  style = "slide" })

-- Special scratchpad vertical slide-fade animations.
hl.animation({ leaf = "specialWorkspace",    enabled = true, speed = 4, bezier = "rain",  style = "slidefadevert" })
hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 4, bezier = "rain",  style = "slidefadevert" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 3, bezier = "swift", style = "slidefadevert" })

-- Layer-shell bar and overlay animations.
hl.animation({ leaf = "layersIn",      enabled = true, speed = 2.5, bezier = "flow",  style = "slide" })
hl.animation({ leaf = "layersOut",     enabled = true, speed = 2,   bezier = "swift", style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 2.5, bezier = "flow" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 2,   bezier = "swift" })

-- Border color transition animation.
hl.animation({ leaf = "border",        enabled = true, speed = 6,   bezier = "flow" })

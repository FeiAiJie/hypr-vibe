local vibe = require("colors")

-- Replaces the trailing opaque alpha byte in an rgba() color string.
local function with_alpha(color_str, alpha_hex)
    return (color_str:gsub("ff%)$", alpha_hex .. ")"))
end

-- Reads ~/.cache/sharp_corners to toggle rounded vs square window corners.
local function sharp_corners()
    local home = os.getenv("HOME")
    if not home then return false end
    local f = io.open(home .. "/.cache/sharp_corners", "r")
    if not f then return false end
    local content = f:read("*a") or ""
    f:close()
    return content:match("^%s*1%s*$") ~= nil
end
local rounded = not sharp_corners()

hl.config({
    general = {
        gaps_in  = 4,
        gaps_out = 8,
        border_size = 2,
        ["col.active_border"] = {
            colors = { vibe.accent1, vibe.accent2 },
            angle  = 45
        },
        ["col.inactive_border"] = with_alpha(vibe.background, "aa"),
        layout = "dwindle",
        resize_on_border = true,
    },
    dwindle = {
        preserve_split = true,
        smart_split    = true,
    },
    decoration = {
        rounding       = rounded and 12 or 0,
        rounding_power = 2.0,
        active_opacity   = 1.0,
        inactive_opacity = 0.65,

        blur = {
            enabled           = true,
            size              = 6,
            passes            = 3,
            noise             = 0.02,
            vibrancy          = 0.2,
            new_optimizations = true,
        },
        shadow = {
            enabled        = true,
            range          = 16,
            render_power   = 2,
            color          = "rgba(00000077)",
            color_inactive = "rgba(00000033)",
        },
        glow = {
            enabled        = true,
            range          = 10,
            render_power   = 2,
            color          = with_alpha(vibe.accent1, "bb"),
            color_inactive = with_alpha(vibe.background, "00"),
        },
    }
})

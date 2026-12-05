-- Loads live Matugen or Vibe palette colors as Hyprland rgba() strings.
local home = os.getenv("HOME") or ""

local function read_file(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

local function extract_json_colors(raw)
    if not raw then return nil end
    local block = raw:match('"colors"%s*:%s*(%b{})')
    if not block then return nil end
    local function hex_for(key)
        local h = block:match('"' .. key .. '"%s*:%s*"#(%x%x%x%x%x%x)"')
        return h and ("rgba(" .. h:lower() .. "ff)") or nil
    end
    local accent = hex_for("accent")
    if not accent then return nil end
    return {
        background = hex_for("background"),
        foreground = hex_for("foreground"),
        accent1    = accent,
        accent2    = hex_for("time_accent") or accent,
        accent3    = hex_for("error") or hex_for("secondary"),
    }
end

local function load_wal_fallback()
    local f = io.open(home .. "/.cache/wal/colors", "r")
    local lines = {}
    local idx = 0
    if f then
        for line in f:lines() do
            idx = idx + 1
            local hex = line:match("^%s*#(%x%x%x%x%x%x)%s*$")
            if hex then lines[idx] = "rgba(" .. hex:lower() .. "ff)" end
        end
        f:close()
    end
    return {
        background = lines[1],
        foreground = lines[8],
        accent1    = lines[2],
        accent2    = lines[3],
        accent3    = lines[4],
    }
end

local function get_colors()
    local chosen = nil
    local mat_raw = read_file(home .. "/.cache/matugen_theme.json")
    if mat_raw and mat_raw:match('"enabled"%s*:%s*true') then
        chosen = extract_json_colors(mat_raw)
    end
    if not chosen then
        chosen = extract_json_colors(read_file(home .. "/.cache/vibe_state.json"))
    end
    if not chosen then
        chosen = load_wal_fallback()
    end
    return {
        background = chosen.background or "rgba(1e1e2eff)",
        foreground = chosen.foreground or "rgba(cdd6f4ff)",
        accent1    = chosen.accent1    or "rgba(89b4faff)",
        accent2    = chosen.accent2    or "rgba(cba6f7ff)",
        accent3    = chosen.accent3    or "rgba(f38ba8ff)",
    }
end

return get_colors()

local mainMod = "SUPER"

hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + h", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + l", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + k", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + j", hl.dsp.focus({ direction = "down" }))
hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd("kitty"))
hl.bind(mainMod .. " + b",      hl.dsp.exec_cmd("qutebrowser"))
hl.bind(mainMod .. " + space", hl.dsp.exec_cmd("sh -c 'hyprctl cursorpos >> \"$HOME/.cache/launcher_toggle\"'"))
hl.bind(mainMod .. " + grave", function()
  hl.exec_cmd("kitty --title='Floating Terminal'", { float = true, center = true })
end)

-- Locks the session via the isolated standalone Quickshell lockscreen.
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.exec_cmd("bash \"$HOME/.config/hypr/scripts/lock.sh\""))

-- Toggles desktop widget drag mode on the monitor under the cursor.
hl.bind(mainMod .. " + SHIFT + A", function()
  local mon = hl.get_monitor_at_cursor()
  local name = (mon and mon.name and mon.name ~= "") and mon.name or "''"
  hl.exec_cmd("qs ipc call widget toggleDragOn " .. name)
end)

-- Toggles the Quickshell Control Panel overlay.
hl.bind(mainMod .. " + Y", hl.dsp.exec_cmd("qs ipc call controlpanel toggle"))

-- Toggles the fuzzy-search Command Palette on the focused monitor.
hl.bind(mainMod .. " + P", hl.dsp.exec_cmd("qs ipc call commandpalette toggle"))

-- Opens the live Hyprland Keybinds Cheatsheet in the Control Panel.
hl.bind(mainMod .. " + slash", hl.dsp.exec_cmd("qs ipc call controlpanel openSection keybinds"))

-- Toggles the power menu tray popup centered on the main monitor.
hl.bind(mainMod .. " + ESCAPE", hl.dsp.exec_cmd("qs ipc call traypopup toggle omarchy.power ''"))

-- Steps the Quickshell Workspace Selector Wheel on the focused monitor.
hl.bind(mainMod .. " + mouse_down", hl.dsp.exec_cmd("qs ipc call workspacewheel step 1"))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.exec_cmd("qs ipc call workspacewheel step -1"))

-- Converts horizontal splits to vertical or swaps stacked neighbors.
local function vertMove(dir)
  local a = hl.get_active_window()
  if not a or a.floating or not a.at or not a.workspace then return end

  local wins = hl.get_windows({ workspace = a.workspace, mapped = true })
  local siblings = {}
  for _, w in ipairs(wins) do
    if w.address ~= a.address and not w.floating and not w.hidden and w.at then
      table.insert(siblings, w)
    end
  end
  if #siblings == 0 then return end

  local ay = a.at.y
  for _, w in ipairs(siblings) do
    if math.abs(w.at.y - ay) > 20 then
      hl.dispatch(hl.dsp.window.swap({ direction = dir }))
      return
    end
  end

  local aRight = a.at.x + (a.size and a.size.x or 0)
  local willBeTop = false
  for _, w in ipairs(siblings) do
    if math.abs(w.at.y - ay) < 20 and w.at.x >= aRight - 8 then
      willBeTop = true
      break
    end
  end

  hl.dispatch(hl.dsp.layout("togglesplit"))

  if dir == "d" and willBeTop then
    hl.dispatch(hl.dsp.window.swap({ direction = "d" }))
  elseif dir == "u" and not willBeTop then
    hl.dispatch(hl.dsp.window.swap({ direction = "u" }))
  end
end

hl.bind(mainMod .. " + Up",   function() vertMove("u") end)
hl.bind(mainMod .. " + Down", function() vertMove("d") end)
hl.bind(mainMod .. " + Left",  hl.dsp.window.swap({ direction = "l" }))
hl.bind(mainMod .. " + Right", hl.dsp.window.swap({ direction = "r" }))

-- Opens the Quickshell screenshot dialog on the monitor under the cursor.
hl.bind("Print", hl.dsp.exec_cmd("sh -c 'hyprctl cursorpos >> \"$HOME/.cache/screenshot_toggle\"'"))

-- Hardware audio volume (capped at 150%) and mute controls for active sink.
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(
    "sh -c 's=$(\"$HOME/.config/hypr/scripts/ricectl\" audio resolve-endpoint sink); t=\"${s:-@DEFAULT_SINK@}\"; cur=$(pactl get-sink-volume \"$t\" | grep -oE \"[0-9]+%\" | head -n1 | tr -d %); [ \"${cur:-0}\" -lt 150 ] && pactl set-sink-volume \"$t\" +2%'"),
    { repeating = true, locked = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(
    "sh -c 's=$(\"$HOME/.config/hypr/scripts/ricectl\" audio resolve-endpoint sink); pactl set-sink-volume \"${s:-@DEFAULT_SINK@}\" -2%'"),
    { repeating = true, locked = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd(
    "sh -c 's=$(\"$HOME/.config/hypr/scripts/ricectl\" audio resolve-endpoint sink); pactl set-sink-mute \"${s:-@DEFAULT_SINK@}\" toggle'"),
    { locked = true })

-- Hardware media playback controls forwarded to playerctl.
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"),   { locked = true })

-- Mouse drag bindings to move and resize windows.
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Focuses and moves windows across workspaces 1 through 10.
for i = 1, 9 do
  local key = tostring(i)
  hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = key }))
  hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = key }))
end
hl.bind(mainMod .. " + 0", hl.dsp.focus({ workspace = "10" }))
hl.bind(mainMod .. " + SHIFT + 0", hl.dsp.window.move({ workspace = "10" }))

-- Moves the active window silently without switching workspaces.
for i = 1, 9 do
  local key = tostring(i)
  hl.bind(mainMod .. " + CTRL + " .. key, hl.dsp.exec_cmd("~/.config/hypr/scripts/ricectl window smart-move-silent " .. key))
end
hl.bind(mainMod .. " + CTRL + 0", hl.dsp.exec_cmd("~/.config/hypr/scripts/ricectl window smart-move-silent 10"))

-- Entry point loading all modular Hyprland Lua configuration files.
local home = assert(os.getenv("HOME"), "HOME environment variable not set")
package.path = package.path .. ";" .. home .. "/.config/hypr/conf.d/?.lua"

require("monitors")
require("env")
require("input")
require("design")
require("animations")
require("rules")
require("binds")
require("workspaces")
require("startup")
require("xwayland")
require("render")
require("misc")

-- WezTerm on the Windows side of the WSL machine. bootstrap.sh copies this file
-- to %USERPROFILE%\.wezterm.lua (edit it here, not there).
local wezterm = require 'wezterm'
local config = wezterm.config_builder()
config.default_domain = 'WSL:Ubuntu-24.04'
config.font_size = 12
config.keys = {
  -- Shift+Enter sends ESC+CR: a newline without submitting in Claude Code
  { key = 'Enter', mods = 'SHIFT', action = wezterm.action.SendString '\x1b\r' },
}
return config

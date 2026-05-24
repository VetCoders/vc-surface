local wezterm = require 'wezterm'

package.path = (
  debug.getinfo(1, 'S').source:gsub('^@', ''):gsub('/[^/]+$', '')
)
  .. '/?.lua;'
  .. package.path

local config = wezterm.config_builder and wezterm.config_builder() or {}

config.status_update_interval = 1000
config.color_scheme = 'Builtin Dark'
config.enable_tab_bar = true
config.use_fancy_tab_bar = true
config.tab_bar_at_bottom = false

local vibecrafted = require 'vibecrafted'
vibecrafted.apply(config)

return config

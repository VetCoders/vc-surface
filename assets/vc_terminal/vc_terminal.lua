local wezterm = require 'wezterm'
local script_dir = (
  debug.getinfo(1, 'S').source:gsub('^@', ''):gsub('/[^/]+$', '')
) .. '/'
package.path = script_dir
  .. '?.lua;'
  .. script_dir
  .. '../../config/wezterm/?.lua;'
  .. package.path

local bridge = require 'runtime_bridge'
local commands = require 'command_surface'

local M = {}

M.palette = {
  deep = '#0e0e0e',
  panel = '#171717',
  paper = '#f5f1e7',
  gold = '#c99a3b',
  silver = '#a8aba7',
  red = '#c44747',
  green = '#7aa06a',
  blue = '#6f8faf',
  violet = '#9a7aa0',
  cyan = '#70a6a0',
}

function M.apply(config)
  config.color_schemes = config.color_schemes or {}
  config.color_schemes['Vibecrafted Strict'] = {
    foreground = M.palette.paper,
    background = M.palette.deep,
    cursor_bg = M.palette.gold,
    cursor_border = M.palette.gold,
    cursor_fg = M.palette.deep,
    selection_bg = '#3a3122',
    selection_fg = M.palette.paper,
    ansi = {
      M.palette.deep,
      M.palette.red,
      M.palette.green,
      M.palette.gold,
      M.palette.blue,
      M.palette.violet,
      M.palette.cyan,
      M.palette.paper,
    },
    brights = {
      '#45413b',
      '#e46b61',
      '#9bbc7a',
      '#e2b75c',
      '#8cafcf',
      '#b695bd',
      '#92c7c0',
      '#ffffff',
    },
    tab_bar = {
      background = M.palette.deep,
      active_tab = {
        bg_color = M.palette.gold,
        fg_color = M.palette.deep,
        intensity = 'Bold',
      },
      inactive_tab = {
        bg_color = M.palette.panel,
        fg_color = M.palette.silver,
      },
      inactive_tab_hover = {
        bg_color = '#27231c',
        fg_color = M.palette.paper,
      },
      new_tab = {
        bg_color = M.palette.deep,
        fg_color = M.palette.gold,
      },
      new_tab_hover = {
        bg_color = M.palette.gold,
        fg_color = M.palette.deep,
      },
    },
  }

  config.color_scheme = 'Vibecrafted Strict'
  config.window_decorations = 'RESIZE'
  config.window_background_opacity = 0.98
  config.use_fancy_tab_bar = false
  config.hide_tab_bar_if_only_one_tab = false
  config.tab_bar_at_bottom = false
  config.status_update_interval = 1000
  config.window_frame = {
    active_titlebar_bg = M.palette.deep,
    inactive_titlebar_bg = M.palette.panel,
    active_titlebar_fg = M.palette.paper,
    inactive_titlebar_fg = M.palette.silver,
    button_fg = M.palette.gold,
    button_bg = M.palette.deep,
  }

  wezterm.on('format-window-title', function()
    return 'vc_terminal'
  end)

  wezterm.on('format-tab-title', function(tab)
    local title = tab.active_pane.title
    local vars = tab.active_pane:get_user_vars()
    local run_id = vars.VC_RUN_ID
    if run_id and run_id ~= '' then
      local run = bridge.read_run(run_id)
      local state = (run and run.state) or vars.VC_RUN_STATE or 'unknown'
      local agent = (run and run.agent) or vars.VC_AGENT or 'agent'
      local skill = (run and run.skill) or vars.VC_SKILL or 'task'
      title = agent .. '/' .. skill .. ' #' .. run_id .. ' [' .. state .. ']'
    end
    return ' ' .. title .. ' '
  end)

  wezterm.on('update-right-status', function(window, pane)
    local vars = pane:get_user_vars()
    local snapshot = bridge.read_snapshot()
    local parts = { 'vc_terminal', tostring(#(snapshot.active_runs or {})) .. ' active' }
    if vars.VC_AGENT and vars.VC_AGENT ~= '' then
      table.insert(parts, vars.VC_AGENT)
    end
    if vars.VC_RUN_STATE and vars.VC_RUN_STATE ~= '' then
      table.insert(parts, vars.VC_RUN_STATE)
    end
    window:set_right_status(' ' .. table.concat(parts, ' | ') .. ' ')
  end)

  commands.apply()

  return config
end

return M

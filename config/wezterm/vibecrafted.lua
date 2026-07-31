local wezterm = require 'wezterm'

-- WezTerm's Lua sandbox has no `debug` library; prefer config_dir.
local function module_dir()
  if wezterm.config_dir and wezterm.config_dir ~= '' then
    return wezterm.config_dir
  end
  local ok, src = pcall(function()
    return debug.getinfo(1, 'S').source
  end)
  if ok and type(src) == 'string' and src:sub(1, 1) == '@' then
    return src:sub(2):gsub('/[^/]+$', '')
  end
  return '.'
end

local script_dir = module_dir() .. '/'
package.path = script_dir .. '?.lua;' .. package.path

local events = require 'events_jsonl_tail'
local bridge = require 'runtime_bridge'
local commands = require 'command_surface'
local tab_title = require 'tab_title'
local status_bar = require 'status_bar'

local M = {}

local SEEN_KEY = 'vibecrafted_seen_terminal_ts'

local function ensure_global()
  if not wezterm.GLOBAL[events.GLOBAL_RUNS_KEY] then
    wezterm.GLOBAL[events.GLOBAL_RUNS_KEY] = {}
  end
  if not wezterm.GLOBAL[SEEN_KEY] then
    wezterm.GLOBAL[SEEN_KEY] = {}
  end
end

local function notify(window, transition)
  if not window or not window.toast_notification then
    return false
  end
  local agent = transition.agent or 'agent'
  local skill = transition.skill or 'task'
  local state = transition.state or '?'
  local short = (transition.run_id or ''):match '^[^-]+%-(%d+)'
    or transition.run_id
    or ''
  local title = string.format('vibecrafted: %s/%s [%s]', agent, skill, state)
  local body
  if state == 'failed' then
    local code = transition.exit_code
    body = string.format(
      'run %s failed%s',
      short,
      code ~= nil and (' (exit ' .. tostring(code) .. ')') or ''
    )
  else
    body = string.format('run %s completed', short)
  end
  local ok = pcall(function()
    window:toast_notification(title, body, nil, 6000)
  end)
  return ok
end

local function process_transitions(window)
  local pending = events.drain_transitions()
  if #pending == 0 then
    return
  end
  local seen = wezterm.GLOBAL[SEEN_KEY] or {}
  for _, t in ipairs(pending) do
    local key = (t.run_id or '?')
      .. '|'
      .. (t.state or '?')
      .. '|'
      .. (t.ts or '')
    local is_terminal = t.state == 'completed' or t.state == 'failed'
    if is_terminal and not seen[key] then
      seen[key] = true
      notify(window, t)
      wezterm.emit('vibecrafted-state-change', t)
    elseif not is_terminal then
      wezterm.emit('vibecrafted-state-change', t)
    end
  end
  local count = 0
  for _ in pairs(seen) do
    count = count + 1
  end
  if count > 512 then
    seen = {}
  end
  wezterm.GLOBAL[SEEN_KEY] = seen
end

function M.poll_now()
  ensure_global()
  local parsed, info = events.poll()
  if info and info ~= 'rotated' then
    wezterm.log_info('vibecrafted tail: ' .. tostring(info))
  end
  return parsed
end

function M.runs()
  ensure_global()
  local runs = wezterm.GLOBAL[events.GLOBAL_RUNS_KEY]
  runs = bridge.merge_snapshot_runs(runs)
  wezterm.GLOBAL[events.GLOBAL_RUNS_KEY] = runs
  return runs
end

function M.set_events_path(p)
  events.set_path(p)
end

function M.set_control_home(p)
  bridge.set_control_home(p)
end

function M.set_runtime_cli(p)
  bridge.set_runtime_cli(p)
end

function M.apply(config)
  ensure_global()

  if config and not config.status_update_interval then
    config.status_update_interval = 1000
  end

  commands.apply()

  wezterm.on('update-right-status', function(window, _pane)
    M.poll_now()
    process_transitions(window)
    local runs = M.runs()
    local ok, rendered = pcall(status_bar.render, runs)
    if ok and window and window.set_right_status then
      window:set_right_status(wezterm.format(rendered))
    end
  end)

  wezterm.on('update-status', function(window, _pane)
    M.poll_now()
    process_transitions(window)
  end)

  wezterm.on(
    'format-tab-title',
    function(tab, _tabs, _panes, _cfg, _hover, max_width)
      local runs = wezterm.GLOBAL[events.GLOBAL_RUNS_KEY] or {}
      runs = bridge.merge_snapshot_runs(runs)
      wezterm.GLOBAL[events.GLOBAL_RUNS_KEY] = runs
      local ok, rendered = pcall(tab_title.render, tab, max_width, runs)
      if ok and rendered then
        return rendered
      end
      return tab.active_pane and tab.active_pane.title
        or (tab.tab_title or '')
    end
  )

  return config
end

M._events = events
M._bridge = bridge
M._commands = commands
M._tab_title = tab_title
M._status_bar = status_bar

return M

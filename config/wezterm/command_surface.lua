local wezterm = require 'wezterm'
local bridge = require 'runtime_bridge'

local M = {}

local function short_run_id(run_id)
  return (run_id and run_id:match '^[^-]+%-(%d+)') or run_id or '?'
end

local function shell_quote(value)
  value = tostring(value or '')
  return "'" .. value:gsub("'", "'\\''") .. "'"
end

local function pane_run_id(pane)
  if not pane or not pane.get_user_vars then
    return nil
  end
  local vars = pane:get_user_vars() or {}
  return vars.VC_RUN_ID and vars.VC_RUN_ID ~= '' and vars.VC_RUN_ID or nil
end

local function run_label(run)
  return string.format(
    '%s/%s #%s [%s]',
    run.agent or '?',
    run.skill or '?',
    short_run_id(run.run_id),
    run.state or 'unknown'
  )
end

local function toast(window, title, body)
  if window and window.toast_notification then
    pcall(function()
      window:toast_notification(title, body, nil, 5000)
    end)
  end
end

local function send_runtime_command(pane, verb, run_id)
  if not run_id or run_id == '' then
    return
  end
  local line = string.format(
    '%s %s %s\n',
    shell_quote(bridge.runtime_cli()),
    shell_quote(verb),
    shell_quote(run_id)
  )
  pane:send_text(line)
end

local function prompt_for_run_id(verb)
  return wezterm.action.PromptInputLine {
    description = 'vc_terminal ' .. verb .. ' <run_id>',
    prompt = 'run_id> ',
    action = wezterm.action_callback(function(window, pane, line)
      if line and line:gsub('%s+', '') ~= '' then
        send_runtime_command(pane, verb, line:gsub('^%s+', ''):gsub('%s+$', ''))
      else
        toast(window, 'vc_terminal', verb .. ' cancelled')
      end
    end),
  }
end

local function recent_selector(verb)
  return wezterm.action_callback(function(window, pane)
    local snapshot = bridge.read_snapshot()
    local choices = {}
    for _, run in ipairs(snapshot.recent_runs or {}) do
      choices[#choices + 1] = {
        id = run.run_id,
        label = run_label(run),
      }
    end
    if #choices == 0 then
      toast(window, 'vc_terminal', 'No recent Vibecrafted runs found')
      return
    end
    window:perform_action(
      wezterm.action.InputSelector {
        title = 'vc_terminal ' .. verb,
        fuzzy = true,
        choices = choices,
        action = wezterm.action_callback(function(_, selected_pane, id)
          if id then
            send_runtime_command(selected_pane, verb, id)
          end
        end),
      },
      pane
    )
  end)
end

local function palette_entry(brief, verb, run_id, icon)
  local action
  if run_id then
    action = wezterm.action_callback(function(_, pane)
      send_runtime_command(pane, verb, run_id)
    end)
  else
    action = prompt_for_run_id(verb)
  end
  return {
    brief = brief,
    doc = 'Thin vc_terminal lifecycle command routed through the Vibecrafted runtime owner.',
    icon = icon or 'cod_terminal',
    action = action,
  }
end

function M.palette_entries(_window, pane)
  local entries = {}
  local current_run = bridge.read_run(pane_run_id(pane) or '')

  entries[#entries + 1] = {
    brief = 'vc_terminal: inspect recent run',
    doc = 'Choose a recent Vibecrafted run and print runtime-owner details in this pane.',
    icon = 'cod_inspect',
    action = recent_selector 'inspect',
  }

  for _, verb in ipairs { 'await', 'inspect', 'stop', 'resume', 'cancel' } do
    if current_run and current_run.lifecycle and current_run.lifecycle[verb] then
      entries[#entries + 1] = palette_entry(
        'vc_terminal: ' .. verb .. ' ' .. short_run_id(current_run.run_id),
        verb,
        current_run.run_id
      )
    else
      entries[#entries + 1] = palette_entry('vc_terminal: ' .. verb .. ' run...', verb)
    end
  end

  return entries
end

function M.apply()
  wezterm.on('augment-command-palette', function(window, pane)
    local ok, entries = pcall(M.palette_entries, window, pane)
    if ok then
      return entries
    end
    wezterm.log_error('vc_terminal command palette failed: ' .. tostring(entries))
    return {}
  end)
end

return M

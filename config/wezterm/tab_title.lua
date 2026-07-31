local wezterm = require 'wezterm'

local M = {}

local STATE_COLORS = {
  launching = '#888888',
  promise = '#888888',
  running = '#d4a017',
  confirmed = '#d4a017',
  refreshed = '#d4a017',
  completed = '#3fb950',
  failed = '#f85149',
  unknown = '#666666',
}

local KNOWN_AGENTS =
  { codex = true, claude = true, gemini = true, junie = true, qwen = true }

local function run_from_user_vars(pane, runs)
  local vars = pane and pane.get_user_vars and pane:get_user_vars() or {}
  local run_id = vars.VC_RUN_ID
  if run_id and run_id ~= '' and runs and runs[run_id] then
    return runs[run_id]
  end
  if not run_id or run_id == '' then
    return nil
  end
  return {
    run_id = run_id,
    agent = vars.VC_AGENT or 'agent',
    skill = vars.VC_SKILL or 'task',
    state = vars.VC_RUN_STATE or 'unknown',
  }
end

local function basename(p)
  if not p or p == '' then
    return ''
  end
  return (p:gsub('.*[/\\]', ''))
end

local function pane_agent(pane)
  local exe = basename(pane.foreground_process_name or '')
  if KNOWN_AGENTS[exe] then
    return exe
  end
  local title = (pane.title or ''):lower()
  for agent in pairs(KNOWN_AGENTS) do
    if title:find(agent, 1, true) then
      return agent
    end
  end
  return nil
end

local function most_recent_run_for_agent(runs, agent)
  local picked, picked_ts = nil, ''
  for _, run in pairs(runs) do
    if run.agent == agent and run.ts and run.ts > picked_ts then
      local active = run.state ~= 'completed' and run.state ~= 'failed'
      if active or run.ts > picked_ts then
        picked = run
        picked_ts = run.ts
      end
    end
  end
  return picked
end

function M.short_run_id(run_id)
  if not run_id then
    return '?'
  end
  return (run_id:match '^[^-]+%-(%d+)') or run_id
end

function M.render(tab, max_width, runs)
  local active = tab.active_pane
    or { title = tab.tab_title or '', foreground_process_name = '' }
  local base_title = (tab.tab_title and #tab.tab_title > 0) and tab.tab_title
    or (active.title or '')
  local explicit_run = run_from_user_vars(active, runs)
  if explicit_run then
    local state = explicit_run.state or 'unknown'
    local color = STATE_COLORS[state] or STATE_COLORS.unknown
    local label = (explicit_run.agent or 'agent')
      .. '/'
      .. (explicit_run.skill or 'task')
      .. ' #'
      .. M.short_run_id(explicit_run.run_id)
      .. ' ['
      .. state
      .. ']'
    if max_width then
      label = wezterm.truncate_right(label, math.max(max_width - 2, 8))
    end
    return {
      { Foreground = { Color = color } },
      { Text = ' ' .. label .. ' ' },
    }
  end

  local agent = pane_agent(active)
  local run = agent and most_recent_run_for_agent(runs or {}, agent) or nil

  if not run then
    local t = base_title
    if max_width and #t > max_width - 2 then
      t = wezterm.truncate_right(t, max_width - 2)
    end
    return ' ' .. t .. ' '
  end

  local state = run.state or 'unknown'
  local color = STATE_COLORS[state] or STATE_COLORS.unknown
  local label = (run.agent or 'agent')
    .. '/'
    .. (run.skill or 'task')
    .. ' #'
    .. M.short_run_id(run.run_id)
    .. ' ['
    .. state
    .. ']'

  if max_width then
    label = wezterm.truncate_right(label, math.max(max_width - 2, 8))
  end

  return {
    { Foreground = { Color = color } },
    { Text = ' ' .. label .. ' ' },
  }
end

return M

local wezterm = require 'wezterm'

local M = {}

local DEFAULT_PATH = (os.getenv 'HOME' or '~')
  .. '/.vibecrafted/control_plane/events.jsonl'

M.GLOBAL_RUNS_KEY = 'vibecrafted_runs'
M.GLOBAL_OFFSET_KEY = 'vibecrafted_tail_offset'
M.GLOBAL_PATH_KEY = 'vibecrafted_events_path'

-- Pending transitions are a numeric list; wezterm.GLOBAL proxies accept only
-- string keys, so the list lives in module state instead. Cost: transitions
-- buffered between polls are dropped on config reload — they are drained
-- every status tick, so the window is ~1s.
local pending_transitions = {}

local function read_new_bytes(path, last_offset)
  local f, err = io.open(path, 'rb')
  if not f then
    return nil, ('open failed: %s'):format(err or 'unknown')
  end
  local size = f:seek 'end' or 0
  local start = last_offset or 0
  if size < start then
    start = 0
  end
  if size == start then
    f:close()
    return '', size, start
  end
  f:seek('set', start)
  local chunk = f:read '*a' or ''
  f:close()
  return chunk, size, start
end

local STATE_KINDS = { state = true, ['spawn-update'] = true }

function M.parse_line(line)
  if not line or #line == 0 then
    return nil, 'empty'
  end
  local ok, evt = pcall(wezterm.json_parse, line)
  if not ok or type(evt) ~= 'table' then
    return nil, 'bad_json'
  end
  local kind = evt.kind
  if not kind or not STATE_KINDS[kind] then
    return nil, 'kind_filtered'
  end
  local p = evt.payload or {}
  local state = p.state
  if not state or state == '' then
    return nil, 'no_state'
  end
  return {
    run_id = evt.run_id or 'unknown',
    ts = evt.ts or '',
    kind = kind,
    state = state,
    previous_state = p.previous_state or '',
    agent = p.agent or 'unknown',
    skill = p.skill or 'unknown',
    mode = p.mode or 'unknown',
    health = p.health or '',
    session_id = p.session_id,
    exit_code = p.exit_code,
    launcher_pid = p.launcher_pid,
    transcript = p.transcript,
    report = p.report,
    updated_at = p.updated_at or evt.ts or '',
    heartbeat_at = p.heartbeat_at,
    liveness = p.liveness,
    operator_state = p.operator_state,
    artifact_gate = p.artifact_gate,
    lifecycle = p.lifecycle,
  }
end

function M.apply_update(runs, transitions, evt)
  local existing = runs[evt.run_id]
  local prev_state = existing and existing.state or evt.previous_state or ''
  runs[evt.run_id] = {
    run_id = evt.run_id,
    agent = evt.agent,
    skill = evt.skill,
    mode = evt.mode,
    state = evt.state,
    health = evt.health,
    ts = evt.ts,
    session_id = evt.session_id,
    exit_code = evt.exit_code,
    launcher_pid = evt.launcher_pid,
    transcript = evt.transcript,
    report = evt.report,
    updated_at = evt.updated_at,
    heartbeat_at = evt.heartbeat_at,
    liveness = evt.liveness,
    operator_state = evt.operator_state,
    artifact_gate = evt.artifact_gate,
    lifecycle = evt.lifecycle,
  }
  if evt.state ~= prev_state then
    transitions[#transitions + 1] = {
      run_id = evt.run_id,
      agent = evt.agent,
      skill = evt.skill,
      previous_state = prev_state,
      state = evt.state,
      ts = evt.ts,
      exit_code = evt.exit_code,
    }
  end
end

function M.feed(runs, transitions, chunk)
  local parsed = 0
  for line in chunk:gmatch '[^\n]+' do
    local evt = M.parse_line(line)
    if evt then
      M.apply_update(runs, transitions, evt)
      parsed = parsed + 1
    end
  end
  return parsed
end

function M.path()
  return wezterm.GLOBAL[M.GLOBAL_PATH_KEY] or DEFAULT_PATH
end

function M.set_path(p)
  wezterm.GLOBAL[M.GLOBAL_PATH_KEY] = p
end

function M.poll()
  local path = M.path()
  local last_offset = wezterm.GLOBAL[M.GLOBAL_OFFSET_KEY] or 0
  local chunk, size_or_err, start = read_new_bytes(path, last_offset)
  if chunk == nil then
    return 0, size_or_err
  end
  local runs = wezterm.GLOBAL[M.GLOBAL_RUNS_KEY] or {}
  local parsed = 0
  if #chunk > 0 then
    parsed = M.feed(runs, pending_transitions, chunk)
  end
  wezterm.GLOBAL[M.GLOBAL_RUNS_KEY] = runs
  wezterm.GLOBAL[M.GLOBAL_OFFSET_KEY] = size_or_err
  if start == 0 and last_offset > 0 then
    return parsed, 'rotated'
  end
  return parsed, nil
end

function M.drain_transitions()
  local pending = pending_transitions
  pending_transitions = {}
  return pending
end

return M

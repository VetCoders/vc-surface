local wezterm = require 'wezterm'

local M = {}

local HOME = os.getenv 'HOME' or ''

-- WezTerm sandbox: no `debug`. Resolve module dir without it.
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

local SCRIPT_DIR = module_dir()
local DEFAULT_CONTROL_HOME = (os.getenv 'VIBECRAFTED_HOME' or (HOME .. '/.vibecrafted'))
  .. '/control_plane'

local ACTIVE_STATES = {
  active = true,
  artifact_seen = true,
  confirmed = true,
  created = true,
  first_output_seen = true,
  initialized = true,
  launching = true,
  paused = true,
  process_spawned = true,
  promise = true,
  report_started = true,
  running = true,
  stalled = true,
}

local FINAL_STATES = {
  blocked = true,
  cancelled = true,
  closed = true,
  completed = true,
  contract_failed = true,
  converged = true,
  failed = true,
  gc = true,
  ghost = true,
  recovery_required = true,
  report_invalid = true,
  report_missing = true,
  report_validated = true,
  stopped = true,
  timed_out = true,
}

local NEGATIVE_STATES = {
  blocked = true,
  contract_failed = true,
  failed = true,
  ghost = true,
  recovery_required = true,
  report_invalid = true,
  report_missing = true,
  stalled = true,
  timed_out = true,
}

local function read_file(path)
  local f = io.open(path, 'rb')
  if not f then
    return nil
  end
  local body = f:read '*a'
  f:close()
  return body
end

local function default_runtime_cli_for_dir(script_dir)
  local candidates = {
    os.getenv 'VC_TERMINAL_RUNTIME',
    script_dir .. '/vc-terminal-runtime',
    script_dir .. '/../../assets/vc_terminal/vc-terminal-runtime',
    -- repo checkout when ~/.config/wezterm only holds symlinks
    '/Volumes/vc-workspace/vetcoders/wezterm/assets/vc_terminal/vc-terminal-runtime',
    HOME .. '/.local/bin/vc-terminal-runtime',
  }
  for _, path in ipairs(candidates) do
    if path and path ~= '' and read_file(path) then
      return path
    end
  end
  return script_dir .. '/vc-terminal-runtime'
end

local DEFAULT_RUNTIME_CLI = default_runtime_cli_for_dir(SCRIPT_DIR)

local function read_json(path)
  local body = read_file(path)
  if not body or body == '' then
    return nil
  end
  local ok, parsed = pcall(wezterm.json_parse, body)
  if ok and type(parsed) == 'table' then
    return parsed
  end
  return nil
end

local function control_home()
  return wezterm.GLOBAL.vibecrafted_control_home or DEFAULT_CONTROL_HOME
end

local function runs_dir()
  return control_home() .. '/runs'
end

local function runtime_cli()
  return wezterm.GLOBAL.vibecrafted_runtime_cli
    or os.getenv 'VC_TERMINAL_RUNTIME_BRIDGE'
    or DEFAULT_RUNTIME_CLI
end

local function normalize_state(run)
  local state = tostring((run or {}).state or 'unknown')
  local health = tostring((run or {}).health or '')
  if health == 'stalled' and ACTIVE_STATES[state] then
    return 'stale'
  end
  if state == 'closed' or state == 'report_validated' or state == 'converged' then
    return 'completed'
  end
  if state == 'stopped' then
    return 'cancelled'
  end
  if NEGATIVE_STATES[state] then
    return state == 'stalled' and 'stale' or state
  end
  if ACTIVE_STATES[state] then
    return 'running'
  end
  return state
end

local function lifecycle_actions(run)
  if type((run or {}).lifecycle) == 'table' then
    return {
      await = run.lifecycle.await == true,
      inspect = run.lifecycle.inspect ~= false,
      stop = run.lifecycle.stop == true,
      cancel = run.lifecycle.cancel == true,
      resume = run.lifecycle.resume == true,
    }
  end

  local raw_state = tostring((run or {}).state or '')
  local state = normalize_state(run)
  local terminal = FINAL_STATES[raw_state]
    or state == 'completed'
    or state == 'failed'
    or state == 'cancelled'
    or state == 'blocked'
  local active = not terminal and (ACTIVE_STATES[raw_state] or state == 'running' or state == 'stale')

  return {
    await = active,
    inspect = true,
    stop = active,
    cancel = active,
    resume = terminal,
  }
end

function M.set_control_home(path)
  wezterm.GLOBAL.vibecrafted_control_home = path
end

function M.set_runtime_cli(path)
  wezterm.GLOBAL.vibecrafted_runtime_cli = path
end

function M.control_home()
  return control_home()
end

function M.runs_dir()
  return runs_dir()
end

function M.runtime_cli()
  return runtime_cli()
end

function M.default_runtime_cli_for_dir(path)
  return default_runtime_cli_for_dir(path)
end

function M.normalize_run(run)
  if type(run) ~= 'table' then
    return nil
  end
  local run_id = tostring(run.run_id or '')
  if run_id == '' then
    return nil
  end
  local transcript = run.transcript or run.latest_transcript or ''
  local report = run.report or run.latest_report or ''
  local updated_at = run.updated_at or run.ts or ''
  local normalized = {
    run_id = run_id,
    agent = tostring(run.agent or 'unknown'),
    skill = tostring(run.skill or 'unknown'),
    mode = tostring(run.mode or 'unknown'),
    state = normalize_state(run),
    raw_state = tostring(run.state or 'unknown'),
    session_id = run.session_id or '',
    exit_code = run.exit_code,
    launcher_pid = run.launcher_pid,
    transcript = transcript,
    report = report,
    ts = updated_at,
    updated_at = updated_at,
    last_heartbeat = run.heartbeat_at or updated_at,
    stale = (run.health == 'stalled') or normalize_state(run) == 'stale',
    health = tostring(run.health or ''),
    liveness = tostring(run.liveness or ''),
    operator_state = tostring(run.operator_state or ''),
    artifact_gate = tostring(run.artifact_gate or ''),
    failure_card = run.failure_card,
  }
  normalized.lifecycle = lifecycle_actions(normalized)
  if type(run.lifecycle) == 'table' then
    normalized.lifecycle = lifecycle_actions(run)
  end
  return normalized
end

function M.read_run(run_id)
  if not run_id or run_id == '' then
    return nil
  end
  return M.normalize_run(read_json(runs_dir() .. '/' .. run_id .. '.json'))
end

function M.read_snapshot()
  local snapshot = {
    generated_at = '',
    active_runs = {},
    recent_runs = {},
    warnings = {},
  }
  local status = read_json(control_home() .. '/status.json')
  if type(status) == 'table' then
    snapshot = status
  end

  local runs = {}
  local ordered = {}
  local ok, paths = pcall(wezterm.read_dir, runs_dir())
  if ok and type(paths) == 'table' then
    for _, path in ipairs(paths) do
      if path:match '%.json$' then
        local run = M.normalize_run(read_json(path))
        if run then
          runs[run.run_id] = run
          ordered[#ordered + 1] = run
        end
      end
    end
  end

  table.sort(ordered, function(a, b)
    return tostring(a.updated_at or '') > tostring(b.updated_at or '')
  end)

  local active = {}
  local recent = {}
  for _, run in ipairs(ordered) do
    if run.lifecycle.await then
      active[#active + 1] = run
    end
    if #recent < 12 then
      recent[#recent + 1] = run
    end
  end

  snapshot.runs = runs
  snapshot.active_runs = active
  snapshot.recent_runs = recent
  return snapshot
end

function M.merge_snapshot_runs(runs)
  local snapshot = M.read_snapshot()
  local merged = runs or {}
  for run_id, run in pairs(snapshot.runs or {}) do
    merged[run_id] = run
  end
  return merged, snapshot
end

function M.run_command(args)
  local command = { runtime_cli() }
  for _, arg in ipairs(args or {}) do
    command[#command + 1] = tostring(arg)
  end
  local ok, stdout, stderr = wezterm.run_child_process(command)
  local payload = nil
  if stdout and stdout ~= '' then
    local parsed_ok, parsed = pcall(wezterm.json_parse, stdout)
    if parsed_ok and type(parsed) == 'table' then
      payload = parsed
    end
  end
  return {
    ok = ok,
    stdout = stdout or '',
    stderr = stderr or '',
    payload = payload,
    command = table.concat(command, ' '),
  }
end

return M

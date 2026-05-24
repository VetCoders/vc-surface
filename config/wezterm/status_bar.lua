local M = {}

local ACTIVE_STATES = {
  launching = true,
  running = true,
  promise = true,
  confirmed = true,
  refreshed = true,
}

local FINAL_STATES = {
  completed = true,
  failed = true,
}

local STATE_COLORS = {
  running = '#d4a017',
  completed = '#3fb950',
  failed = '#f85149',
}

local function classify(runs)
  local active, completed, failed = 0, 0, 0
  local last_final, last_final_ts = nil, ''
  for _, run in pairs(runs or {}) do
    if ACTIVE_STATES[run.state] then
      active = active + 1
    elseif run.state == 'completed' then
      completed = completed + 1
    elseif run.state == 'failed' then
      failed = failed + 1
    end
    if FINAL_STATES[run.state] and run.ts and run.ts > last_final_ts then
      last_final = run
      last_final_ts = run.ts
    end
  end
  return active, completed, failed, last_final
end

function M.summary(runs)
  local active, completed, failed, last_final = classify(runs)
  local main = string.format('vc: %d active', active)
  if last_final then
    main = main
      .. string.format(
        ' | last: %s/%s [%s]',
        last_final.agent or '?',
        last_final.skill or '?',
        last_final.state or '?'
      )
  end
  return {
    main = main,
    active = active,
    completed = completed,
    failed = failed,
    last_final = last_final,
  }
end

function M.render(runs)
  local s = M.summary(runs)
  local color = '#888888'
  if s.failed > 0 then
    color = STATE_COLORS.failed
  elseif s.active > 0 then
    color = STATE_COLORS.running
  elseif s.completed > 0 then
    color = STATE_COLORS.completed
  end
  return {
    { Foreground = { Color = color } },
    { Text = s.main .. ' ' },
  }
end

function M.render_plain(runs)
  return M.summary(runs).main
end

return M

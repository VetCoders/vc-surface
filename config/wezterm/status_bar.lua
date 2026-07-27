local M = {}

-- Runs older than this vanish from the bar entirely: the events tail replays
-- full history on cold start, and a failed run from days ago must not paint
-- the operator's bar red forever.
M.WINDOW_SECONDS = 6 * 3600

local LIVE_STATES = {
  launching = true,
  running = true,
  promise = true,
  confirmed = true,
  refreshed = true,
  active = true,
}

local ATTENTION_STATES = {
  stale = true,
  stalled = true,
  paused = true,
}

local FINAL_STATES = {
  completed = true,
  failed = true,
  blocked = true,
  cancelled = true,
}

local COLORS = {
  live = '#d4a017',
  attention = '#a98f4e',
  ok = '#3fb950',
  bad = '#f85149',
  dim = '#6e7681',
}

local function run_stamp(run)
  return run.updated_at or run.heartbeat_at or run.ts or ''
end

local function classify(runs, cutoff)
  local live, attention, failed = 0, 0, 0
  local last_final, last_final_stamp = nil, ''
  for _, run in pairs(runs or {}) do
    local stamp = run_stamp(run)
    if stamp ~= '' and stamp >= cutoff then
      if LIVE_STATES[run.state] then
        live = live + 1
      elseif ATTENTION_STATES[run.state] then
        attention = attention + 1
      elseif FINAL_STATES[run.state] then
        if run.state == 'failed' or run.state == 'blocked' then
          failed = failed + 1
        end
        if stamp > last_final_stamp then
          last_final, last_final_stamp = run, stamp
        end
      end
    end
  end
  return live, attention, failed, last_final
end

local function cutoff_stamp(now)
  return os.date('!%Y-%m-%dT%H:%M:%S', (now or os.time()) - M.WINDOW_SECONDS)
end

function M.summary(runs, now)
  local cutoff = cutoff_stamp(now)
  local live, attention, failed, last_final = classify(runs, cutoff)
  local parts = {}
  if live > 0 then
    parts[#parts + 1] = ('%d active'):format(live)
  end
  if attention > 0 then
    parts[#parts + 1] = ('%d stale'):format(attention)
  end
  if last_final then
    parts[#parts + 1] = ('last: %s/%s [%s]'):format(
      last_final.agent or '?',
      last_final.skill or '?',
      last_final.state or '?'
    )
  end
  local main
  if #parts > 0 then
    main = 'vc: ' .. table.concat(parts, ' | ')
  else
    main = 'vc: idle'
  end
  return {
    main = main,
    active = live,
    attention = attention,
    stale = attention,
    failed = failed,
    last_final = last_final,
    cutoff = cutoff,
  }
end

function M.render(runs, now)
  local cutoff = cutoff_stamp(now)
  local live, attention, _, last_final = classify(runs, cutoff)
  local out = {}
  local function seg(color, text)
    out[#out + 1] = { Foreground = { Color = color } }
    out[#out + 1] = { Text = text }
  end
  seg(COLORS.dim, 'vc ')
  if live > 0 then
    seg(COLORS.live, ('▶ %d  '):format(live))
  end
  if attention > 0 then
    seg(COLORS.attention, ('⏳ %d  '):format(attention))
  end
  if last_final then
    local ok = last_final.state == 'completed'
    seg(ok and COLORS.ok or COLORS.bad, ok and '✓ ' or '✗ ')
    seg(
      COLORS.dim,
      ('%s/%s '):format(last_final.agent or '?', last_final.skill or '?')
    )
  elseif live == 0 and attention == 0 then
    seg(COLORS.dim, '· ')
  end
  return out
end

function M.render_plain(runs, now)
  return M.summary(runs, now).main
end

return M

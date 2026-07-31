-- luacheck: max line length 250
-- Append + re-poll smoke. Reuses the stub harness from integration_smoke
-- but exercises the "new event after first poll" path explicitly.

local SCRIPT_DIR = (
  debug.getinfo(1, 'S').source:gsub('^@', ''):gsub('/[^/]+$', '')
)
package.path = SCRIPT_DIR
  .. '/../?.lua;'
  .. SCRIPT_DIR
  .. '/?.lua;'
  .. package.path

-- Share the same stub setup
dofile(SCRIPT_DIR .. '/integration_smoke.lua')

local events = require 'events_jsonl_tail'
local wezterm = require 'wezterm'
local events_path = arg[1]
  or (os.getenv 'HOME' .. '/.vibecrafted/control_plane/events.jsonl')

local synthetic_id = ('wztest-%d-%d'):format(
  os.time(),
  math.random(1000, 9999)
)
local payload = string.format(
  '{"ts":"%s","run_id":"%s","kind":"state","payload":{"agent":"codex","skill":"smoke","mode":"test","state":"completed","previous_state":"running","exit_code":0,"health":"final"}}\n',
  os.date '!%Y-%m-%dT%H:%M:%SZ',
  synthetic_id
)

local f = assert(io.open(events_path, 'ab'))
f:write(payload)
f:close()
print('Appended synthetic event: ' .. synthetic_id)

-- Drain stale transitions before second poll so we measure delta cleanly
events.drain_transitions()
local parsed = events.poll()
print(string.format('Post-append parse delta: %d', parsed))
assert(parsed >= 1, 'expected post-append poll to ingest >=1 line')

local registry = wezterm.GLOBAL[events.GLOBAL_RUNS_KEY] or {}
assert(registry[synthetic_id], 'synthetic id missing from registry')
assert(
  registry[synthetic_id].state == 'completed',
  'synthetic event must be in completed state'
)

local transitions = events.drain_transitions()
local saw_terminal = false
for _, t in ipairs(transitions) do
  if t.run_id == synthetic_id and t.state == 'completed' then
    saw_terminal = true
  end
end
assert(saw_terminal, 'expected a completed transition for synthetic event')
print 'Append smoke OK'

-- luacheck: max line length 250
-- busted spec for events_jsonl_tail.lua
-- Run with: busted config/wezterm/tests/

local _GLOBAL = {}

-- Stub wezterm namespace before requiring the module
package.loaded['wezterm'] = {
  GLOBAL = setmetatable({}, {
    __index = function(_, k)
      return _GLOBAL[k]
    end,
    __newindex = function(_, k, v)
      _GLOBAL[k] = v
    end,
  }),
  json_parse = function(s)
    -- Minimal JSON shim: only fields we actually parse.
    local lua_chunk = (
      'return '
      .. s:gsub('"([^"]-)":', '["%1"]=')
        :gsub('null', 'nil')
        :gsub('true', 'true')
        :gsub('false', 'false')
    )
    local f, err = load(lua_chunk, 'jsonshim', 't', {})
    if not f then
      error('jsonshim load: ' .. tostring(err))
    end
    return f()
  end,
  log_info = function() end,
  truncate_right = function(s, n)
    if #s <= n then
      return s
    end
    return s:sub(1, n)
  end,
}

package.path = (
  debug.getinfo(1, 'S').source:gsub('^@', ''):gsub('/[^/]+$', '')
)
  .. '/../?.lua;'
  .. package.path

local events = require 'events_jsonl_tail'

describe('events_jsonl_tail.parse_line', function()
  it('parses a real state event', function()
    local line =
      '{"ts":"2026-05-24T07:35:43Z","run_id":"just-073543-46421","kind":"state","payload":{"agent":"codex","skill":"justdo","mode":"implement","state":"launching","previous_state":"","health":"active"}}'
    local evt = events.parse_line(line)
    assert.is_not_nil(evt)
    assert.are.equal('just-073543-46421', evt.run_id)
    assert.are.equal('launching', evt.state)
    assert.are.equal('codex', evt.agent)
    assert.are.equal('justdo', evt.skill)
  end)

  it('keeps runtime contract fields from state payloads', function()
    local line =
      '{"ts":"2026-06-07T13:03:20Z","run_id":"wflw-150317-2472","kind":"state","payload":{"agent":"codex","skill":"workflow","mode":"implement","state":"launching","session_id":"session-1","launcher_pid":123,"transcript":"/tmp/t.log","report":"/tmp/r.md","heartbeat_at":"2026-06-07T13:03:21Z","liveness":"heartbeat","operator_state":"running","artifact_gate":"pending"}}'
    local evt = events.parse_line(line)
    assert.is_not_nil(evt)
    assert.are.equal('session-1', evt.session_id)
    assert.are.equal('/tmp/t.log', evt.transcript)
    assert.are.equal('/tmp/r.md', evt.report)
    assert.are.equal('heartbeat', evt.liveness)
    assert.are.equal('pending', evt.artifact_gate)
  end)

  it('parses a spawn-update event (forward compat)', function()
    local line =
      '{"ts":"2026-05-24T07:35:43Z","run_id":"just-073543-46421","kind":"spawn-update","payload":{"agent":"codex","skill":"implement","mode":"terminal","state":"completed","session_id":"abc","exit_code":0,"launcher_pid":12345}}'
    local evt = events.parse_line(line)
    assert.is_not_nil(evt)
    assert.are.equal('completed', evt.state)
    assert.are.equal(0, evt.exit_code)
    assert.are.equal(12345, evt.launcher_pid)
  end)

  it('rejects malformed JSON', function()
    local evt, err = events.parse_line '{not json'
    assert.is_nil(evt)
    assert.are.equal('bad_json', err)
  end)

  it('rejects empty lines', function()
    local evt, err = events.parse_line ''
    assert.is_nil(evt)
    assert.are.equal('empty', err)
  end)

  it('rejects unrelated kinds', function()
    local line =
      '{"kind":"heartbeat","run_id":"x","payload":{"state":"running"}}'
    local evt, err = events.parse_line(line)
    assert.is_nil(evt)
    assert.are.equal('kind_filtered', err)
  end)

  it('rejects events with missing state', function()
    local line = '{"kind":"state","run_id":"x","payload":{"agent":"codex"}}'
    local evt, err = events.parse_line(line)
    assert.is_nil(evt)
    assert.are.equal('no_state', err)
  end)
end)

describe('events_jsonl_tail.feed', function()
  it('records transitions only when state changes', function()
    local runs, transitions = {}, {}
    local chunk = table.concat({
      '{"kind":"state","run_id":"r1","ts":"t1","payload":{"agent":"codex","skill":"implement","state":"launching","previous_state":""}}',
      '{"kind":"state","run_id":"r1","ts":"t2","payload":{"agent":"codex","skill":"implement","state":"launching","previous_state":"launching"}}',
      '{"kind":"state","run_id":"r1","ts":"t3","payload":{"agent":"codex","skill":"implement","state":"completed","previous_state":"launching"}}',
    }, '\n')
    local parsed = events.feed(runs, transitions, chunk)
    assert.are.equal(3, parsed)
    assert.are.equal(2, #transitions)
    assert.are.equal('launching', transitions[1].state)
    assert.are.equal('completed', transitions[2].state)
    assert.are.equal('completed', runs['r1'].state)
  end)

  it(
    'survives partial lines (final line without trailing newline)',
    function()
      local runs, transitions = {}, {}
      local chunk =
        '{"kind":"state","run_id":"r2","ts":"t1","payload":{"agent":"claude","skill":"implement","state":"running","previous_state":""}}'
      local parsed = events.feed(runs, transitions, chunk)
      assert.are.equal(1, parsed)
      assert.are.equal('running', runs['r2'].state)
    end
  )
end)

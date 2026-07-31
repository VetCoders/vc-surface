-- luacheck: max line length 250

local _GLOBAL = {}
local commands = {}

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
  read_dir = function(path)
    local out = {}
    local p = io.popen('find ' .. string.format('%q', path) .. ' -maxdepth 1 -type f')
    if p then
      for line in p:lines() do
        out[#out + 1] = line
      end
      p:close()
    end
    return out
  end,
  run_child_process = function(argv)
    commands[#commands + 1] = argv
    return true, '{"ok":true,"verb":"inspect"}', ''
  end,
}

package.path = (
  debug.getinfo(1, 'S').source:gsub('^@', ''):gsub('/[^/]+$', '')
)
  .. '/../?.lua;'
  .. package.path

local bridge = require 'runtime_bridge'

local function write(path, body)
  os.execute('mkdir -p ' .. string.format('%q', path:gsub('/[^/]+$', '')))
  local f = assert(io.open(path, 'wb'))
  f:write(body)
  f:close()
end

describe('runtime_bridge', function()
  it('normalizes canonical run snapshots', function()
    local root = os.tmpname()
    os.remove(root)
    local control = root .. '/control_plane'
    bridge.set_control_home(control)
    write(
      control .. '/runs/wflw-123.json',
      '{"run_id":"wflw-123","agent":"codex","skill":"workflow","mode":"implement","state":"launching","session_id":"s1","launcher_pid":42,"latest_transcript":"/tmp/t.log","latest_report":"/tmp/r.md","updated_at":"2026-06-07T13:03:20Z","health":"active"}'
    )

    local run = bridge.read_run 'wflw-123'
    assert.are.equal('wflw-123', run.run_id)
    assert.are.equal('running', run.state)
    assert.are.equal('/tmp/t.log', run.transcript)
    assert.is_true(run.lifecycle.await)
    assert.is_true(run.lifecycle.stop)
    assert.is_false(run.lifecycle.resume)
  end)

  it('prefers owner-provided lifecycle controls over local state guesses', function()
    local root = os.tmpname()
    os.remove(root)
    local control = root .. '/control_plane'
    bridge.set_control_home(control)
    write(
      control .. '/runs/wflw-789.json',
      '{"run_id":"wflw-789","agent":"codex","skill":"workflow","mode":"implement","state":"running","updated_at":"2026-06-07T13:05:20Z","health":"active","lifecycle":{"await":true,"inspect":true,"stop":false,"cancel":false,"resume":false}}'
    )

    local run = bridge.read_run 'wflw-789'
    assert.are.equal('running', run.state)
    assert.is_true(run.lifecycle.await)
    assert.is_false(run.lifecycle.stop)
    assert.is_false(run.lifecycle.cancel)
    assert.is_false(run.lifecycle.resume)
  end)

  it('merges snapshot runs into the event registry', function()
    local root = os.tmpname()
    os.remove(root)
    local control = root .. '/control_plane'
    bridge.set_control_home(control)
    write(
      control .. '/runs/impl-456.json',
      '{"run_id":"impl-456","agent":"claude","skill":"implement","mode":"implement","state":"completed","exit_code":0,"updated_at":"2026-06-07T13:04:20Z","health":"final"}'
    )

    local merged = bridge.merge_snapshot_runs {}
    assert.are.equal('completed', merged['impl-456'].state)
    assert.is_true(merged['impl-456'].lifecycle.resume)
  end)

  it('invokes the runtime command adapter as JSON surface', function()
    bridge.set_runtime_cli '/tmp/vc-terminal-runtime'
    local result = bridge.run_command { 'inspect', 'impl-456' }
    assert.is_true(result.ok)
    assert.are.equal('inspect', result.payload.verb)
    assert.are.equal('/tmp/vc-terminal-runtime', commands[#commands][1])
    assert.are.equal('inspect', commands[#commands][2])
  end)

  it('prefers bundled sibling runtime helper inside app resources', function()
    local root = os.tmpname()
    os.remove(root)
    os.execute('mkdir -p ' .. string.format('%q', root))
    write(root .. '/vc-terminal-runtime', '#!/usr/bin/env python3\n')

    assert.are.equal(root .. '/vc-terminal-runtime', bridge.default_runtime_cli_for_dir(root))
  end)

  it('falls back to repo asset helper when running from config tree', function()
    local root = os.tmpname()
    os.remove(root)
    os.execute('mkdir -p ' .. string.format('%q', root))

    assert.are.equal(
      root .. '/../../assets/vc_terminal/vc-terminal-runtime',
      bridge.default_runtime_cli_for_dir(root)
    )
  end)
end)

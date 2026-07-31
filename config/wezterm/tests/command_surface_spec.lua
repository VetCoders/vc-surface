-- luacheck: max line length 250

local _GLOBAL = {}
local performed = {}
local toasts = {}
local sent_lines = {}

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
  action_callback = function(fn)
    return fn
  end,
  action = {
    InputSelector = function(spec)
      spec.kind = 'InputSelector'
      return spec
    end,
    PromptInputLine = function(spec)
      spec.kind = 'PromptInputLine'
      return spec
    end,
  },
  log_error = function() end,
}

package.path = (
  debug.getinfo(1, 'S').source:gsub('^@', ''):gsub('/[^/]+$', '')
)
  .. '/../?.lua;'
  .. package.path

local bridge = require 'runtime_bridge'
local command_surface = require 'command_surface'

local function write(path, body)
  os.execute('mkdir -p ' .. string.format('%q', path:gsub('/[^/]+$', '')))
  local f = assert(io.open(path, 'wb'))
  f:write(body)
  f:close()
end

local function pane(vars)
  return {
    get_user_vars = function()
      return vars or {}
    end,
    send_text = function(_, line)
      sent_lines[#sent_lines + 1] = line
    end,
  }
end

local window = {
  perform_action = function(_, action, target_pane)
    performed[#performed + 1] = { action = action, pane = target_pane }
  end,
  toast_notification = function(_, title, body)
    toasts[#toasts + 1] = { title = title, body = body }
  end,
}

local function entry_by_brief(entries, brief)
  for _, entry in ipairs(entries) do
    if entry.brief == brief then
      return entry
    end
  end
  return nil
end

describe('command_surface', function()
  before_each(function()
    performed = {}
    toasts = {}
    sent_lines = {}
    _GLOBAL = {}
  end)

  it('filters recent lifecycle actions through owner-provided controls', function()
    local root = os.tmpname()
    os.remove(root)
    local control = root .. '/control_plane'
    bridge.set_control_home(control)
    write(
      control .. '/runs/run-stop.json',
      '{"run_id":"run-stop","agent":"codex","skill":"implement","mode":"implement","state":"running","updated_at":"2026-06-12T10:00:00Z","lifecycle":{"await":true,"inspect":true,"stop":true,"cancel":true,"resume":false}}'
    )
    write(
      control .. '/runs/run-readonly.json',
      '{"run_id":"run-readonly","agent":"claude","skill":"review","mode":"review","state":"running","updated_at":"2026-06-12T10:01:00Z","lifecycle":{"await":true,"inspect":true,"stop":false,"cancel":false,"resume":false}}'
    )

    local entries = command_surface.palette_entries(nil, pane {})
    local stop = assert(entry_by_brief(entries, 'vc-terminal: stop recent run...'))

    stop.action(window, pane {})

    assert.are.equal(1, #performed)
    local choices = performed[1].action.choices
    assert.are.equal(1, #choices)
    assert.are.equal('run-stop', choices[1].id)
  end)

  it('prints current-run lifecycle commands into the pane when legal', function()
    local root = os.tmpname()
    os.remove(root)
    local control = root .. '/control_plane'
    bridge.set_control_home(control)
    bridge.set_runtime_cli('/tmp/vc terminal runtime')
    write(
      control .. '/runs/run-current.json',
      '{"run_id":"run-current","agent":"codex","skill":"implement","mode":"implement","state":"running","updated_at":"2026-06-12T10:00:00Z","lifecycle":{"await":true,"inspect":true,"stop":true,"cancel":true,"resume":false}}'
    )

    local entries = command_surface.palette_entries(nil, pane { VC_RUN_ID = 'run-current' })
    local stop = assert(entry_by_brief(entries, 'vc-terminal: stop run-current'))

    stop.action(window, pane { VC_RUN_ID = 'run-current' })

    assert.are.equal("'/tmp/vc terminal runtime' 'stop' 'run-current'\n", sent_lines[1])
  end)
end)

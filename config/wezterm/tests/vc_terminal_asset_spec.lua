-- luacheck: max line length 250

local handlers = {}
local _GLOBAL = {}

package.loaded['wezterm'] = {
  GLOBAL = setmetatable({}, {
    __index = function(_, k)
      return _GLOBAL[k]
    end,
    __newindex = function(_, k, v)
      _GLOBAL[k] = v
    end,
  }),
  action_callback = function(fn)
    return fn
  end,
  action = {
    InputSelector = function(spec)
      return spec
    end,
    PromptInputLine = function(spec)
      return spec
    end,
  },
  format = function(items)
    local parts = {}
    for _, item in ipairs(items or {}) do
      if item.Text then
        parts[#parts + 1] = item.Text
      end
    end
    return table.concat(parts)
  end,
  json_parse = function()
    return {}
  end,
  log_error = function() end,
  log_info = function() end,
  on = function(name, fn)
    handlers[name] = fn
  end,
  read_dir = function()
    return {}
  end,
  run_child_process = function()
    return true, '{"ok":true}', ''
  end,
  truncate_right = function(s, n)
    if #s <= n then
      return s
    end
    return s:sub(1, n)
  end,
}

local test_dir = debug.getinfo(1, 'S').source:gsub('^@', ''):gsub('/[^/]+$', '')
package.path = test_dir
  .. '/../../../assets/vc_terminal/?.lua;'
  .. test_dir
  .. '/../?.lua;'
  .. package.path

describe('vc-terminal bundled asset', function()
  before_each(function()
    handlers = {}
    _GLOBAL = {}
  end)

  it('loads the shared Vibecrafted observability default', function()
    package.loaded.vc-terminal = nil
    local vc-terminal = require 'vc-terminal'
    local config = vc-terminal.apply {}

    assert.are.equal('Vibecrafted Strict', config.color_scheme)
    assert.is_not_nil(handlers['format-window-title'])
    assert.is_not_nil(handlers['format-tab-title'])
    assert.is_not_nil(handlers['update-right-status'])
    assert.is_not_nil(handlers['augment-command-palette'])
    assert.are.equal('vc-terminal', handlers['format-window-title']())
  end)
end)

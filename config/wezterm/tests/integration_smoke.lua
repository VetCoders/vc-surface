-- Headless integration smoke for vibecrafted.lua against a real events.jsonl.
-- Run: lua config/wezterm/tests/integration_smoke.lua [path_to_events.jsonl]
-- Asserts: parser ingests >0 lines, registry has at least one run, no Lua errors.

local SCRIPT_DIR = (
  debug.getinfo(1, 'S').source:gsub('^@', ''):gsub('/[^/]+$', '')
)
package.path = SCRIPT_DIR .. '/../?.lua;' .. package.path

local _G_STORE = {}
local _EVENTS = {}

-- Faithful wezterm.GLOBAL semantics: stored tables come back as proxies that
-- only accept STRING keys (real wezterm throws "can only index objects using
-- string values" on numeric/other keys). List-style numeric appends into
-- GLOBAL-backed tables must fail here exactly like they fail in production.
local _PROXY_INNER = setmetatable({}, { __mode = 'k' })

local function global_proxy(inner)
  local proxy = setmetatable({}, {
    __index = function(_, k)
      if type(k) ~= 'string' then
        error('can only index objects using string values', 2)
      end
      local v = inner[k]
      if type(v) == 'table' then
        return global_proxy(v)
      end
      return v
    end,
    __newindex = function(_, k, v)
      if type(k) ~= 'string' then
        error('can only index objects using string values', 2)
      end
      inner[k] = _PROXY_INNER[v] or v
    end,
    __len = function()
      return 0
    end,
    __pairs = function()
      return function(_, k)
        local nk, nv = next(inner, k)
        if type(nv) == 'table' then
          nv = global_proxy(nv)
        end
        return nk, nv
      end, inner, nil
    end,
  })
  _PROXY_INNER[proxy] = inner
  return proxy
end

-- Minimal wezterm stub good enough for headless module load.
package.loaded['wezterm'] = {
  GLOBAL = setmetatable({}, {
    __index = function(_, k)
      local v = _G_STORE[k]
      if type(v) == 'table' then
        return global_proxy(v)
      end
      return v
    end,
    __newindex = function(_, k, v)
      _G_STORE[k] = _PROXY_INNER[v] or v
    end,
  }),
  json_parse = function(s)
    -- delegate to luajson-style decode via a small recursive descent
    local pos = 1
    local function err(msg)
      error(msg .. ' at ' .. pos .. ': ' .. s:sub(pos, pos + 20))
    end
    local function skip()
      while pos <= #s and s:sub(pos, pos):match '%s' do
        pos = pos + 1
      end
    end
    local parse_value
    local function parse_string()
      assert(s:sub(pos, pos) == '"')
      pos = pos + 1
      local start = pos
      while pos <= #s and s:sub(pos, pos) ~= '"' do
        if s:sub(pos, pos) == '\\' then
          pos = pos + 2
        else
          pos = pos + 1
        end
      end
      local out = s:sub(start, pos - 1):gsub(
        '\\(.)',
        { ['n'] = '\n', ['t'] = '\t', ['"'] = '"', ['\\'] = '\\' }
      )
      pos = pos + 1
      return out
    end
    local function parse_number()
      local start = pos
      while pos <= #s and s:sub(pos, pos):match '[%-%+%.%deE]' do
        pos = pos + 1
      end
      return tonumber(s:sub(start, pos - 1)) or err 'bad number'
    end
    local function parse_object()
      assert(s:sub(pos, pos) == '{')
      pos = pos + 1
      skip()
      local out = {}
      if s:sub(pos, pos) == '}' then
        pos = pos + 1
        return out
      end
      while true do
        skip()
        local k = parse_string()
        skip()
        assert(s:sub(pos, pos) == ':')
        pos = pos + 1
        skip()
        out[k] = parse_value()
        skip()
        if s:sub(pos, pos) == ',' then
          pos = pos + 1
        else
          assert(s:sub(pos, pos) == '}')
          pos = pos + 1
          break
        end
      end
      return out
    end
    local function parse_array()
      assert(s:sub(pos, pos) == '[')
      pos = pos + 1
      skip()
      local out, n = {}, 0
      if s:sub(pos, pos) == ']' then
        pos = pos + 1
        return out
      end
      while true do
        skip()
        n = n + 1
        out[n] = parse_value()
        skip()
        if s:sub(pos, pos) == ',' then
          pos = pos + 1
        else
          assert(s:sub(pos, pos) == ']')
          pos = pos + 1
          break
        end
      end
      return out
    end
    parse_value = function()
      skip()
      local c = s:sub(pos, pos)
      if c == '{' then
        return parse_object()
      elseif c == '[' then
        return parse_array()
      elseif c == '"' then
        return parse_string()
      elseif c == 't' then
        pos = pos + 4
        return true
      elseif c == 'f' then
        pos = pos + 5
        return false
      elseif c == 'n' then
        pos = pos + 4
        return nil
      else
        return parse_number()
      end
    end
    return parse_value()
  end,
  log_info = function(...)
    io.stderr:write('[log_info] ', table.concat({ ... }, ' '), '\n')
  end,
  truncate_right = function(str, n)
    if not str or not n or #str <= n then
      return str
    end
    return str:sub(1, n)
  end,
  emit = function(name, ...)
    _EVENTS[#_EVENTS + 1] = { name = name, args = { ... } }
  end,
  read_dir = function()
    return {}
  end,
  run_child_process = function()
    return true, '{"ok":true}', ''
  end,
  format = function(items)
    local parts = {}
    for _, it in ipairs(items or {}) do
      if it.Text then
        parts[#parts + 1] = it.Text
      end
    end
    return table.concat(parts)
  end,
}

local events_path = arg[1]
  or (os.getenv 'HOME' .. '/.vibecrafted/control_plane/events.jsonl')
print('Using events.jsonl: ' .. events_path)

local events = require 'events_jsonl_tail'
local status_bar = require 'status_bar'
-- side-effect require to make sure the entrypoint loads cleanly
require 'vibecrafted'

events.set_path(events_path)

local parsed, err = events.poll()
print(string.format('Parsed: %d (err=%s)', parsed, tostring(err)))
assert(
  parsed > 0,
  'expected to ingest at least 1 line from real events.jsonl'
)

local runs = events_path == ':none:' and {}
  or _G_STORE[events.GLOBAL_RUNS_KEY]
local count = 0
for _ in pairs(runs or {}) do
  count = count + 1
end
print(string.format('Runs in registry: %d', count))
assert(count > 0, 'registry must hold at least 1 run after poll')

local summary = status_bar.summary(runs)
print('Status: ' .. summary.main)

local transitions = events.drain_transitions()
print(string.format('Transitions emitted: %d', #transitions))

print 'OK'

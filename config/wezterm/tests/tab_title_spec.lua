-- luacheck: max line length 250

package.loaded['wezterm'] = {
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

local tab_title = require 'tab_title'

describe('tab_title', function()
  it('prefers explicit VC_RUN_ID pane user vars over process heuristics', function()
    local tab = {
      tab_title = '',
      active_pane = {
        title = 'plain shell',
        foreground_process_name = '/bin/zsh',
        get_user_vars = function()
          return {
            VC_RUN_ID = 'wflw-150317-2472',
            VC_AGENT = 'codex',
            VC_SKILL = 'workflow',
            VC_RUN_STATE = 'running',
          }
        end,
      },
    }
    local rendered = tab_title.render(tab, 80, {})
    assert.are.equal(' codex/workflow #150317 [running] ', rendered[2].Text)
  end)
end)

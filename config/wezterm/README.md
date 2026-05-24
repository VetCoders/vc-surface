# wezterm + vibecrafted

WezTerm Lua module that surfaces [vibecrafted](https://github.com/vetcoders/vibecrafted)
spawn lifecycle inside the terminal:

- **Tab title** flips to `agent/skill #shortid [state]` with a state-coloured tint
  (running = yellow, completed = green, failed = red).
- **Right status bar** shows live aggregate (`vc: N active | last: codex/justdo [completed]`).
- **OS toast notification** fires once per `completed`/`failed` transition.
- **Custom event**: `wezterm.emit('vibecrafted-state-change', transition)` for
  downstream Lua plumbing.

All data is read from `~/.vibecrafted/control_plane/events.jsonl` — the
canonical write surface owned by `vibecrafted-core`. WezTerm is a pure consumer;
no Rust changes upstream.

## Install

Clone or symlink this `config/wezterm/` directory next to your own wezterm
config and require it:

```bash
# example layout — your repo root
cd ~/.config/wezterm
ln -s /path/to/wezterm/config/wezterm vibecrafted

# then in ~/.config/wezterm/wezterm.lua:
local wezterm = require 'wezterm'
local config = wezterm.config_builder()

package.path = wezterm.config_dir .. '/vibecrafted/?.lua;' .. package.path
require('vibecrafted').apply(config)

return config
```

If `vibecrafted.apply()` is **not** called, none of the hooks are registered
and existing wezterm behaviour is unchanged.

## How it works

`vibecrafted.apply(config)` registers three event handlers:

| hook                  | purpose                                                       |
| --------------------- | ------------------------------------------------------------- |
| `update-right-status` | poll `events.jsonl`, render aggregate, fire toasts            |
| `update-status`       | redundant poll (catches inactive windows)                     |
| `format-tab-title`    | render per-tab title using heuristic pane→run match           |

Polling interval defaults to `status_update_interval = 1000` (1 s). Override:

```lua
config.status_update_interval = 500  -- 2× faster, ~2× CPU
require('vibecrafted').apply(config)
```

### Event format

Both `kind: "state"` (current vibecrafted-core canonical) and `kind: "spawn-update"`
(future schema in the brief) are accepted. The parser pulls `agent`, `skill`,
`state`, `previous_state`, `exit_code`, `launcher_pid`, `transcript`, `report`,
`session_id` from `payload`.

### Tab → run association

Heuristic, not authoritative: a tab is matched to the most recent run for an
agent if its active pane's foreground process basename matches a known agent
name (`codex`, `claude`, `gemini`, `junie`, `qwen`), or the pane title contains
the agent name. When `vibecrafted-core` starts emitting OSC user-vars (or a
PID↔run_id map), this heuristic should be replaced. Tracked as B-1 follow-up.

### Custom events.jsonl path

```lua
local vc = require 'vibecrafted'
vc.set_events_path '/some/other/events.jsonl'
vc.apply(config)
```

## Smoke test

```bash
# 1. Append a fake completion to events.jsonl
echo '{"ts":"2026-05-24T12:00:00Z","run_id":"smoke-001","kind":"state",
"payload":{"agent":"codex","skill":"implement","state":"completed",
"previous_state":"running","exit_code":0,"mode":"implement","health":"final"}}' \
  >> ~/.vibecrafted/control_plane/events.jsonl

# 2. wezterm tab should fire a toast within ~1 s
```

## Tests

```bash
busted config/wezterm/tests/
```

The busted suite uses an inline shim for `wezterm.json_parse` and `wezterm.GLOBAL`
so it can run without the wezterm binary in PATH.

## Files

| file                              | purpose                                                  |
| --------------------------------- | -------------------------------------------------------- |
| `vibecrafted.lua`                 | main module, exports `M.apply(config)`                   |
| `events_jsonl_tail.lua`           | polled JSONL reader with offset + rotation handling      |
| `tab_title.lua`                   | pure render: tab → FormatItems                           |
| `status_bar.lua`                  | pure render: registry → FormatItems + plaintext fallback |
| `sample-wezterm.lua`              | opinionated reference config                             |
| `tests/events_jsonl_parse_spec.lua` | busted spec for the parser                             |

---

_𝚅𝚒𝚋𝚎𝚌𝚛𝚊𝚏𝚝𝚎𝚍. with AI Agents by VetCoders (c)2024-2026 LibraxisAI_

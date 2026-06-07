# wezterm + vibecrafted

WezTerm Lua module that surfaces [vibecrafted](https://github.com/vetcoders/vibecrafted)
spawn lifecycle inside the terminal:

- **Tab title** flips to `agent/skill #shortid [state]` with a state-coloured tint
  (running = yellow, completed = green, failed = red).
- **Right status bar** shows live aggregate (`vc: N active | last: codex/justdo [completed]`).
- **OS toast notification** fires once per `completed`/`failed` transition.
- **Command palette actions** expose thin `await`, `inspect`, `stop`, `resume`,
  and `cancel` verbs that route to the Vibecrafted runtime owner.
- **Custom event**: `wezterm.emit('vibecrafted-state-change', transition)` for
  downstream Lua plumbing.

Display data is read from `~/.vibecrafted/control_plane/events.jsonl` and
`~/.vibecrafted/control_plane/runs/<run_id>.json` — the canonical write surfaces
owned by `vibecrafted-core`. Lifecycle verbs are executed by the bundled
`vc-terminal-runtime` adapter, which imports `vibecrafted_core` and returns
machine-readable JSON. WezTerm is a pure terminal surface; it does not own run
lifecycle and does not scrape foreground processes as truth.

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
| `format-tab-title`    | render per-tab title from `VC_RUN_ID` vars, with legacy fallback |
| `augment-command-palette` | expose thin lifecycle verbs through runtime owner          |

Polling interval defaults to `status_update_interval = 1000` (1 s). Override:

```lua
config.status_update_interval = 500  -- 2× faster, ~2× CPU
require('vibecrafted').apply(config)
```

### Event format

Both `kind: "state"` (current vibecrafted-core canonical) and `kind: "spawn-update"`
are accepted. The parser pulls `agent`, `skill`, `state`, `previous_state`,
`exit_code`, `launcher_pid`, `transcript`, `report`, `session_id`, heartbeat,
liveness, artifact gate, and lifecycle availability from `payload`.

### Tab → run association

Authoritative path: panes expose `VC_RUN_ID`, `VC_AGENT`, `VC_SKILL`, and
`VC_RUN_STATE` user vars from the runtime launcher/agent side. If those are not
present, the old foreground-process/title heuristic remains as a compatibility
fallback only.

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
| `runtime_bridge.lua`              | control-plane snapshot reader + runtime command adapter  |
| `command_surface.lua`             | command palette lifecycle actions                        |
| `tab_title.lua`                   | pure render: tab → FormatItems                           |
| `status_bar.lua`                  | pure render: registry → FormatItems + plaintext fallback |
| `sample-wezterm.lua`              | opinionated reference config                             |
| `tests/events_jsonl_parse_spec.lua` | busted spec for the parser                             |

---

_𝚅𝚒𝚋𝚎𝚌𝚛𝚊𝚏𝚝𝚎𝚍. with AI Agents by VetCoders (c)2024-2026 LibraxisAI_

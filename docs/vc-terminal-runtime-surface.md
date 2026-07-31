# vc-terminal Runtime Surface

`vc-terminal` is the Vibecrafted terminal viewport: GPU terminal, tabs, panes,
and local mux visibility for agent runs. It must not become a second lifecycle
owner.

## Ownership Split

- `vibecrafted-app/mux-agent` owns lifecycle and MCP supervision.
- `vibecrafted-app/tui-agent` owns the operator cockpit and dashboard logic.
- `vibecrafted-app/tray-agent` owns menu-bar status and short commands.
- `vc-terminal` owns terminal rendering, panes, tabs, local mux attach, and
  human-readable run observation.

## Contract To Import

The sibling app already emits and consumes `SpawnUpdate` with:

- `run_id`
- `agent`
- `skill`
- `mode`
- `state`
- `session_id`
- `exit_code`
- `launcher_pid`
- `transcript`
- `report`
- `ts`

That maps directly to `vc-terminal` tab titles, right status, pane metadata,
recent run menus, and future command palette entries.

## Missing Control Verbs

Agents still need a stable control-plane API for:

- `await`
- `inspect`
- `stop`
- `resume`
- `cancel`

Those verbs should land in the Vibecrafted launcher/runtime control plane first,
then be surfaced in `vc-terminal` as thin commands. The terminal should call the
runtime owner, not infer lifecycle from pane/process scraping.

## First Integration Cut

1. Keep internal WezTerm binary/crate names stable.
2. Ship the app as `vc-terminal.app` with the `vc_terminal.svg` icon.
3. Bundle `assets/vc_terminal/vc_terminal.lua` as the strict Vibecrafted theme
   and status/tab formatting preset.
4. Add a local signed/notarized release pipeline that writes:
   - `dist/vc-terminal.app`
   - `~/Libraxis/vc-runtime/releases/dmg/vc-terminal.dmg`
5. Next runtime cut: add a small `vcctl` bridge command or Lua event adapter
   that reads `$VIBECRAFTED_HOME/control_plane/runs/*.json` and emits pane
   user vars (`VC_RUN_ID`, `VC_AGENT`, `VC_RUN_STATE`) without owning the run.

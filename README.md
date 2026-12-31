<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/plugin-banner-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="assets/brand/plugin-banner-light.svg">
    <img alt="Xenon Roblox Studio Plugin — Agentic Sync & Live Patch" src="assets/brand/plugin-banner-light.svg" width="680">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/mohammadaboalnadar/xenon-roblox/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/mohammadaboalnadar/xenon-roblox/ci.yml?branch=main&style=flat-square&label=CI"></a>
  <a href="https://github.com/mohammadaboalnadar/xenon-roblox/releases"><img alt="Release" src="https://img.shields.io/github/v/release/mohammadaboalnadar/xenon-roblox?style=flat-square&color=586EF8"></a>
  <a href="LICENSE.md"><img alt="License: Apache-2.0" src="https://img.shields.io/badge/license-Apache--2.0-555555?style=flat-square"></a>
</p>

Companion Roblox Studio plugin for [Xenon](https://github.com/mohammadaboalnadar/xenon) — designed from the ground up for full-place Git workflows and autonomous AI-agent control without manual confirmation bottlenecks.

---

## Key Features

- **Agentic-First, Unobtrusive Defaults**: Ships with `DisplayPrompts = "Never"` and `ShowUiOnConnect = false` so large sync updates never pause waiting for manual clicks and the Studio GUI stays out of the way until opened manually from the toolbar or remotely by an agent.
- **Quiet Background Auto-Connect**: Polls silently every 2 seconds and connects automatically whenever a local `xenon dev` or `xenon serve` session comes online — even if Studio was opened first.
- **Bidirectional Remote Control**: Reports live status (place info, pending prompts, `ReloadRequired` state, `uiOpen`, resolved settings) to the Xenon server and accepts remote `ResolvePrompt`, `ForceSync`, `Rehydrate`, `SetPluginConfig`, `SetPluginUi`, and synchronous `ExecuteCode` commands.
- **Lossless Live Patching**: Applies scripts, UI, parts, models, 2-pass cross-file `Ref` properties (`PrimaryPart`, `WeldConstraint`, `Motor6D`, `ObjectValue`, `Adornee`), `MeshPart`s, and CSG unions (`rbxasset://xenon/`).
- **Non-Destructive `Rehydrate` & `ReloadRequired`**: Synchronizes server/Studio instance IDs silently after `.rbxl` save syncbacks, and displays a dismissible warning banner when non-live-patchable assets (`Terrain.rbxm`) change on disk.

---

## Install & Build Locally

Install the latest prebuilt plugin via the Xenon CLI:

```bash
xenon plugin
```

Or build directly from this repository into Roblox Studio's local `Plugins` folder:

```bash
wally install
xenon build --plugin
```

To build a standalone `.rbxm` file in the repo directory:

```bash
xenon build -o Xenon.rbxm
```

---

## For AI Agents: Autonomous Plugin Setup, Control & Troubleshooting

If you are an AI agent setting up or operating the Xenon Roblox Studio plugin for a user, follow this runbook. For complete workspace onboarding (importing existing cloud games, zero-experience Git/GitHub setup, and Open Cloud CD), see the [End-to-End Agent Onboarding Guide in the main Xenon repository](https://github.com/mohammadaboalnadar/xenon#for-ai-agents-end-to-end-autonomous-setup--onboarding).

### 1. Check Plugin & Connection State

Call `xenon_status` (or `xenon status --json`) and inspect:

- `pluginInstalled` and `pluginPath`: whether `Xenon.rbxm` is present in Studio's local `Plugins` folder.
- `studioInstalled` and `studioRunning`: whether Roblox Studio is available/running.
- `liveServer.status.connectedClients`: live Studio instances connected to the active Xenon server, including each client's `clientId`, `placeName`, `state`, `uiOpen`, `pendingPrompt`, `reloadRequired`, and `pluginConfig`.

### 2. Install or Rebuild the Plugin Automatically

- **From GitHub releases / bundled binary**: Call `xenon_plugin_install()` (or `xenon plugin --yes`).
- **From a local `xenon-roblox` checkout**: Call `xenon_plugin_install(sourceProject="<abs-path-to-xenon-roblox>")` (or run `xenon build --plugin --json` inside this repo).
- **Opening Studio with zero manual clicks**:
  - Call `xenon_session_start(mode="dev", launchStudio=true, waitForClientMs=15000)` to build `.xenon/<place>.rbxl`, start the live server, launch Studio, and wait for the plugin to auto-connect.
  - If Roblox Studio is already open and you have **Roblox Studio MCP** available, call `xenon_session_start(mode="dev", launchStudio=false)` and switch Studio directly to the local copy via `close_place` -> `open_place(file_path="<abs-path>/.xenon/<place>.rbxl")`.
  - If Studio is not open and you need to browse or open an existing Roblox cloud place first, call `xenon_studio_launch(startPage=true, onlyIfNotRunning=true)` and then use Roblox Studio MCP `list_roblox_studios` -> `list_place` -> `open_place`.

### 3. Remote Control Tools for Connected Studio Clients

Once `xenon_status` shows a connected client, you can control the plugin without asking the user to click Studio UI:

| Task | MCP Tool | Headless CLI Equivalent |
| --- | --- | --- |
| Read all live plugin settings | `xenon_plugin_config_get()` | `xenon status --json` |
| Change a plugin setting (`DisplayPrompts`, `ShowUiOnConnect`, `AutoConnect`, `ChangesThreshold`, `KeepUnknowns`, `LogLevel`, etc.) | `xenon_plugin_config_set(setting="DisplayPrompts", value="Never", level="Global")` | `xenon control plugin-config DisplayPrompts Never --level Global --json` |
| Open or close the Studio plugin GUI (`main`, `settings`, `help`) | `xenon_studio_ui(open=true, widget="main")` | `xenon control ui --open --widget main --json` |
| Approve or reject a pending confirmation prompt | `xenon_studio_approve_prompt(accept=true)` | `xenon control approve --json` |
| Force full sync bypassing thresholds | `xenon_studio_force_sync()` | `xenon control force-sync --json` |
| Re-map instance IDs non-destructively | `xenon_studio_rehydrate()` | `xenon control rehydrate --json` |
| Execute Luau inside Studio & capture logs/returns/tracebacks | `xenon_studio_exec(code="return workspace:GetChildren()")` | `xenon exec "return workspace.Name" --wait --json` |

### 4. Troubleshooting Auto-Connect

- **Plugin installed but not connecting**: Ensure `xenon dev` or `xenon serve` is running on the same `host`/`port` configured in the plugin (defaults to `localhost:8000`). If Studio was launched *before* `Xenon.rbxm` was first written to `Plugins/`, open/reopen a place or relaunch Studio once so Studio loads the new `.rbxm`.
- **User wants to inspect connection status visually**: Never leave them guessing — call `xenon_studio_ui(open=true, widget="main")` to pop open the Xenon dock widget inside Studio, or tell them they can toggle it anytime from the **Plugins -> Xenon** toolbar button.
- **`ReloadRequired` reported in `xenon_status`**: Occurs when `Terrain.rbxm` or another non-live-patchable file changed on disk (e.g., after `git pull`). Rebuild via `xenon_build(managedLocal=true)` and reopen `.xenon/<place>.rbxl` (via Roblox Studio MCP `close_place` + `open_place`, or `xenon_studio_launch(rebuild=true)`).

---

## Plugin Settings Reference

| Setting | Default | Description |
| --- | --- | --- |
| `DisplayPrompts` | `"Never"` | `"Never"`, `"Initial"`, or `"Always"` — controls whether Studio asks for manual confirmation on sync updates |
| `ShowUiOnConnect` | `false` | Whether to automatically open the plugin GUI upon connecting (always toggleable manually or via `xenon_studio_ui`) |
| `AutoConnect` | `true` | Automatically discover and connect to running Xenon servers every 2 seconds |
| `AutoReconnect` | `true` | Automatically reconnect if the local Xenon server restarts |
| `ChangesThreshold` | `5` | Number of changes before triggering a prompt when `DisplayPrompts` is not `"Never"` |
| `LiveHydrate` | `true` | Attach to existing Studio instances rather than duplicating them |
| `KeepUnknowns` | `false` | Preserve unknown Studio-only instances during sync |
| `LogLevel` | `"Warn"` | Plugin console logging verbosity (`Off`, `Error`, `Warn`, `Info`, `Debug`, `Trace`) |

---

## Related Repository

- Main CLI, Smart Hybrid syncback engine, Open Cloud CD, and native MCP server: [xenon](https://github.com/mohammadaboalnadar/xenon)

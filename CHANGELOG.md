# Changelog

All notable changes to the Xenon Roblox Studio plugin are documented in this file.

## [0.1.0] - 2026-12-30

### Added
- Agentic-first defaults (`DisplayPrompts = "Never"`, `ShowUiOnConnect = false`) and 2-second quiet background auto-connect.
- Bidirectional Studio control plane client: live status reporting (`/client/status`), non-blocking prompt state with remote `ResolvePrompt`, `ForceSync`, `Rehydrate`, `SetPluginConfig`, `SetPluginUi`, and synchronous `Executor` result capture (`/client/exec-result`).
- 2-pass live `Ref` property application, generalized `MeshPart` + CSG `binarySource` loading via `rbxasset://xenon/`, and non-duplicating `LiveHydrate`.
- Managed local `.rbxl` silent auto-connect (`GameId == 0` / `PlaceId == 0`) and dismissible `ReloadRequired` warning banner.

### Notes
- Forked from [argon-roblox](https://github.com/argon-rbx/argon-roblox) (Apache-2.0).

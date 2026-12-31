# Xenon Studio Plugin Brand Assets

Source artwork for the Xenon Roblox Studio plugin UI and toolbar icons (Atomic Orbital `X`, `#586EF8` / `Color3.fromRGB(88, 110, 248)`).

## Updating `src/App/Assets.json`

Upload these 5 transparent PNGs as **Image** assets in Roblox Creator Hub (or Roblox Studio Asset Manager), then replace the corresponding `rbxassetid://` entries under `"Xenon"` in [src/App/Assets.json](../../src/App/Assets.json):

| File | Dimensions | `Assets.json` Key | Purpose |
| --- | --- | --- | --- |
| `studio-banner-white.png` | `620x140` (pure `#FFFFFF`) | `Xenon.Banner` | Dock widget header (tinted via `Theme.Colors.Brand` at `155x35`) |
| `studio-logo.png` | `256x256` | `Xenon.Logo` | Studio toolbar icon (idle) |
| `studio-logo-ok.png` | `256x256` | `Xenon.LogoOk` | Studio toolbar icon (connected) |
| `studio-logo-warn.png` | `256x256` | `Xenon.LogoWarn` | Studio toolbar icon (warning / prompt / reload required) |
| `studio-logo-error.png` | `256x256` | `Xenon.LogoError` | Studio toolbar icon (error / disconnected) |

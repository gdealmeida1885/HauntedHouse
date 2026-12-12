# HauntedHouse

A Roblox game built with Luau and synced to Roblox Studio via [Rojo](https://rojo.space/).

## Project Structure

- `src/server/` — Server-authoritative scripts synced to `ServerScriptService.Server`
- `src/client/` — Client-side scripts synced to `StarterPlayer.StarterPlayerScripts.Client`
- `src/shared/` — Shared modules synced to `ReplicatedStorage.Shared`
- `default.project.json` — Rojo DataModel mapping
- `rokit.toml` — Toolchain version manifest (managed by Rokit)

## Getting Started

1. Install toolchain dependencies:
   ```bash
   rokit install
   ```
2. Install the Rojo plugin into Roblox Studio (one-time):
   ```bash
   rojo plugin install
   ```
3. Start the live sync server:
   ```bash
   rojo serve
   ```
4. Open Roblox Studio, go to the **Plugins** tab, click **Rojo**, and press **Connect**.

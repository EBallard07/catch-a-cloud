# Catch the Cloud

A cozy Roblox game where players catch friendly clouds with a net, bring them home,
and let their weather grow a sky garden.

**Current state: Phase 1 catch prototype.** Approved scope (7 Dec 2026): Phase 0 setup and
Phase 1 catch prototype, with decisions D1, D3, D11, D13 and D15. Everything else (garden,
saving, storm, shop, art) is not built and needs its own approval. See
`docs/DECISIONS.md` and the War Room Brief.

## What Phase 1 contains

- A gray-box floating island with a placeholder beacon, built from code.
- One cloud type (Sunny): one easy starter cloud in front of spawn, plus 6 roaming clouds.
- Two catch styles to compare (decision D15), switchable from the top of the screen:
  - **Ring (tap):** tap when the shrinking ring overlaps the gold band.
  - **Track (drag):** drag the net circle to keep it on the wobbling cloud for 2.5 s.
- Server-authoritative catching: the server checks range, timing, single-use challenges,
  cooldowns and plausibility of drag input before granting a cloud.
- A caught cloud follows the player. A session-only cloud count shows on the leaderboard.
  **Nothing is saved yet** (saving is Phase 2).
- Prototype telemetry: catch rates per style and time to first catch, printed to the server
  output every 2 minutes and at shutdown, and sent as Roblox AnalyticsService custom events.

## Setup on your Mac

1. Install [Rokit](https://github.com/rojo-rbx/rokit), then run `rokit install` in this folder.
   That installs Rojo, Selene, StyLua and Lune at the pinned versions.
2. Install the Rojo plugin in Roblox Studio: `rojo plugin install`.
3. Run `rojo serve` in this folder.
4. In Studio, open a new Baseplate, delete the default Baseplate part, open the Rojo plugin,
   and click **Connect**. The code syncs in live.
5. Press **Play**. For phone testing, use Studio's device emulator first, then publish to a
   **private** place you own and join it from your phone (publishing needs your approval, D14).

Alternative without live sync: `rojo build -o build/catch-the-cloud.rbxlx` and open the file in Studio.

## Checks

| Command | What it checks |
| --- | --- |
| `rojo build -o build/catch-the-cloud.rbxlx` | Project structure builds into a place file |
| `lune run tests/run` | Unit tests for the pure shared modules (catch scoring, cloud motion, RNG) |
| `lune run tests/syntax` | Every .luau file compiles |
| `stylua --check src tests` | Formatting |
| `selene src` | Lint (run `selene generate-roblox-std` once first) |

## Layout

```
src/shared/            ReplicatedStorage.Shared: pure rules and config used by both sides
  Config/              CloudTypes, CatchConfig (all tunable numbers live here)
  CatchMath.luau       Ring and Track scoring rules
  CloudPath.luau       Deterministic cloud drift from a seed
  Rng.luau             Deterministic random numbers
  Remotes.luau         Remote definitions (intent only, never results)
src/server/            ServerScriptService.Server
  Services/            WorldService, CloudService, CatchService, InventoryService, Telemetry
src/client/            StarterPlayerScripts.Client
  Controllers/         HudController, CloudVisualController, MinigameUI, CatchController
tests/                 Lune tests for pure modules
docs/                  Conventions, decisions, playtest guide
```

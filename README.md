# catch-a-cloud

A cozy Roblox game where players catch friendly clouds with a net, tow them home to a
floating sky island, and let them earn in cloud pens while they decorate, explore and trade.

**Current state:** every decision through D34 is built and merged (PRs #2 to #10). Robux
products, publishing and anything not in `docs/DECISIONS.md` as approved are not built or
switched on. Start with `docs/HANDOFF.md`, then the "Status at a glance" table in
`docs/DECISIONS.md`.

## What the game contains

- **Catching:** drag the net onto the wobbling cloud (Track). Every catch rolls one of seven
  rarity tiers; Golden and Rainbow variants are rarer still. The server checks range, timing,
  single-use challenges, cooldowns and drag plausibility before granting a cloud.
- **Home:** caught clouds float behind you on a rope and dock in your island's pens, which pay
  Sunbeams every second. Island levels open more pens and decor slots. Three of a cloud fuse
  into the next tier.
- **Sky:** home islands round the Grand Sky Plaza, five Sky Worlds on their own island maps,
  three playable islands, critter hunts, cloud pets, quests, Sun Drops and the hub storm boss.
- **Together:** gifts, plaza trades, island visits and soft stealing (borrow a cloud for a few
  minutes; pen lock, safe new islands and an opt-out setting).
- **Saving:** ProfileStore with session locking and schema versions (D5).
- **Developer tools:** unlocked only by a secret code kept in the place, never in this public
  repo (D28a; see `tools/DevCode.example.luau`).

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

The same checks run in GitHub Actions ("Checks") on every pull request and on `main`.

| Command | What it checks |
| --- | --- |
| `rojo build -o build/catch-the-cloud.rbxlx` | Project structure builds into a place file |
| `lune run tests/run` | Unit tests for the pure shared modules |
| `lune run tests/syntax` | Every .luau file compiles |
| `stylua --check src tests` | Formatting |
| `selene src` | Lint (run `selene generate-roblox-std` once first) |

## Layout

```
src/shared/            ReplicatedStorage.Shared: pure rules (Lune-tested) and config used by both sides
  Config/              Every tunable number, one file per system (CatchConfig, PenConfig, RarityConfig, ...)
  Remotes.luau         Remote definitions (intent only, never results)
src/server/            ServerScriptService.Server
  Services/            One service per system (DataService, CatchService, PenService, TowService, ...)
  Packages/            ProfileStore
src/client/            StarterPlayerScripts.Client
  Controllers/         HUD, minigame, pens, towing, shop, trades and the other screens
tests/                 Lune tests for pure modules
docs/                  Handoff, decisions, conventions, playtest guide, art intake
PLAN.md                The plan, slice by slice
```

# Phase 2 Plan: Core Loop

Status: **draft.** Phase 2 is approved to start ("Start Phase 2"). Under Emile's working rules,
no Phase 2 code is written until he OKs this plan, and nothing that depends on D9, D16 or D17 is
built until he chooses them.
Branch: `phase2` (based on `phase1-cleanup`, PR #1).
Reviewed by Codex (adversarial, read-only) on 2026-12-07; valid findings are folded in below.

## 1. Goal and approved basis

Make the loop playable end to end: **catch a cloud, bring it home, its weather grows plants,
harvest for currency, spend on upgrades, and keep everything after leaving.**

| Basis | Status |
| --- | --- |
| Phase 2 started | Approved ("Start Phase 2") |
| D2 audience: all ages, core 9 to 14 | Approved |
| D4 currencies: one soft currency + cloud fluff, no premium currency | Approved |
| D5 saving: ProfileStore, session locking, versioned data, 2 h offline cap | Approved |
| D13 dependencies: ProfileStore, Rojo, Lune harness, no third-party services | Approved |

Gate to pass (from the brief): the loop is playable end to end; data survives a rejoin, a server
hop, a forced shutdown and a schema migration.

## 2. Decisions this plan still needs (blocking)

These are major decisions under the approval rule. The parts of the build that depend on them
wait until Emile chooses.

| ID | Decision | Blocks |
| --- | --- | --- |
| D9 | Where each player's garden lives when several players share a server | World layout, plots, saving layout |
| D16 | Garden loop: how cloud weather turns into growth and rewards | GardenService, plant data, economy numbers |
| D17 | Progression: what upgrades exist and what gates what | UpgradeService, economy numbers |

Options and recommendations are in the War Room message, not repeated here. This plan assumes
the recommendations (D9 A: a small personal home island per player around a shared cloud sky;
D16 A: weather-matched plots; D17 A: a short upgrade list, no levels) and marks what changes if
Emile picks differently.

## 3. Separate approvals needed (not covered by plan approval)

1. **Download ProfileStore 1.0.3** (`ProfileStore.luau`, 64,654 bytes, Apache-2.0) from
   github.com/MadStudioRoblox/ProfileStore into `src/server/Packages/`, with its LICENSE.
   Pinned by file hash in this plan's commit.
2. **Studio API access** (Game Settings > Security > "Enable Studio Access to API Services").
   Needed to test real saving in Studio. Without it, ProfileStore runs in mock mode and nothing
   persists between play sessions. With it, Studio writes to the game's real DataStore keys.
   Recommendation: develop in mock mode; turn API access on only for the gate tests.
3. **Server hop test** needs two live servers, which means a published private test place.
   Publishing is D14 and needs its own yes at gate time.

## 4. Player loop (assuming D9 A, D16 A, D17 A)

1. Spawn on your own home island. One easy starter cloud waits nearby (Phase 1 behavior kept).
2. Catch clouds in the shared sky around the islands. Sunny clouds drift close; Rainy further
   out; Windy furthest and fastest. All three are catchable from the start; better nets make the
   harder ones easier, never possible-only-if-upgraded (no hard walls).
3. A caught cloud joins your collection (saved). Each catch also gives a little cloud fluff
   (more for harder types). Anti-farm rules: the starter cloud gives fluff only on the first
   catch; the same cloud pays fluff at most once per `FluffRecatchSeconds` (for example 120 s);
   the intended rate is set in config (target to confirm in playtests, for example about 60
   fluff per hour of active play). If the collection is full (cap 200), the catch is converted
   to bonus fluff and nothing already owned is ever removed.
4. At home, plant a seed in a plot and assign a cloud to it. A plot grows only while it has a
   cloud of the weather its plant needs (Sunny, Rainy or Windy).
5. Growth runs on real time, including while you are away, capped at 2 hours offline (D5).
6. Harvest a grown plant for soft currency (working name: Sunbeams). Seeds cost a little
   currency; the first seeds are free so a new player can't get stuck.
7. Spend Sunbeams and fluff on upgrades: unlock more plots (start 3, up to 6), better net,
   faster growth. Every upgrade is reachable by playing.

Names, prices and timings below are placeholders in config, tuned during playtests.

## 5. Data model (schema version 1)

Profile key: `Player_<UserId>`. Stored with ProfileStore; template reconciled on load.

```
{
  version = 1,
  currency = 0,              -- Sunbeams, integer >= 0
  fluff = 0,                 -- cloud fluff, integer >= 0
  clouds = { [uid] = { type = "Sunny", caughtAt = os.time() } },
  nextCloudUid = 1,
  plots = { [1..6] = { unlocked, seed?, plantedAt?, growth (0..1), cloudUid? } },
  upgrades = { net = 0, plots = 0, growth = 0 },
  lastSeen = os.time(),      -- for capped offline growth
  stats = { catches = { Sunny = 0, Rainy = 0, Windy = 0 }, harvests = 0 },
  purchases = {},            -- reserved for Phase 6 receipt records (PurchaseId history)
}
```

- `version` + an ordered list of migration functions in `DataSchema`. Each migration is pure
  and unit tested. Unknown future versions are not downgraded: the player is kicked with a
  friendly message rather than risk losing data.
- **Migrations run on a deep copy.** The copy is migrated, then fully validated, and only then
  assigned to `Profile.Data` and reconciled. If a migration errors or validation fails, the
  original `Profile.Data` is never touched, the player is kicked with a friendly message, and the
  failure is logged. Every failure path has a test.
- Collection cap of 200 clouds bounds profile size. At the cap a catch becomes bonus fluff;
  owned clouds are never auto-removed, so plot assignments can't be invalidated.

### Save lifecycle (single owner)

`DataService` is the only code that touches a profile. Other services change data only through
`DataService.update(player, fn)`, which runs `fn` only if the session is active and returns
false otherwise. That keeps writes from racing a session end.

| Moment | What happens |
| --- | --- |
| Join | `StartSessionAsync` with `Cancel` (player left). Nil means kick; never play on a blank profile |
| Load | Migrate a copy, validate, assign, reconcile, then apply offline growth from `lastSeen` |
| While playing | `lastSeen` stamped in `Profile.OnSave`, right before every save (auto-save every 300 s and the final save), so it always matches what was actually saved; a crash loses at most one auto-save period of offline time |
| Leave | `lastSeen = os.time()`, then `EndSession()`; ProfileStore saves |
| `OnSessionEnd` while still in server | Mark inactive (all writes refused), then kick |
| Server close | `BindToClose` ends every session and waits (bounded) until each `OnSessionEnd` fires |
| DataStore trouble (`IsCriticalState`) | Play continues; changes stay in the active session and ProfileStore keeps retrying; a gentle notice shows. If the session itself ends, writes stop and the player is kicked |

`lastSeen` is only ever written by the server. On load it is validated: missing, malformed or
in the future means no offline growth; the gap is clamped to 0..2 h. Exact API names are checked
against the vendored ProfileStore 1.0.3 source before coding.

## 6. Files

New, pure (no Roblox globals, Lune tested):

| File | Purpose |
| --- | --- |
| `src/shared/Garden.luau` | Growth math: growth rate by weather match and upgrades, offline growth with the 2 h cap, clamps |
| `src/shared/DataSchema.luau` | Template, validation, migrations |
| `src/shared/RateLimiter.luau` | Token bucket per player and remote, clock passed in |
| `src/shared/Economy.luau` | Price and reward lookups, upgrade cost curve, safe integer math |
| `src/shared/Config/PlantTypes.luau` | Plants: needed weather, grow time, harvest reward |
| `src/shared/Config/EconomyConfig.luau` | All prices, rewards, caps |
| `src/shared/Config/UpgradeConfig.luau` | Upgrade tiers and effects |

New, Roblox side:

| File | Purpose |
| --- | --- |
| `src/server/Packages/ProfileStore.luau` | Vendored dependency (approval 3.1) |
| `src/server/Services/DataService.luau` | Session start/end, kick on failure or session loss, mock in Studio, change notifications to client |
| `src/server/Services/GardenService.luau` | Plant, assign cloud, harvest; growth ticks |
| `src/server/Services/EconomyService.luau` | The only code that changes currency and fluff |
| `src/server/Services/UpgradeService.luau` | Buy upgrades |
| `src/client/Controllers/GardenController.luau` | Plot prompts and garden UI |
| `src/client/Controllers/UpgradeUI.luau` | Upgrade panel (opened by the player, never auto-opened) |

Changed:

| File | Change |
| --- | --- |
| `InventoryService` | Becomes a thin view over the saved profile |
| `CatchService` | Grants into the profile, gives fluff, net upgrade affects windows |
| `CloudService` | Spawns all three types at their distances |
| `CloudTypes` | Rainy and Windy enabled |
| `WorldService` | Builds home islands per D9 and assigns one per player |
| `Remotes` | New intent remotes (section 7) |
| `HudController` | Currency and fluff display |
| `Telemetry` | Economy events (AnalyticsService economy events, verify API first), save failures |
| `default.project.json` | Packages folder |
| `tests/` | New specs for the pure modules |

## 7. Remotes (intent only, all validated and rate limited)

| Remote | Args | Server checks |
| --- | --- | --- |
| `PlantSeed` | plotIndex, plantId | profile active, plot owned and unlocked and empty, plant exists, can afford |
| `AssignCloud` | plotIndex, cloudUid or nil | cloud owned, not assigned elsewhere, player near own island |
| `Harvest` | plotIndex | growth >= 1, then reward, clear plot |
| `BuyUpgrade` | upgradeId | exists, next tier exists, can afford |
| `DataChanged` | (server to client) | sends a trimmed view of the profile, never trusted back |

Existing catch remotes keep their Phase 1 checks. A shared `RateLimiter` applies per player per
remote (for example 5 calls per second, burst 10); excess calls are dropped and counted in
Telemetry.

## 8. Data flow

```
Player joins
  -> DataService:StartSessionAsync("Player_<id>", Cancel = player left)
  -> nil? kick with "Couldn't load your data, please rejoin"
  -> migrate + reconcile -> apply capped offline growth (now - lastSeen, max 2 h)
  -> WorldService assigns home island -> client gets DataChanged
Catch success (CatchService) -> EconomyService.addCloud + addFluff -> DataChanged
Plant / Assign / Harvest / Upgrade remote -> RateLimiter -> service validates -> EconomyService -> DataChanged
Growth tick (server, every few seconds) -> Garden math on each active plot
Player leaves / server closes -> lastSeen = os.time() -> EndSession (ProfileStore saves)
Session lost elsewhere (OnSessionEnd while player present) -> kick
```

## 9. Edge cases

- Profile fails to load, or another server holds the lock: kick with a friendly message; never
  play on an unsaved blank profile.
- Session ends while the player is still in the server (stolen or lost): stop all writes, kick.
- Writes after `IsActive()` is false: every service checks before changing data.
- Clock: only server `os.time()`; a negative or huge offline gap counts as 0 or the 2 h cap.
- Leaving mid-catch or mid-harvest: challenge dropped; harvest is atomic on the server.
- Same cloud assigned to two plots, deleted cloud still assigned: validated on assign and on load.
- NaN, negative or non-integer currency: Economy rejects and logs; values clamped on load.
- Remote spam: rate limited; repeated abuse logged, not kicked (cozy game, keep it simple).
- Server shutdown with many players: BindToClose lets ProfileStore finish saving.
- DataStore outage (`ProfileStore.IsCriticalState`): show a gentle "saving is slow" notice; play
  continues, ProfileStore retries.
- Studio: mock mode unless API access is on; a clear Output line says which mode is active.

## 10. How to test

Automated (Lune, every change): growth math and offline cap, migrations (v0 to v1, unknown future
version), rate limiter, economy math and validation, plus all Phase 1 tests.
Checks every change: `lune run tests/run`, `lune run tests/syntax`, `stylua --check src tests`,
`selene src`, `rojo build`, then a Studio playtest via MCP.

Gate tests run against a **separate test DataStore name** (for example `PlayerData_Test`)
selected automatically in Studio, so tests can never overwrite real player saves.

| Gate item | How |
| --- | --- |
| Loop end to end | Studio playtest: catch all three types, plant, assign, grow, harvest, upgrade |
| Rejoin | Studio with API access on (approval 3.2): play, stop, play again, data intact |
| Graceful shutdown | Studio stop and `game:Shutdown()` mid-session, then rejoin: nothing lost |
| Abrupt termination | Can't be faked in Studio. Covered by ProfileStore's periodic auto-save and lock expiry; tested in the private place by shutting servers down from the Creator Dashboard; the documented worst case is losing changes since the last auto-save |
| Schema migration | Unit tests for every path including failures, plus: save a real v1 profile to the test store, add a test v2 migration, rejoin, verify, rejoin again |
| Session lock and server hop | Two live servers in a private published place (approval 3.3, D14): join A, hop to B, verify B waits for A's lock and gets the latest data |
| Farming limits | Repeated starter and same-cloud catches pay fluff only within the limits |
| Collection cap | Catch at 200 clouds: converts to fluff, no owned cloud or plot assignment changes |

## 11. Milestones (each ends with checks, a Studio playtest and a commit)

1. **Data foundation:** ProfileStore, DataService, DataSchema, migrations, RateLimiter, tests.
2. **Three cloud types:** Rainy and Windy enabled, distances, catch tuning, fluff.
3. **Home and garden:** home islands (D9), plots, plant, assign, growth, harvest (D16).
4. **Economy and upgrades:** currency UI, upgrades (D17), economy telemetry.
5. **Gate pass:** gate tests, tuning, playtest guide update, PR for review.

## 12. Out of scope for Phase 2

Storm event and rewards (Phase 3), decorating, final art, sound, tutorial (Phase 4), any Robux
products or shop (Phase 6), trading, gifting, friend visits, leaderboards, daily quests.

## 13. D12 asset conversion (approved by Emile 2026-12-07, snapshot option A)

Emile's direction: clouds, islands and every other visible element are real models, built in
Roblox Studio ("make sure to build using actual models in roblox studio"), with Blender pieces
added later. Scripts clone and place models; they no longer build parts.

**Where the models live.** `ServerStorage/Assets` in the place, in folders `Islands`, `Clouds`,
`Plants`. This folder is deliberately *not* in `default.project.json`, so `rojo serve` never
overwrites or deletes work done in Studio.

**How they are built.** Ciel builds the first kit in Studio through the Studio MCP: real Model
instances made of parts, which Emile can open, move, recolor and replace by hand. Blender meshes
replace parts piece by piece later; installing Blender and each asset upload need their own yes.

**Repo copy (Studio to repo, one way).** A second project file, `assets.project.json`, maps only
`ServerStorage/Assets` to `assets/`. A snapshot is: the place saved to a local file in a
gitignored `build/` folder, then `rojo syncback --input build/place.rbxl assets.project.json`,
then commit. Open question for Emile, how the local file is made:
- A: Emile uses File > Save to File As into `build/` before each snapshot (place stays cloud-saved).
- B: Studio works from that local file, so Ciel's saves write it and snapshots need no clicks
  (cloud saves then happen only when Emile chooses).
- C: no repo copy; Roblox place version history is the only backup.

**Template contracts** (the names scripts rely on; checked at server start):

| Template | Must contain |
| --- | --- |
| `Islands/Shared` | PrimaryPart at the top-surface centre, a `SpawnLocation` named `Spawn`, Attachment `StarterCloud` |
| `Islands/Home` | PrimaryPart `Top` at the top-surface centre, facing -Z toward the shared island; Part `SpawnPad`; `Sign` with a TextLabel named `OwnerLabel`; Folder `Plots` with BaseParts `Plot_1` to `Plot_6`; Attachment `StarterCloud` |
| `Clouds/Sunny`, `Rainy`, `Windy` | PrimaryPart; any parts and lights (CloudVisualController only needs a Model of BaseParts) |
| `Plants/SunMelon`, `RainLily`, `BreezeBerry` | PrimaryPart at the base; scaled by growth with `Model:ScaleTo` |

The invisible fall reset plane stays in code (gameplay safety, not art). Lighting stays in the
Rojo project.

**Code changes.** New `src/server/Assets.luau`: `get(path)` returns a clone or warns with the
exact missing name; `check()` runs every contract once at start and prints one line per problem.
WorldService, CloudService and GardenService clone templates and keep only placement,
attributes, streaming settings and labels. The part-building code is removed.

**Edge cases.** A missing or renamed template: islands are required (server logs the broken
contract and stops building the world, so the problem is obvious); a missing cloud or plant
template skips that element with a warning. Streaming settings (Atomic, PersistentPerPlayer)
are set by code on each clone. `Model:ScaleTo` and syncback output are checked against the
docs and a dry run before use.

**How to test.** Existing Lune tests stay green. After the first snapshot, a Lune test reads
`assets/` with `@lune/roblox` and checks every contract. Studio playtest: screenshots before
and after, catch all three types, plant, grow and harvest on a cloned home island.

**Order.** 1) Build the kit in Studio, matching today's layout. 2) Switch the scripts to
templates. 3) First snapshot and contract test. 4) Blender pieces later, each with its own yes.

**Codex review (2026-12-07), folded in:**
- Contracts match the code exactly: `Spawn` stays a real `SpawnLocation` (inside the shared island
  clone, which sits in Workspace); `Plot_1` to `Plot_6` stay BaseParts because prompts and
  visuals attach to them; the sign's label is found by the name `OwnerLabel`.
- Streaming: cloud clones are set to `Atomic`; CloudVisualController is checked for clouds that
  stream out and back in. Home discovery already retries as homes stream in (milestone 3).
- Asset safety: before every syncback, save a versioned copy of the place; the asset tree is
  never in the served project; the first syncback is a `--dry-run` and its files are checked.
- Plants: pivot at the base, scale set absolutely from growth each redraw (never incremental).

## 14. D18 edit-mode world (approved by Emile 2026-12-07, plan awaiting OK)

Emile's direction: "I want everything to be in edit mode so I can specifically edit things myself
if needed". What you see in Edit mode is what plays. Code stops placing islands and only finds,
checks and assigns them.

**Place layout (Edit mode).**

```
Workspace
  World (Folder)
    Shared      Model, the shared island, pivot at the top-surface centre
    Homes (Folder)
      Home_1 .. Home_8   Models, one per player slot
    FallReset   Part, transparent, CanCollide off, Anchored (now visible in Explorer and resizable)
  Templates (Folder)    a display shelf about 160 studs past the home ring
    Clouds/Sunny, Rainy, Windy
    Plants/SunMelon, RainLily, BreezeBerry
ServerStorage
  (Assets folder removed once empty: every model in it is moved, none deleted)
```

`default.project.json` has no Workspace node, so `rojo serve` never touches any of this.

**Building it (one time, Ciel through the Studio MCP, Edit mode, one undo waypoint).**
1. Move `ServerStorage/Assets/Islands/Shared` to `World/Shared` at today's spot (0, 50, 0).
2. Move `Islands/Home` to `World/Homes/Home_1` at ring slot 1, then copy it to Home_2 to Home_8
   with today's ring math (radius 84, 2.05 above the shared surface, -Z toward the centre).
3. Make `World/FallReset` with today's size and position.
4. Move the cloud and plant models onto the `Templates` shelf in a labelled row.
5. Check: every placed CFrame matches what the runtime build produced (compared numerically),
   and an Edit-mode screenshot shows the full world.

**Code changes.**
- `AssetContracts.luau`: two lists. `world` (Shared needs `Spawn`; each home needs `SpawnPad`,
  `Plots/Plot_1` to `Plot_6`, a TextLabel `OwnerLabel`, a PrimaryPart; `FallReset` is a BasePart)
  and `templates` (the 3 clouds and 3 plants).
- `Assets.luau`: `init()` is called by `src/server/init.server.luau` before any service `init()`, and moves `Workspace/Templates` into
  ServerStorage before any player joins; `clone(path)` reads from there (paths stay
  `Clouds/Sunny` etc., so CloudService and GardenService do not change). `check()` covers the
  placed world and the templates.
- `WorldService.luau`: no cloning. It reads `World/Shared` (IslandCenter is its pivot, so moving
  the island moves the cloud zone with it) and every `World/Homes/Home_N` in index order. For
  each home: `center` = PrimaryPart top, `front` = flat direction from the home to the shared
  island (computed, so a home Emile rotates still works), `spawn` = SpawnPad. Streaming modes,
  attributes and the owner sign stay set by code. `FallReset` is used from the place; if it is
  missing, code makes the old one and warns (fall safety never depends on art).
- Client code is unchanged: it already looks for `World/Homes` and `Clouds`.
- `GardenConfig.HomeCount` becomes the expected count: a mismatch with the placed homes warns, and
  the game uses the homes that are really there.

**Home_1 copy helper.** `tools/CopyHome.luau`, a snippet for Studio's command bar (no plugin
install). It copies Home_1 onto Home_2 to Home_N, keeping each target's pivot and name, inside one
ChangeHistoryService waypoint so Ctrl+Z undoes it. It replaces the target homes, so Ciel runs it
only when Emile asks.

**Repo snapshot.** `assets.project.json` maps `Workspace/World` to `assets/World` and
`Workspace/Templates` to `assets/Templates`; the old `assets/Islands`, `Clouds`, `Plants` files
are replaced. Same snapshot route as before (Download a Copy, or the Luau export), with a
`--dry-run` first to confirm syncback ignores the rest of Workspace.

**Tests.** `tests/Assets.spec.luau` reads the new snapshot: each contract holds, there are
`HomeCount` homes, and each model's pivot sits where scripts expect it relative to the model
(islands at the top-surface centre, clouds at the body centre, plants at the base), since
templates on the shelf are no longer at the origin. These rules are checked against the current
models before the test is committed.

**Edge cases.**
- A deleted or broken home: startup check names it, that home is skipped, players still get
  the others.
- Templates replicating: the shelf moves out of Workspace in the first line of server start,
  before players can join. Tested by joining a playtest and checking the client has no
  `Templates` folder.
- Emile edits Home_1 only: homes differ until he runs the copy helper; not an error.
- Unsaved Studio work: the placed world lives only in the place. It is lost if Studio closes
  without saving, so Ciel asks Emile to save (or for a yes to save it) once it is built.

**How to test.** Lune tests, syntax, StyLua, Selene, `rojo build`, then a Studio playtest: Edit
mode shows the full world; Play gives 8 homes, the player owns Home_1, catch all three types,
plant, grow, harvest; client has no `Templates`; fall reset respawns. Then move one home in Edit
mode and confirm the game follows it, and undo.

**Size.** About 34 files change in one commit, most of them the snapshot (10 new world files, 6
moved templates, 8 old snapshot files removed) plus about 6 code and 4 doc and test files. This
passes the 20-file line, so it needs Emile's yes along with this plan.

**Not covered:** deleting the stray "Hello world" scripts or the default SpawnLocation, saving
the place to Roblox, and any plugin install. Each needs its own yes.

**Codex review (2026-12-07), folded in:**
- Startup order: `Assets` is a module, not a service, so the bootstrap calls `Assets.init()`
  explicitly before the service loop. Without that, WorldService could look for templates before
  they move.
- Template replication: with StreamingEnabled on, a client could receive the shelf before the
  move. Accepted: the templates are the same cloud and plant models every client already
  receives in play, so nothing is exposed; the move happens before any service starts, and the
  playtest checks the client has no `Templates`. If a template ever holds something private, it
  goes back to ServerStorage.
- Geometry contracts, not only names: the startup check and the Lune test also check that the
  Shared island's and each home's pivot sit on its PrimaryPart's top-surface centre (within 0.5
  studs), and that each home's SpawnPad and plots sit inside that home's bounding box. The Studio
  test moves *and rotates* a home and confirms spawn, plots and the starter cloud follow.
- Placed homes are saved with `ModelStreamingMode = Atomic` in the place, so they stream in whole
  even before code runs. The client already finds a home that streams in later
  (`GardenController` watches `ChildAdded` and `OwnerUserId` changes); Codex's concern there does
  not apply.
- More tests: `FallReset` exists and is a BasePart; homes are exactly `Home_1` to `Home_N` with
  no gaps or duplicates and N = `HomeCount`. The syncback dry run must list only files under
  `assets/World` and `assets/Templates`; if it would touch anything else in Workspace (Terrain,
  SpawnLocation, stray scripts), stop and report.
- Not taken: keeping templates in ServerStorage and only displaying copies. It goes against
  Emile's direction to edit everything in place.

## 15. D20 Sunny in Blender (approved by Emile 2026-12-07 as D20; this plan needs its own OK)

**Goal.** Swap Sunny's visible parts for one Blender mesh without changing a line of the
cloud contract, as a one evening pipeline test. Each step is written into the reusable guide as
it happens. If the evening runs out, stop: Phase 1 playtests run on the Part version.

**What Sunny is today (read from `assets/Templates/Clouds/Sunny.rbxm`).** 11 anchored Ball
parts, none collide. `Body` (6 stud ball, cream, SmoothPlastic) is the PrimaryPart and pivot, and
holds a PointLight. Five puffs (3.6 to 4.4 studs), two dark eyes and two blush dots (Transparency
0.3) facing -Z, and a 2.4 stud Neon `Sun` up and to the right. About 11 by 8 by 7 studs overall.

**What the code needs (checked).** `CloudVisualController` moves the whole model with `PivotTo`,
hides it with `LocalTransparencyModifier` on every BasePart, and shrinks the follower copy with
`Model:ScaleTo(0.5)`. `CatchController` raycasts into `Workspace/Clouds` and walks up to the Model
for `CloudId`. Nothing reads child parts by name.

**New template layout (same contract: Model `Sunny`, PrimaryPart `Body`, centre pivot).**
- `Body` stays the PrimaryPart, set to Transparency 1. It keeps the PointLight and stays
  raycastable, so it doubles as a generous tap target. Pivot and the Rojo PrimaryPart reference
  do not move.
- `PartArt` (Folder): today's puffs, eyes, blush and Sun, unchanged.
- `MeshArt` (Folder): one MeshPart `CloudMesh` (body, puffs, eyes and blush in one mesh, vertex
  colors) plus the Neon `Sun` kept as a Part, since one MeshPart has one material and Neon is
  the glow. All anchored, CanCollide and CanTouch off, CollisionFidelity Box.
- A small config value, `CloudArt = "Mesh"` or `"Parts"`, picks which folder each cloned cloud
  keeps; the other folder is removed on clone. That is the switch back and the hook for an A/B
  test later. A missing folder falls back to the other with one warning.
- Rainy and Windy are untouched (no `PartArt`/`MeshArt` folders means keep everything).

**Blender build (through the blender-lab connector, all reproducible).**
- `art/blender/build_sunny.py`: builds the body from the same puff layout (spheres merged with
  a voxel remesh, then decimated to a chunky low poly look, target under 3,000 triangles), adds
  eyes and blush, paints vertex colors with today's Color3 values, origin at the Body centre,
  transforms applied. 1 Blender unit = 1 stud.
- Viewport screenshot checks against the Part version side by side.
- Emile does the shape pass (appeal is where scripted models are weakest).
- Export `art/export/Sunny.fbx`: forward -Z, up Y, selected objects only, no lights or cameras.
- Saved as `art/blender/Sunny.blend`.

**Into Roblox (Route A). Gate: needs Emile's separate yes, and the upload owner decided.**
Importing with Studio's 3D Importer uploads the mesh to Roblox as an asset owned by whoever
imports it, even into a scratch place. So before step 1 Emile picks the owner (his account or a
group) and says yes to that one upload.
1. Emile imports `Sunny.fbx` into a scratch place, scale unit Stud.
2. Check and write down: size next to a default character, upright, facing -Z, vertex colors
   intact, triangle count, where the importer put the mesh origin (it may recentre on the
   bounding box; if so, record the offset).
3. Into the game place: the MeshPart goes into `Templates/Clouds/Sunny/MeshArt` at the recorded
   offset from `Body`; the other parts move into `PartArt`; `Body` goes invisible.
4. The asset ID goes in `art/ASSETS.md` (asset, ID, owner, date, source file).

**Code changes (small).** `Assets.get` (or `CloudService` on clone) keeps one art folder by
`CloudArt`. A test checks the choice and the fallback. No contract changes.

**Edge cases.**
- Moderation not finished, or the mesh fails to load: set `CloudArt = "Parts"`.
- Importer origin offset: measured in step 2 and fixed in the template, not in code.
- ScaleTo on a MeshPart: covered by the follower check in the playtest.

**How to test.**
- `lune run tests/run`, `tests/syntax`, `stylua --check`, `selene src`, `rojo build`.
- Studio playtest: catch Sunny by tap and by button; it hides, then reappears; the follower is
  half size and follows; Rainy and Windy are unchanged; `CloudArt = "Parts"` brings the old look
  back.
- Device emulator on a phone profile, to check frame time.
- A real low end phone in the Phase 1 playtests.
- Snapshot after (Download a Copy into `build/`, syncback), so the repo matches the place.

**Files.** About 8: PLAN.md, DECISIONS.md, `art/blender/build_sunny.py`, `art/blender/Sunny.blend`,
`art/export/Sunny.fbx`, `art/ASSETS.md`, the config and the clone code, one test, plus the Sunny
snapshot. The guide lives outside the repo, in `~/CIEL/Claude/Resources/blender-to-roblox/`.

**Not covered:** the upload itself and choosing its owner (asked at the gate), Open Cloud keys,
saving the place to Roblox, pushing `phase2`, and any second model.

## 16. D21 young-audience slice 1 (approved by Emile 2026-12-07 as D21; this plan needs its own OK)

**Goal.** A fresh player on a phone catches their first cloud within 10 s of spawning, and
nothing in the first minute is harsh or confusing. No new assets, no uploads. Emile's own step,
outside this plan: the Content Ratings Questionnaire.

**Checked in the code before planning.**
- Telemetry already starts the first-catch clock at the player's first character spawn
  (`CharacterAdded:Once` in `Telemetry.start`), not at join as Ciel said in the War Room. So
  "spawn to first catch" is already measured and logged (`FirstCatchSeconds`). D21 item 6
  needs no code: the plan only adds a line to the playtest guide that the number is from spawn.
- Each home has its own starter cloud (Sunny, `IsStarter` attribute, 16 studs in front of the
  pad, facing the shared island). The player spawns on the shared island, then `sendHome`
  pivots them to their pad.
- The home tree is small (leaves 3 to 4.4 studs) and 11 studs to the side of the pad; nothing
  sits behind the pad where the camera is. The canopy seen at spawn is probably the shared
  island tree (leaves 7.2 studs, 21 studs behind the shared spawn) in the first frames, or the
  camera keeping its old angle after the teleport home. Not yet proven; step F starts by
  reproducing it.
- The Ring/Track choice only picks which minigame the client asks for; the server accepts only
  the two valid styles. Hiding the switch is a UI change.

**Open question for Emile (affects D15).** The Phase 1 playtest is meant to compare Ring and
Track, but with the switch hidden, testers can't choose. Options:
- A (recommended): each new player gets a style by join order (odd Ring, even Track), logged by
  Telemetry as today. Fair split, nothing for kids to fiddle with.
- B: everyone plays Ring; Emile switches a tester's device to Track by hand (owner account only).

**Changes, in build order.**
1. **A. Hide the switch.** New `src/shared/DevAccess.luau`: `canUseDevTools(isStudio, userId,
   creatorType, creatorId)`, true in Studio or for the place owner. `HudController` builds the
   StyleBar only when it is true. The style comes from the answer to the open question.
2. **F. Spawn camera.** First reproduce it: playtest in the phone emulator with a fresh
   character and capture the first 3 s. Then fix the cause found. Most likely fix: a client
   step in a new `SpawnCamera` part of `CatchController` that, once the character lands on the
   home pad, sets the camera once behind the player facing the starter cloud (`home.front`),
   12 studs back and 5 up. If the shared tree is the cause, move that tree in Studio (an edit to
   the placed world, then snapshot `assets/World`). Check on the phone emulator.
3. **D. Guide to the starter cloud.** New `src/client/Controllers/GuideController.luau`: after
   spawn and until the first catch, a soft Beam (no texture, sun colour, gentle curve, faces
   the camera) from the player's root to the nearest `IsStarter` cloud's `Body`, plus the hint
   "Tap the smiling cloud!". Both go away on the first catch, and the beam hides when the
   player is already in range. The pure pick (nearest starter to a position) lives in
   `src/shared/Guide.luau` so Lune can test it.
4. **B. Simple fall reset.** `WorldService`: the FallReset plane no longer kills. Touching it,
   or the root dropping below the plane height plus 5 (checked every 0.25 s, in case a fast fall
   skips `Touched`), calls `WorldService.returnHome(player)`: zero the velocity, pivot to the
   home pad (or the shared spawn if there is no home), at most once a second per player. The
   client owns its character's physics, so the server also fires a new `FellHome` RemoteEvent;
   the client fades to white over 0.25 s, pivots its own character to the same spot, resets the
   camera as in step 2, and fades back in. `CatchService.cancel(player)` drops any open
   challenge (Telemetry reason `fell`), and `MinigameUI.cancel()` closes the minigame. Fallback
   if this slips: `Players.RespawnTime = 0.5` and keep the old kill.
5. **Bigger CATCH and prompt text.** CATCH button 120 to 140 px, text 28 to 34; hint line 30
   to 40 px high with shorter words ("Tap the cloud!", "Walk closer!"). Check in the phone
   emulator that the button clears the jump button, thumbstick and notch.
6. **Spawn timer.** No code (see above); one line in the playtest guide.
7. **Gate tests** (Lune, pure modules): `DevAccess` (Studio yes, owner yes, others no, group
   places), `Guide.pickStarter` (nearest, none, ignores non-starters), and the fall check
   (`FallCheck.isBelow` and the once-a-second limit). Physics and UI are proven by the Studio
   playtest below, since Lune can't run them.

**Files.** New: `src/shared/DevAccess.luau`, `src/shared/Guide.luau`,
`src/shared/FallCheck.luau`, `src/client/Controllers/GuideController.luau`, three spec files.
Changed: `HudController`, `CatchController`, `MinigameUI`, `WorldService`, `CatchService`,
`Remotes` (adds `FellHome`), `src/client/init.client.luau` (adds GuideController),
`tests/run.luau`, maybe `assets/World` (only if the shared tree moves). About 15 files.

**Edge cases.** Falling during a minigame (challenge cancelled, UI closed, no reward). Falling
from the shared island (goes home, not back to the shared island). No free home (goes to the
shared spawn). Two FallReset touches in one fall (once a second). Falling right after the first
catch (beam stays gone). Starter cloud caught by someone else (catches are per player, so the
beam stays until this player catches). Reset from the Roblox menu still kills and respawns
normally. The respawn-under-the-island bug: its exact repro is rerun.

**How to test.**
1. `lune run tests/run`, `lune run tests/syntax`, `stylua --check src tests tools`, `selene src`,
   `rojo build`.
2. Studio playtest through the MCP, phone emulator: fresh player; screenshot of the first frame
   (no leaves, starter cloud and beam visible); catch it; `FirstCatchSeconds` under 10 in the
   output; the beam and hint gone after.
3. Walk off the home island and off the shared island: no death, fade, back on the pad, camera
   behind the player. Fall during a Ring minigame: it closes and nothing is granted.
4. Non-owner view (Studio test server with two players): no Ring/Track switch.
5. 8 respawns from the menu reset: all on the home pad (the earlier bug stays fixed).

**Not covered by this plan (each needs its own yes).** Saving the place to Roblox, pushing,
any audio or image upload, the questionnaire.

## 17. D22 make the world more interesting (Emile 2026-12-07: "do not wait for me to answer each decision I will approve the final product or make changes then")

**What was wrong (looked in Studio first).** The shared island is one flat green disc with a
few trees and flower dots. Below and around the islands is plain grey haze, so the "sky world"
reads as a grey void. Lighting is near default (grey ambient, no colour grading). Clouds glide
but don't bob, sparkle or react, and a catch has no burst, only a text line.

**Ciel's calls (presentation only; no rule, reward, price or save changes).**
1. **Sky and light** (`default.project.json`, Rojo keeps it in the repo): warmer afternoon,
   soft pastel ambient, pink and blue haze instead of grey, gentle colour grading, softer bloom.
2. **Cloud sea and far islands** (new client `AmbienceController`): a ring of big soft cloud
   puffs below the islands (players fall through it before the fade home), a few small floating
   islands far out that bob slowly, built-in Terrain clouds overhead, and slow drifting sparkles
   over the shared island. All client-side, non-colliding, not clickable, no physics.
3. **Living clouds** (`CloudVisualController`): catchable clouds bob gently and give off a few
   sparkles in their accent colour.
4. **Catch celebration** (new client `EffectsController`, from the existing `CatchFeed`): a
   burst of confetti in the cloud's colours where it was caught (smaller for other players'
   catches), and for your own catch a "+N fluff" that floats up and fades.
5. **Island decoration** (new Edit-mode tool `tools/DecorateIsland.luau`, layout from the pure
   module `src/shared/SkyLayout.luau`): bushes, rocks, mushrooms, flower patches, lighter and
   darker meadow patches and a small pond, kept away from the spawn, the beacon, the trees and
   the walk toward each home. Seeded, so rerunning gives the same island; it replaces only its
   own folder `World/Shared/Decor/Extra`.

**Limits.** Built-in textures only (no uploads). Kids audience: no flashing, slow motion only.
Phones: about 250 new decor parts, about 150 sea and far-island parts on the client, particle
rates kept low.

**Tests.** Lune: `SkyLayout` is deterministic, stays on the island, keeps clear of the spawn,
beacon, paths and trees, and places rings inside their band. Studio: phone-emulator playtest
with screenshots of the spawn view, the island, a catch burst and a fall through the cloud sea;
the console must stay clean.

**Needs Emile's yes at the end:** saving the place (the decoration lives in the place),
pushing. Sound stays deferred (D21).

## 18. D23 features from top "catch a", "steal a" and rising games (Emile 2026-12-07)

**What the top games share (research, fan guides and trackers; numbers approximate).**
- Rare versions of the thing you collect ("mutations": Golden, Rainbow) that pay more: Steal a
  Brainrot, Steal An Egg, Grow a Garden, Fish It!, Catch and Tame.
- A rare spawn everyone rushes for (the item on the belt in Steal a Brainrot, server-wide weather
  in Grow a Garden).
- A collection book ("Index") with rewards for filling it: Catch a Monster, Fish It!.
- Also common but not taken: stealing from other players, rebirth resets, zones locked behind a
  stat, paid luck boosts.

**Ciel's calls.**
1. **Golden and Rainbow clouds.** About every 35 s (randomised) a roaming cloud turns Golden for
   60 s (at most 2 at once); about every 4 min one turns Rainbow for 45 s (at most 1). Starter
   clouds never change. Catching one pays 3x (Golden) or 5x (Rainbow) the cloud's fluff, still
   under the recatch rule. The variant is locked when the catch starts, so it can't expire
   mid-minigame. Shown with a Highlight (gold, or cycling rainbow), extra sparkles, and for
   Rainbow a tall soft light pillar so it can be found from anywhere.
2. **Rainbow call-out.** When a Rainbow cloud appears, every player sees "A Rainbow Cloud
   appeared! Look for the light!". Everyone can catch it (catches stay non-exclusive, D9).
3. **Cloud Book.** 9 entries: Sunny, Rainy and Windy, each Normal, Golden and Rainbow. Caught
   entries show a count, the rest show "?". The first catch of each entry gives Sunbeams once
   (Normal 5, Golden 15, Rainbow 40) and filling the book gives 100 once. Saved in a new `book`
   field (`{ ["Sunny:Golden"] = count }`), added to old saves by reconcile, so no version bump.
   Collection entries also remember their variant.
4. **Feedback.** "You caught a Golden Sunny Cloud!", "New in your Cloud Book! +15 Sunbeams", and
   bigger confetti for Golden and Rainbow catches.

**Files.** New: `src/shared/Variants.luau` (pure: timing, picking, rewards, book keys),
`src/shared/Config/VariantConfig.luau`, `src/client/Controllers/BookUI.luau`,
`tests/Variants.spec.luau`. Changed: `DataSchema` (+ its spec), `tests/run.luau`,
`CloudService` (variant loop), `CatchService`, `EconomyService`, `CloudVisualController`,
`EffectsController`, `CatchController`, `src/client/init.client.luau`.

**Tests.** Lune: variant timing and picking (never starters, caps respected), fluff multiplier,
book keys and one-time bonuses (first entry pays, repeats don't, completion pays once), old saves
gain an empty book, bad book data is rejected. Studio: force a Golden and a Rainbow cloud, catch
one, check the fluff, the book entry and bonus, the call-out, and the console.

## 19. D24 more to do: Sky Quests, Sun Drops, Cloud Storm (Emile 2026-12-07: "there isnt much to do in the game. make it more fun")

**Why.** After D23, a player runs out of goals fast: 9 upgrade tiers and 9 book entries. Between
catches there is nothing to do but walk. Three additions, all built around catching:

1. **Sky Quests: always something to aim for.** Three quests show at the top left at all times,
   e.g. "Catch 6 clouds 2/6 +25". A finished quest pays Sunbeams at once, flashes "Done! +25" and
   a new one rolls in, never the same as the one just finished. Pool (config, placeholders):
   catch any 6 (25), catch Rainy 3 (30), catch Windy 2 (40), catch a Golden cloud 1 (45),
   harvest 2 plants (30), plant 3 seeds (20), collect 8 Sun Drops (25). Starter-cloud catches
   don't count (they can be recaught every 8 s). Saved as `quests = { { id, progress } }` and
   `questsDone`, added to old saves by reconcile (no version bump). Goals and rewards are read from
   config by id, so tuning applies to existing quests; unknown ids are dropped on load.
2. **Sun Drops: something to do between catches.** 10 glowing sun orbs on the shared island for
   each player (everyone has their own, so nobody takes one from anyone else, D9). Walk into one
   for +1 Sunbeam; it comes back somewhere else after 40 s. The server picks the spots (random on
   the island, dropped onto the ground with a raycast) and checks the player is within 10 studs
   before paying. Rate limited. At most about 15 Sunbeams a minute for nonstop running, below a
   good garden.
3. **Cloud Storm: a shared moment every few minutes (D10, Ciel's call: server-local, not the
   brief's 15 to 20 min).** About every 8 min (randomised) a storm rolls in for 90 s. The sky dims,
   rain falls around the camera, and everyone sees "A Cloud Storm! Catch clouds together!" with a
   team bar "Storm 4/10 · 0:52". Goal = 6 + 4 per player (cap 30). Every catch of a roaming cloud
   by anyone counts (starter clouds don't). Reach the goal and every player in the server gets
   +50 Sunbeams and confetti; miss it and "The storm passed. Next time!", no penalty. In Studio
   only, setting the Workspace attribute `StormForce` starts one, for testing.

**Not taken.** Fluff x2 during storms (would mean changing EconomyService; the team bonus is
enough). Bounce pads and new places to reach (need place edits and a save). Daily login rewards
and timed streaks (pressure prompts, project rule). Anything paid.

**Files (20 in all, the CIEL limit).** New: `src/shared/Config/ActivityConfig.luau` (quests,
drops, storm), `src/shared/Quests.luau` (pure), `src/shared/Activities.luau` (pure storm and drop
maths), `src/server/Services/QuestService.luau`, `DropService.luau`, `StormService.luau`,
`src/client/Controllers/QuestUI.luau`, `DropController.luau`, `StormController.luau`,
`tests/Quests.spec.luau`, `tests/Activities.spec.luau`. Changed: `DataSchema`, `Remotes`,
`src/server/init.server.luau`, `src/client/init.client.luau`, `CatchService` (quest and storm
hooks), `GardenService` (harvest and plant hooks), `tests/run.luau`, this file, `docs/DECISIONS.md`.

**Data flow.** Catch granted -> CatchService calls `QuestService.record(player, "catch", info)`
and `StormService.recordCatch(cloud)`. Harvest or plant -> GardenService calls
`QuestService.record`. Drop collected -> DropService pays and calls `QuestService.record`.
QuestService applies progress and rewards in one `DataService.update` (which already sends the
client a fresh view with `quests`) and fires `QuestDone` for the flash. Storm state lives in
Workspace attributes (`StormEndsAt`, `StormGoal`, `StormProgress`, `StormCleared`) and the
`StormFeed` event carries start, cleared and ended for banners.

**Edge cases.** Player leaves mid-storm: no longer counted for the goal size or the payout. Player
joins mid-storm: sees the storm from the attributes and is paid if it clears. Save not loaded:
quests and drops do nothing, storm payout skips that player. A drop collected twice (lag): the
second is refused. A full balance: rewards stop at MaxBalance like every other payout.

**Tests.** Lune: quests fill to 3 without repeats and never re-roll the one just finished;
progress only counts matching events (type and variant filters); completion pays once and
replaces the quest; unknown ids and bad progress are cleaned; old saves gain empty quests; broken
quest data is rejected. Storm goal scales and caps; waits stay in band. Drop points stay inside
the island; the distance check refuses far players. Studio: quest progress from a catch, a
harvest and drops; force a storm, clear it with scripted catches, check the payout, banners, bar,
lighting and rain; console clean.

**Codex review (2026-12-07) and what changed.** Taken: a drop is marked used before it pays, and
the server also refuses collects that would need impossible movement speed since the last one
(60 studs/s); the storm goal is fixed when the storm starts; quest progress, completion, the
replacement quest and the Sunbeams happen in one non-yielding `DataService.update`; starter clouds
are refused in the quest and storm hooks; unknown quest ids are replaced from the pool on load.
Decided: everyone in the server when a storm clears is paid, including late joiners (a co-op
moment for young players, not a contest). Noted, not changed now: Sunbeam income now outpaces
the few things to spend it on (upgrades total about 1,070); a new sink is a later decision.
Rejected: shipping only quests first; Emile asked for more to do.

## 20. D25 Sky Worlds, cloud pets, critter hunt (Emile 2026-12-07: "there isnt much to do in the game add different worlds and anything that would entertain kids." Choices: "Sky islands, same server (Recommended)"; extras "Cloud pet follows you" and "Hide-and-seek critters". Plan awaits his OK.)

**Why.** Players finish the 9 upgrades and the 9-entry Cloud Book fast, then have nowhere new to
go. Sunbeam income also outpaces spending (upgrades total about 1,070; Codex flagged it in D24).
New worlds give places to explore and a big, earnable thing to save up for. Pets and critters are
for younger players: something cute that is theirs, and something to look for.

**Changes D17.** D17 said no content is gated. Worlds are opened with Sunbeams, earned in play
(never Robux), so this is the D17 option C idea for new areas only. The hub keeps all three
original clouds, the garden, quests, drops and storms, so a new player is never walled off.

### Slice A: Sky Worlds (the Sunbeam sink)

1. **Two new worlds**, floating islands about 700 studs from the hub, beyond the cloud sea and the
   far islands (230 to 430 studs), at the hub's height. You can see them in the distance.
   - **Candy Sky** (opens for 1,500 Sunbeams): pink and mint island, lollipop trees, sprinkles.
     Clouds: Cotton Candy (gardens as Sunny, 4 fluff) and Bubblegum (as Rainy, 6 fluff).
   - **Starry Night** (opens for 4,000 Sunbeams): deep blue island, glowing mushrooms and lanterns,
     night sky while you are there. Clouds: Moon Cloud (as Windy, 8 fluff) and Star Puff
     (as Sunny, 10 fluff, the hardest ring).
   - Prices are placeholders in `WorldConfig`, raised after the Codex review (see below). Aim:
     Candy Sky in a player's first or second session, Starry Night after a few hours.
2. **Getting there.** A rainbow portal arch on the hub per world, and a portal home in each world.
   Walk into a portal: if the world is open, the server moves you there (and asks streaming to
   load it first); if not, a small card shows "Candy Sky: 1,500 Sunbeams" with Open and Not now.
   The card shows only when the player walks into the portal, never by itself (D8 spirit, no
   pressure prompts). Falling off a world returns you to that world's spawn, not home.
3. **New clouds** carry a `world` and a `weather` field. A Cotton Candy cloud can grow Sun Melons
   (weather Sunny), so the garden keeps working with every cloud. Each world spawns its own clouds
   around its own island with the existing spawn bands. Golden and Rainbow variants work on them.
4. **Cloud Book pages.** One page per world (Meadow, Candy Sky, Starry Night). The book grows from
   9 to 21 entries (7 cloud types x Normal, Golden, Rainbow). The +100 completion bonus becomes per
   page and pays when a catch fills that page. Players who already filled the Meadow page are not
   paid again, because that page can't be "filled" by a new entry.
5. **Quests** get an optional `world`. Quests for a world you haven't opened are never rolled. Two
   new ones: "Catch 3 Cotton Candy clouds" and "Catch 2 Star Puffs".
6. **World look.** `WorldLook` (client) swaps Lighting and Atmosphere when the server sets the
   player's `World` attribute: pastel pink for Candy Sky, night for Starry Night, the D22 look for
   the hub. Storms still run on the hub only; a storm counts catches from every world.

**Save data (D5).** New fields, added to old saves by reconcile, no version bump:
`worlds = { [worldId] = true }` (the hub is always open and never stored), `pet = nil`,
`critters = {}`, `bookPages = {}` (see the Codex review, item 4). `CLOUD_TYPES` gains the four new ids; `stats.catches` gains them by reconcile.
Unknown world ids are dropped on load.

**Server rules.** `WorldService` owns which world each player is in (attribute `World`).
`UnlockWorld(worldId)` pays and opens in one `DataService.update`, refused if already open, the
id is unknown or the balance is short. `BeginCatch` refuses a cloud in a world the player hasn't
opened, so nobody catches across worlds by being moved there some other way. Portals are checked
on the server by distance (no client teleport).

### Slice B: Cloud pets and the critter hunt

7. **Cloud pet.** A "Pet" button on the HUD opens a list of clouds you own; tap one
   and a small copy floats beside you, bobs, and puffs when you jump. Tap "No pet" to put it
   away. Cosmetic only: no bonus. The server checks you own that cloud uid and saves it as `pet`;
   it sets a `PetCloud` attribute ("CottonCandy:Golden") on the player, and every client draws
   the pets it can see (at most 8, simple parts, no physics). A pet uid the save no longer holds
   is cleared on load.
8. **Critter hunt.** Six small sky animals hidden on each island (18 in all): a bunny on a cloud
   ledge, a duck by the pond, a sleepy cat under a lollipop tree, an owl on a lantern, and so on.
   Walk up to one: it hops, a heart pops, and it goes into your Sticker Page. +10 Sunbeams the
   first time for each, +50 for each finished island. Critters are hand-placed in Studio under
   `World/<island>/Critters`, built from parts by `tools/BuildCritters.luau`. The server checks
   distance (10 studs) and pays once per critter id. Found critters show a small check to that
   player only.

### Build, files and checks

- **Place edits (need a place save, Emile's yes):** the two islands, four portals and 18 critters,
  built by tools in `tools/` from parts and placed in Studio, snapshot into `assets/World` like D18.
- **Slice A files (about 19):** new `WorldConfig`, `Worlds.luau` (pure), `PortalController`,
  `WorldLook`, `WorldUnlockUI`, `tools/BuildWorlds.luau`, `tests/Worlds.spec.luau`; changed
  `CloudTypes`, `DataSchema`, `Remotes`, `WorldService`, `CloudService`, `CatchService`,
  `Variants`, `VariantConfig`, `BookUI`, `Quests`, `ActivityConfig`, `tests/run.luau`,
  `docs/DECISIONS.md`, this file, plus the asset snapshot.
- **Slice B files (about 12):** new `Pets.luau`, `Critters.luau` (pure), `PetController`,
  `PetUI`, `CritterService`, `CritterController`, `StickerUI`, `tools/BuildCritters.luau`,
  tests; changed `DataSchema`, `Remotes`, `HudController`.
- Each slice stays at or under 20 files (CIEL limit), one PR each. With the review changes below,
  Slice A splits in two if needed: A1 worlds, portals, clouds and server rules; A2 book pages,
  quest filtering and the world look.
- **Tests (Lune):** unlock pays once and refuses short balances and unknown ids; portal rules;
  quests skip locked worlds; book pages and per-page bonus (no repeat pay for a filled page);
  schema reconcile of old saves, bad `worlds`, `pet` and `critters` data rejected or cleaned; pet
  must be an owned uid; critter pays once and page bonus once.
- **Studio:** walk into a locked portal (card), open Candy Sky with test Sunbeams, travel both
  ways, catch a Cotton Candy cloud, grow a Sun Melon with it, fall off and land on the world
  spawn, night look in Starry Night, a pet follows and puffs, find a critter twice (pays once),
  console clean, frame rate with all islands loaded.

**Edge cases.** Player in a world when they leave: next join starts at home as now. Storm in
progress while in a world: the banner still shows; catches count. A world model missing or
misplaced: the startup check warns and that world's portal stays shut. Streaming: the server
calls `RequestStreamAroundAsync` before moving a player. A `pet` uid that is not in `clouds` is cleared on load.
Balance at MaxBalance: critter rewards stop like every other payout.

**Not taken.** Separate places with teleports (splits friends, cross-place saves). Paid world
passes (nothing paid until D6 to D8). Pets that give bonuses (pay to win later, unfair now).
Bounce clouds and dance pads (Emile didn't pick them; easy to add later).

**Codex review (2026-12-07) and what changed.** Verdict "needs attention", 8 findings, all taken:
1. *Falls are hub-only.* `WorldService` has one `FallReset` plane and always sends players home.
   Falls become world-aware: the server keeps each player's current world, the height check uses
   that world's island, and both fall paths send the player to that world's spawn. A fall during
   a portal move is ignored until the move finishes.
2. *Cross-world catches.* A "world is open" check is not enough when the client moves its own
   character. `BeginCatch` and the grant both require the cloud's world to equal the player's
   server-kept current world, which changes only through a server-checked portal.
3. *Spawning is single-centre.* Every cloud record gets a `world` id; `WorldConfig` gives each
   world its own centre, radius and spawn counts. Budget: hub 7 roaming clouds as now, 4 per new
   world, 15 in all, plus starters. Variants pick from all roaming clouds with the same caps.
   The client animates only clouds in the player's current world.
4. *Book bonus would pay twice.* New saved field `bookPages = { [pageId] = true }`. On load, a
   save whose old 9-entry book is full gets `bookPages.Meadow = true`. A page bonus pays only on
   the change from not done to done.
5. *Quests can't see worlds.* `Quests.clean`, `fill` and the replacement take an eligibility
   check (the player's open worlds). Saved quests for a locked world are cleaned and re-rolled
   on load, after the world data is reconciled.
6. *Schema rollout.* The template lists the four new catch counters with zeros and validation
   accepts the new cloud ids. Risk: a save holding a new cloud would be rejected by an older
   server still running during an update. When this is published, all servers restart onto the
   new version (Emile's step when he publishes). Old-save fixtures are added to the tests.
7. *Prices weren't grounded.* Estimate, not measured: an active player now earns about 40 to 60
   Sunbeams a minute (quests 20 to 45 each, storms 50, drops up to 15 a minute, harvests 12 to
   90), so 300 would take about 6 minutes. Prices raised to 1,500 and 4,000. The Telemetry
   economy events already log every Sunbeam source; the first playtests measure the real rate
   and the prices get tuned to it.
8. *Phone performance checked too late.* Budgets set before the art is built: each new island at
   most 600 parts, each critter at most 15, pets drawn only within 150 studs (at most 8), clouds
   animated only in your current world. Before Slice B, a Studio test with the phone emulator and
   several test players at once checks frame rate with every island streamed in.

## 21. D26 Six big worlds (Emile 2026-12-07: "There should be at least 6-10 different worlds. Or, we could do 5-8 worlds but make them more expansive so its not as small." Choice: "6 big worlds with future updates creating more." Then: "do not ask for permission I accept all future changes. I will approve the finished product or will make changes.")

**Shape.** Cloud Meadow (the hub, as now) plus five Sky Worlds. Candy Sky and Starry Night are
rebuilt bigger; three are new: **Rainbow Falls**, **Snowglobe Hills**, **Bubble Bay**. All gentle,
nothing scary. Adding a seventh world later must need only config, art and tests, no code changes.

**Layout and streaming.**
- World slots on a ring 1,800 studs from the hub, every 36 degrees starting at 18 (10 slots, so
  future worlds have room). Candy Sky takes the 198-degree slot, Starry Night 342, and the new
  worlds take 54, 126 and 270.
- `StreamingTargetRadius` drops from 1,024 to 600, so a phone streams in only the world it is in.
  The cloud sea and far islands are built on the client, so this doesn't change them.
- Neighbouring worlds are 1,112 studs apart, centre to centre.
- Trips still call `RequestStreamAroundAsync` before moving the player.

**What makes a world big.**
- A main island of radius 110, about twice the area of today's 75.
- Three small islands (radius 35 to 45), 150 to 190 studs from the centre, joined to the main
  island by wide cloud bridges.
- One small island is higher up and is reached by a bounce cloud. The bounce sets the
  character's upward speed on the client only; it stores nothing and gives no reward.
- Budget: at most 1,200 parts per world (main island 700, small islands 120 each, bridges 140),
  checked by the asset contract.

**Content per Sky World.**
- Two cloud types, each counting as one garden weather.
- Five roaming clouds, up from four, spread over the main and small islands.
- Eight critters, five on the main island and one on each small island. The Meadow keeps six.
- One world quest, a Cloud Book page, its own sky look, and a light client-side ambience
  (snow, bubbles or mist) that runs only in that world.

New cloud types (placeholders, fluff rises with the price):

| World | Cloud | Weather | Cloud | Weather |
| --- | --- | --- | --- | --- |
| Rainbow Falls | Mist Cloud | Rainy | Prism Cloud | Windy |
| Snowglobe Hills | Snowflake Cloud | Windy | Cocoa Puff | Sunny |
| Bubble Bay | Seafoam Cloud | Rainy | Coral Puff | Sunny |

**Prices (placeholders, tuned from telemetry).** Candy Sky 1,500, Starry Night 4,000, Rainbow
Falls 8,000, Snowglobe Hills 13,000, Bubble Bay 20,000 Sunbeams. Every world stays open to
anyone who earns it in play. Nothing is paid.

**Critter totals.** 6 + 5 x 8 = 46 critters. +10 Sunbeams each and +50 per finished world, 760 in
all.

**UI for many worlds.**
- The Cloud Book tabs become a two-row grid (3 + 3).
- The Sticker Page scrolls, with one section per world (6 or 8 stickers).
- The hub portals go in a ring around the Shared island's edge. The builder finds five clear
  spots; Candy Sky and Starry Night keep their two.

**Data.**
- No version bump. Six new ids are added to `CLOUD_TYPES`, `WEATHER`, `WORLD` and
  `stats.catches`, and old saves get them through reconcile.
- Rollout risk as in D25: a save holding a new cloud type is refused by an older server.
  Publishing restarts every server at once, so mixed versions don't happen.

**Slices** (each 20 files or fewer, committed separately, on branch `claude/six-worlds` cut from
`claude/sky-worlds`):
1. **C1, framework.**
   - World slots in `WorldConfig` and the 600 streaming radius.
   - A data-driven `tools/BuildWorlds.luau`: one theme table per world, plus the main island,
     small islands, bridges and bounce cloud.
   - The bounce cloud client, the two-row book tabs, the scrolling Sticker Page and the portal
     ring search.
   - A test that every world is complete: unique slot, rising price, look, two cloud types,
     critters (6 in the hub, 8 elsewhere), quest and book page.
2. **C2.** Rebuild Candy Sky and Starry Night at their slots as big worlds, add two critters to
   each, and re-snapshot.
3. **C3, C4, C5.** Rainbow Falls, Snowglobe Hills and Bubble Bay. Each slice adds its cloud
   types, templates, critters, quest, look, ambience, portal and snapshot.
4. **C6.** Phone budget pass: part counts, and the frame rate with every world built. Then a
   Codex review of the branch, fixes and the devlog.

**Checks.** All Lune tests, plus new ones: each world complete, bridge and small-island budgets,
world travel to every slot, and falls from a bridge landing on that world's spawn. In Studio:
travel to all five worlds, cross a bridge, use the bounce cloud, catch each new cloud, find a
critter on a small island, see each sky look, and keep the console clean.

**Edge cases.**
- A fall from a bridge or small island returns to that world's spawn. The fall check is world
  by world, as in D25.
- Roaming clouds stay inside the world's own radius, which covers the small islands.
- A player standing on a small island is still in that world for catches.
- A bounce cloud never throws a player off the world: its strength is capped and it points up.

**Not taken.**
- Ten small worlds (Emile chose fewer, bigger ones).
- Separate places with teleports (D25 reasons).
- Paid world passes (no paid content until D6 to D8).

**Codex adversarial review (2026-12-07), taken in.** Verdict "needs attention"; Ciel's calls:
- *Falls far from the hub* (high, partly right). The 2,048-stud FallReset plane does not reach
  the worlds, so its Touched event can't fire there. The quarter-second height check compares
  Y only, so it already catches a fall anywhere. Kept, and a test checks it at every slot
  centre and at the edge of each world's reach.
- *Streaming* (high, right). Each world is one Atomic model, so it streams in whole or not at
  all. The ring moves from 1,800 to **2,000 studs**, and every world must fit inside a
  **reach of 240 studs** from its centre. The closest future pair of slots (36 degrees apart)
  is then 1,236 studs apart. That leaves a 756-stud gap between their outer edges, more than
  the 600 radius. A test computes this from the config, and the asset contract checks that
  every part sits within the reach.
- *Clouds across the islands* (high, right). Each world now has spawn spots: the main island
  first, then each `Isle_n` model, read by WorldService. Roaming clouds go round the spots
  in turn, each inside its own spot's radius.
- *Server-side bounce* (medium, rejected). The client owns its character's physics. A
  modified client can already set any speed, so a server impulse would add nothing. The
  client caps the height (45 studs at most) and waits 0.8 s between bounces. The bounce
  stores nothing and pays nothing.
- *Part budget* (medium, right). The contract counts every part under `World/Worlds/<id>`,
  including the portal and spawn, and allows at most 1,200. Critters stay in their own folder
  at 15 parts each, and clouds are spawned at runtime. The check runs from C1 on.
- *Critter total* (medium). The Meadow pays its +50 too: 46 x 10 + 6 x 50 = 760. A test
  computes this from the config. A player who finished a D25 page gets the +50 again once
  the two new critters are found. That is a new page bonus, and it's small.
- *Rollout* (medium, right on the wording). Publishing alone does not restart servers. The
  owner restarts them from the Creator Dashboard after publishing, because an old server
  refuses a save that holds a new cloud type.
- *Phone UI* (low, taken). The book tabs and the scrolling Sticker Page are checked in
  Studio's Device Simulator at phone size.
- Also changed while reading the code: small islands sit 185 to 200 studs out (radius 35 to
  40), so each bridge spans about 40 studs. The world looks, the ambience and the cloud
  template list move into config, so a new world needs no code.

## 22. D27 Sky Island: a goal, a soul and each other (Emile 2026-12-07)

**Emile's words.** "I want everyone to use the Track. cloud location should be randomized. There
should be a clear goal for the game. There should be a way players can interact with each other
(like trading, or something else). The game looks boring a soulless at the moment and that needs
to be changed." Choices: goal "Grow the best sky island", island growth "Levels + decor slots
(Recommended)", social "Trading", "Giant team clouds" and "Gifts and garden visits", sound "Yes,
add sound (Recommended)" (lifts the D21 sound hold; free Roblox library audio only, no uploads).
Standing order: "do not ask for permission I accept all future changes."

**What is wrong today (looked first).** Players alternate Ring and Track by join order and the
owner sees a Ring/Track switch. Every cloud spawns once at server start at evenly spaced angles and
never moves, so its spot is learned in a minute. There is no end goal, only a loop. The only shared
thing is the storm bar. The catch, the core moment, is a grey box with a white dot: the player never
sees the cloud. No sound, no music, no character, no story, and the HUD covers half the screen.
Home islands are 37.5 studs wide, 8 of them 64 studs apart around the hub: no room to grow.

### Slices (each ends with all checks, a Studio playtest and a commit of 20 files or fewer)

**S1 Track for everyone.** D15 closes as Track. Remove Ring: `CatchConfig.Styles`, the join-order
split (`DevAccess.styleForJoin`, the `CatchStyle` attribute), `SubmitRing`, the ring branch of
`MinigameUI` and `CatchController`, the Ring/Track switch, ring maths and specs. `BeginCatch` takes
only a cloud id. Telemetry keeps the style field ("Track") so old and new events line up.

**S2 Random clouds.** Pure `src/shared/CloudSpots.luau`: random points across a world's islands
(any island, any angle, distance inside the type's band, kept 20 studs from other clouds and out of
spawn and portal zones), seeded so tests can check it. CloudService: start clouds at random spots;
each roaming cloud lives a random 70 to 150 s, then poofs (client puff and fade) and reappears at a
new random spot (new record, new id). A caught roaming cloud poofs 1.5 s after the catch and
reappears elsewhere 3 to 6 s later, so the sky keeps changing and rare clouds are a race (catches
were per player; this makes them per cloud, a change to the prototype flag noted in DECISIONS).
Starter clouds stay put. A challenge keeps a snapshot of its cloud's record, so anyone mid-catch
when the cloud moves still finishes against the path they saw; a cloud with a variant keeps it until
it moves. Cloud count per world is unchanged.

**S2b UI overhaul (Emile, mid-build: "improve the UI as well so it is not as plain and boring").**
Today every panel is a flat cream box with dark text, buttons are plain rectangles, and nothing
moves. Ciel's calls, built as one shared kit so every later slice uses it:
- New client module `src/client/UiKit.luau`: a candy-sky palette (sky blue to lilac gradients,
  sunshine yellow, bubblegum pink, mint), panels with a soft gradient, a thick white outline and a
  coloured header ribbon with an icon; chunky 3D buttons (darker bottom edge, press-down squash,
  hover grow, a tap sound once S3 lands); pill counters with an icon bubble; progress bars with a
  shine stripe; pop-in and pop-out tweens (scale + fade, 0.18 s, no flashing).
- Icons are emoji in round coloured bubbles (built-in text, no uploads): sun for Sunbeams, cloud
  for fluff, book, paw for pets, sticker star, up-arrow for upgrades, house for the island, gift,
  handshake for trades.
- HUD redo: wallet becomes two pill counters at the top left that bounce and count up when they
  change; Sky Quests become a compact card with icons and a ribbon; the right-hand buttons fold
  into one round Menu button that fans out icon buttons; the CATCH button gets a cloud icon, a
  gentle idle pulse when a cloud is in range, and a ring that fills while the catch runs; feedback
  lines become toasts that slide in with an icon.
- Restyle every existing window (Cloud Book, Upgrades, Pets, Stickers, world unlock card, storm
  bar) to the kit. Phone check: every tap target at least 44 points (fixes the 27-point tabs and
  Close buttons from the open list).
- *Readable names (Emile: "names are also hard to read and get blocked").* Every floating label
  (portal world names and prices, home island signs, plot labels, critter badges, float text)
  goes through one `UiKit.nameTag`: a rounded pill with a dark translucent backing, a bold
  outlined font, size kept readable by distance (a fixed pixel size with a max distance),
  `AlwaysOnTop` so walls, trees and arches never cut it, and `LightInfluence = 0` so night worlds
  don't dim it. Portal tags sit above the arch top, not inside it; tags fade out past 160 studs so
  the sky isn't cluttered.
- Files: UiKit (new), HudController, QuestUI, BookUI, UpgradeUI, PetUI, StickerUI, PortalController
  (unlock card and name tags), GardenService (plot labels), CritterController (badges), EffectsController, StormController (bar), CatchController (toasts). Pure layout maths stays testable
  in `src/shared/UiMath.luau` (+spec: count-up steps, fan-out positions, 44-point minimum).

**S3 Soul, part 1: the catch and sound.** The Track panel shows the real cloud (a ViewportFrame
clone of its model, face included) wobbling on the same CatchMath path, and the net is a drawn
hoop. While netted the cloud squishes and its eyes widen; on success it spins into the net with a
"pop", sparkles and the cloud's name ("Caught: Mo the Moon Cloud"); on a miss it puffs a raspberry
and drifts off. New `SoundController` + `src/shared/Config/SoundConfig.luau`: catch chime, net
swish, cloud giggle, miss puff, level up fanfare, coin tick, UI tap, and soft looping music per world
(free Roblox library audio found with Studio's asset search; IDs in config; a missing ID is skipped
silently). A sound button cycles Music+SFX / SFX only / off, saved in a new `settings` field.

**S4 Soul, part 2: Nimbus and living clouds.** Nimbus, a small friendly cloud spirit built from
parts (white puffs, big eyes, rosy cheeks), lives on your island and floats beside you at home. It
greets you, gives one tip at a time from a short list (first catch, first plant, island level up,
a trade request, a Giant Cloud), cheers on level ups, and never nags (each tip shown once, then
only on request by tapping Nimbus). Roaming clouds blink, turn to look at a nearby player, bob
faster when you get close, and each catchable cloud has a name from a per-type list. HUD tidy:
the right-side buttons fold into one Menu button; quests fold to a single line on phones.

**S4b The first five minutes, and growing by playing (Emile, mid-build: "the start of the game is
pretty boring as well. waiting for the plants to grow is not compelling for the younger
audience.").** Today plants take 2, 5 and 10 minutes with nothing to do but wait, and the first
minute is "walk to a cloud, catch it". Ciel's calls:
- *Growth comes from playing, not waiting.* Every catch you make sends a little rain or sun puff
  flying from the cloud to each of your planted plots (+25 % growth each, matching weather +40 %),
  with a visible sprout jump. Tapping a growing plant waters it (+8 %, a sparkle and a giggle,
  once per plant every 4 s). Timed growth stays as a slow background (offline growth unchanged),
  but a player who keeps catching harvests in about a minute. First plant on a new save grows in
  20 s with nothing else needed, so the first harvest lands inside the first two minutes.
- *Harvest is a moment.* The plant pops, Sunbeam coins burst out and fly to the wallet with a coin
  tick; rare chance (1 in 8) of a "Giant" plant that pays triple and bounces.
- *A guided opening instead of random quests.* Nimbus meets you at spawn: "Your island is tiny! Let's
  catch clouds to make it grow!" Five steps, one at a time, each with a light trail and a cheer:
  catch a cloud, plant a seed, catch two more and watch it grow, harvest, grow your island to
  level 2. Island level 2 is priced so these five steps pay for it (about 4 minutes), so the island
  visibly grows in the first session. Then normal Sky Quests start. Saved as `intro` (step number),
  skipped for players who already have catches.
- *Something happens right away.* A starter Golden cloud at spawn for the very first catch only,
  and the first catch gives a free decor item (a little lamp) placed on your island by Nimbus.
- Files: Garden pure (+spec, catch and water boosts), GardenService, GardenController, PlantTypes,
  Intro pure (+spec), IntroController, QuestService (holds quests until the intro ends),
  DataSchema (`intro`, validated 0..6).

**S5 The goal: grow the best sky island.**
- *Where islands live.* The 8 home islands move from the hub ring (radius 84) to their own ring at
  radius 700, about 530 studs apart (a place edit, saved with the place). The hub gets a Home
  portal; each island gets a Hub portal (the D25 portal system). Falls send you to your own island.
- *Levels 1 to 10* (`src/shared/Island.luau` pure, `src/shared/Config/IslandConfig.luau`). Each
  level costs Sunbeams + fluff and needs a total catch count (placeholders, level 2 = 300 Sunbeams,
  20 fluff, 15 catches, rising to level 10 = 25,000 Sunbeams, 900 fluff, 600 catches). Every level
  adds land: a generated ring of soft island blobs (server-built from the save, seeded by the
  island slot, so it is the same every visit), plus 2 or 3 new decor slots. Level 5 adds a pond and
  waterfall, level 8 a second floating tier with a bridge, level 10 the Sky Palace.
- *Decor slots.* A glowing slot on your island; tap it, pick an owned item (lamps, fountain,
  rainbow arch, swing, treehouse, cloud statue, flower arch, lighthouse, cloud whale topiary...),
  or clear it. Items are bought with Sunbeams in the island shop, won from Giant Clouds or given
  as gifts. Built from parts by `tools/BuildDecor.luau` into `ReplicatedStorage/Templates/Decor`.
- *Your clouds live there.* Up to 12 of your caught clouds (rarest first) float and bob around your
  island, cosmetic only, so a visitor sees your collection.
- *Island Score* = level x 100 + decor points + 5 per unique Cloud Book entry + Hearts. Shown on a
  sign at your island and on a hub board of the top islands in the server; the leaderboard column
  changes from Clouds to Island.
- Save: new `island = { level, decor = { [slot] = itemId }, items = { [itemId] = count }, hearts }`,
  added by reconcile (no version bump), validated (unknown items dropped, slots above the level's
  count cleared, counts clamped).

**S6 Visits, watering, Hearts and gifts.** A Visit list (Menu) shows every player in the server with
their island level; tapping teleports you to their island's arrival pad (the same portal travel
code). At someone else's island you can water each grown-in-progress plot once per visit-day
(+10 % growth to their plot, +3 Sunbeams to you, at most 20 waters a day per visitor, server
checked), and give the island one Heart per day (shown on their sign, counted in the score). Gifts:
from the Menu, give one of your clouds (not one on a plot or your pet) or one decor item to a player
in the server; they see "Sam sent you a Golden Sunny Cloud!" with Accept or No thanks; declined or
timed-out gifts come back. Gifts are rate limited (one per 20 s, 30 a day).

**S7 Trading.** Walk up to a player and tap Trade (or pick them in the Visit list). They get a request
(Accept / No; requests can be turned off in settings; one request per player per 30 s). Trade window:
each side offers up to 4 clouds and up to 4 decor items (no Sunbeams or fluff, so nothing can be
"sold"), both sides see both offers live with rarity tags, and any change resets both Ready marks
and starts a 3 s lock before Ready can be pressed again. Both Ready, then both Confirm, and the
server re-checks both saves (items still owned, not on a plot or set as pet, both collections have
room, both sessions active) and runs the durable two-phase hand-off in the Codex section below. Leaving, falling, a portal trip or 90 s idle cancels the trade. Every trade is logged to
Telemetry (who, what) so a scam report can be checked. Trades only move things earned for free.

**S8 Giant team clouds.** About every 6 min (randomised) a Giant Cloud (3x size, its world's
colours, slow drift) appears in a world with at least one player, announced to that world:
"A Giant Cloud! Catch it together!". Anyone near it starts a team Track catch; each successful
Track adds one "pull" to a shared bar. Goal = 2 pulls per player in that world (min 3, max 16) in
75 s. Cleared: everyone who pulled gets Sunbeams + fluff and a Giant Cloud prize (a decor item,
a new one if they lack any). Missed: "It floated away. Next time!", no penalty. A solo player can
clear it alone with the minimum goal. Studio-only `GiantForce` attribute starts one for tests.

**S9 Finish.** Phone emulator pass (portrait and landscape), frame budget check (generated island
parts per island capped at about 400; only islands within streaming radius render), Codex branch
review, fixes, logs, handoff.

### Data flow (new parts)
Catch granted -> CatchService -> EconomyService (as now) -> CloudService.relocateLater(cloud).
Island level up / decor set -> IslandService validates with `Island.luau` in one
`DataService.update` -> sends the view -> IslandBuilder (server) rebuilds that island's Growth
folder -> clients see it. Trade -> TradeService holds the session in memory, both clients get
`TradeFeed` updates, the swap uses `DataService.updateTwo(a, b, fn)` (new: checks both sessions,
runs fn on both data tables without yielding, sends both views). Gifts reuse the same pair update.

### Edge cases
Cloud moves mid-catch (snapshot). Player trades away a cloud that is on a plot or their pet
(refused at offer time and again at swap). Trade partner leaves (cancel, nothing moved). Collection
full (trade refused with a reason). Gift to someone whose save is not loaded (refused). Visiting an
island whose owner leaves (you are sent back to the hub). Island owner below a slot's level after a
config change (decor kept in `items`, slot cleared). Old saves (reconcile adds `island`, `settings`).
Two players join and get the same island slot (WorldService already assigns one owner per home).
A player with no island slot free (9th player): plays from the hub; their island data is kept and
shown when a slot frees up (8 is the server size today, so set MaxPlayers to 8 in place settings).

### Files (by slice, about 60 in all; each commit 20 or fewer)
S1: CatchConfig, CatchService, CatchMath (+spec), DevAccess (+YoungAudience spec), Remotes,
CatchController, MinigameUI, Telemetry. S2: CloudSpots (new, +spec), CloudService, CatchService,
CloudVisualController, CloudTypes. S3: SoundConfig, SoundController (new), MinigameUI,
EffectsController, DataSchema (+spec), HudController. S4: Nimbus (new pure tips module + spec),
NimbusController, CloudVisualController, HudController, CloudNames config. S5: Island (+spec),
IslandConfig, IslandService, IslandBuilder, IslandUI, tools/BuildDecor.luau, tools/MoveHomes.luau,
WorldService, InventoryService, DataSchema. S6: SocialService, VisitUI, GiftUI, Social pure (+spec).
S7: Trade pure (+spec), TradeService, TradeUI, DataService (updateTwo). S8: Giant pure (+spec),
GiantService, GiantController. Plus Remotes, init files, tests/run, this file, DECISIONS.

### How to test
Lune: no Ring code paths left; CloudSpots stays on islands, keeps spacing and bands, avoids spawn
zones, is deterministic; Island level costs, slot counts, score maths, decor validation, old saves
gain `island`; Trade state machine (offer limits, change resets Ready and lock, both confirm, swap
re-check refuses plot/pet/missing/full, cancel moves nothing); gift accept/decline/timeout returns
the item; water and Heart daily caps; Giant goal scaling and payout to pullers only. Studio
(MCP, two test players via the Server/Client models where possible): catch with Track only; watch
clouds relocate after catches and timers; a catch that started before a relocation still lands;
level an island to 3 with a dev grant, place decor, see it rebuilt on rejoin; visit, water, Heart;
gift and trade between two players; force a Giant Cloud and clear it; sound plays and mutes;
console clean; phone emulator screenshots of the catch, the island and the trade window.

### Not taken
Free build mode (Emile chose slots). Trading Sunbeams or fluff (lets kids be "bought"). Stealing.
Paid decor or paid luck (project rules; D6 stays open). Global (cross-server) leaderboards: a
later step, needs an OrderedDataStore and its own check.

### Codex adversarial review (2026-12-07): needs attention, 4 findings, all taken
1. *Relocation vs an in-flight catch (high).* The challenge stores the cloud record itself
   (`challenge.cloud`), and range checks, the grant and the reward all read that record, never a
   fresh lookup by id. Relocation always makes a new record with a new id (ids never reused), so a
   catch can't be paid against the wrong cloud. Test: start a catch, relocate, submit, still paid.
2. *Trades and gifts are not crash-atomic across two profiles (high).* Transfers become a durable,
   idempotent two-phase hand-off instead of "one step then save":
   - *Prepare.* In one non-yielding pass, each giver's items leave their save and go into
     `outbox[transferId] = { to, items, state = "prepared" }` (the items exist only there now).
     Both profiles are saved (`Profile:Save()`), and the server waits for both.
   - *Commit.* A record `Transfer_<id>` in a small DataStore `Transfers` is set to "committed" with
     `UpdateAsync` (only if not already "aborted"). Then each outbox is sent to the other player as a
     ProfileStore message (`ProfileStore:MessageAsync`, stored in their profile even if they leave)
     and marked "sent".
   - *Receive.* `Profile:MessageHandler` adds the items once, keyed by transferId (a bounded
     `received` list stops a repeat from paying twice), then marks the message processed.
   - *Recovery on every load.* A "prepared" outbox entry checks `Transfer_<id>`: committed -> send
     it; missing -> write "aborted" (only if not committed) and give the items back; aborted -> give
     them back. A "sent" entry is cleared. So a crash at any point either completes both sides or
     returns both sides' items; nothing is duplicated or lost.
   - Gifts are one-sided: prepare (outbox + save), message, receive; the recipient's Accept is asked
     before prepare, and a declined gift is never prepared. Recovery resends a prepared gift.
   - Pure `src/shared/Transfer.luau` holds the decisions (what recovery does for each state, dedupe)
     so Lune tests every crash point. Trades and gifts are never called "atomic" in UI or docs.
3. *Reconcile-only rollout (medium).* `DataSchema.repair` fully rebuilds `island`, `settings`,
   `outbox` and `received`: level an integer 1..10, hearts an integer >= 0, decor only on slots that
   exist at that level and only items in config, item counts integers 0..99, settings sound one of
   three values, outbox entries well-formed (bad ones returned to the owner's items, never dropped),
   `received` capped at 200 ids. `validate` rejects anything else, and each rule has a spec.
4. *Home move vs PersistentPerPlayer streaming (medium).* The persistent home stays only the small
   core (pad, plots, sign). Generated growth goes in `Workspace/World/IslandGrowth/Slot_<n>` as
   separate Atomic models that stream normally (never persistent). Budget: at most 350 generated
   parts and 12 floating clouds per level-10 island; at 530 studs apart a player streams their own
   island plus at most two neighbours, so about 1,100 parts from islands at worst. Checked in Studio
   by counting a client's streamed parts with three level-10 islands, then on the phone emulator.

### Needs Emile's named yes at the end
Saving the place (homes moved, new portals, decor templates), pushing the branch, opening the PR.
Setting MaxPlayers is a place setting, included in the place save.

## 23. D28 The Grand Sky Plaza, codes, developer tools, Codex builds the art (Master 2026-12-07)

Master: "one huge central island where players can meet up, meet new people, buy cosmetics and
collectables (coils, movement items, pets, etc.), trade pets and other in game collectables, and
where players would fight the cloud storm. Nimbus the cloud should only be visible by the player it
is talking to and should be exclusive for each player. there also should be special limited time
codes to help players with progression and as the lead developer I should have access to developer
commands in game that can give me infinite money/currency, teleportation between worlds, and access
to all collectables and items. Make sure before settling on any model to defer that task to chatgpt.
I will have codex connect to blender to create the models ... Claude Code's job is coding and
developing aspects of the game. Codex will create the worlds and models used for the gameplay. This
includes but is not limited to: Worlds, clouds, pets, what the UI looks like, icons, and more."
Choices: shop "Sunbeams + Robux cosmetics"; coils "Small edge"; storm "Hub storm boss".

### Who builds what
- *Codex (via Blender) builds every model and visual design:* the plaza and all worlds, clouds,
  pets, collectables, decor, Nimbus, the UI look and icons. Claude never settles a model; any shape
  Claude builds in code (decor shapes, island growth blobs, Nimbus parts, the score board) is a
  *stand-in* that the game drops as soon as Codex's template with the agreed name exists.
- *Claude builds the code:* rules, saves, services, remotes, UI behaviour, tests, and the asset
  contract (names, pivots, sizes, tags) Codex builds to. Handoff:
  `~/CIEL/Claude/_handoffs/outbox/catch-a-cloud-models-to-codex-2026-12-07.md`.
- *The contract:* models go on the `Workspace/Templates` shelf (moved to ServerStorage at start,
  `Assets.clone`), each under `Templates/<Kind>/<Id>`; `AssetContracts` checks names and pivots.
  The plaza replaces `Workspace/World/Shared` and marks its spots with tagged parts (below), so the
  code never hard-codes plaza positions.

### The Grand Sky Plaza (the huge central island)
Everyone spawns here. Home islands stay around it (walkable petals, D27 S5); Sky World portals stay
on it. Tagged anchor parts (CollectionService) the code reads: `PlazaSpawn`, `ShopStall`
(attribute `Shop` = Coils, Pets, Cosmetics, Movement), `TradeCircle`, `StormArena`, `IslandBoard`,
`CodeBoard`. Each shop stall gets a prompt that opens that shop tab.

### Shop and collectables (`Collectables` pure + spec, `CollectableConfig`, `ShopService`, `ShopUI`)
- Kinds: *Coils* (jump: higher jump, softer fall), *Movement* (speed shoes, glider), *Pets* (buy a
  cloud pet kind outright, joins the PetService pets), *Cosmetics* (trails, auras, hats).
- Prices in Sunbeams (and fluff for the best ones). Some looks-only cosmetics can also be bought for
  Robux as developer products (direct sale, never random); product ids sit in config at 0 = off
  until Master creates them (his named yes; nothing is created or spent by Claude). Robux items are
  never tradeable or giftable.
- Save: `owned { [itemId] = count }`, `equipped { coil, movement, trail, aura, hat }`; repaired,
  never fatal. Effects (server-set, capped, "small edge"): walk speed 16 -> at most 20, jump at most
  +35 %, glide fall speed at least -12 studs/s; none touch the catch minigame.

### Trading and gifts at the plaza (was S6b and S7)
Trades start only inside the `TradeCircle` (both players in it); clouds, pets, decor and Sunbeam
collectables can be traded (no currency, no Robux items). Durable two-phase transfer exactly as the
Codex review section of PLAN 22 (Transfer pure + spec, Transfers DataStore, MessageAsync, outbox,
received). Gifts use the same transfer from the Menu anywhere.

### Hub storm boss (replaces the storm and S8 Giant team clouds)
About every 8 min (randomised) storm clouds gather over the `StormArena`: a big Storm King cloud
with HP and smaller storm clouds orbiting. Catching an orbiting storm cloud near the arena (team
Track, the normal minigame) deals one hit; HP = 3 per player in the plaza (min 6, max 40); 120 s.
Driven off: everyone who hit it gets Sunbeams, fluff and a chance at a storm-only decor or
cosmetic (not random for money, free only). Failed: "The storm drifted away. Next time!".
Studio-only `StormForce` still starts one.

### Limited-time codes (`Codes` pure + spec, `CodeService`, codes in ServerStorage)
Code list lives in `ServerStorage` (`CodeList` ModuleScript), never replicated, so players can't
read it. Each: code (case-insensitive), starts/ends (UTC), reward (Sunbeams, fluff, decor or
collectable items), optional max level. Redeemed codes saved (`codes { [code] = true }`, capped
200). Redeem box on the Menu and the plaza `CodeBoard`; rate limited (5 tries a minute).

### Developer commands (`DevService`, `DevUI`)
Only for the place's creator (`game.CreatorId`, user-owned place) and an allow list in ServerStorage
(empty by default); in Studio, the person testing. Server-checked on every call; refused silently
for anyone else; every use logged. Commands: Sunbeams and fluff to max, teleport to any world
(opens it too), unlock everything (all worlds, all decor and collectables, every Cloud Book page),
set island level, start a storm. A small Dev panel appears only for developers.

### Nimbus
Already private: each client builds its own Nimbus and speech bubble locally, so no one else sees
it (verified 2026-12-07: the server sees no Nimbus). Codex supplies `Templates/Nimbus`.

### Order
D28a dev commands, D28b codes, D28c shop and collectables (code, stand-ins), D28d gifts and plaza
trading (transfer), D28e hub storm boss, then the S9 phone pass and Codex review. Each slice:
checks, Studio playtest, commit of 20 files or fewer, a DECISIONS row.

## 24. D29 Ready for Codex's models (Master 2026-12-08: "prepare to receive the blender models from Codex.")

State found: Codex has 17 work folders in `~/CIEL/Codex/` (plaza, clouds, Storm King, Nimbus,
critters, garden, decor, shop gear, UI icons, Sky Worlds, skies). All are `.blend` scenes and review
renders; nothing is exported to FBX, uploaded or on the place's Templates shelf yet (Studio shelf:
13 clouds, Sunny the only mesh, 3 plants). Codex's only reply so far is the coil thumbnails.

Goal: every "needs wiring" model slot from the Blender handoff works the moment Codex drops the model
on `Workspace/Templates`, with no code change, and the start-up check names any slot that breaks its
contract. Stand-ins stay until then.

### Slots wired in this slice
| Slot | Pivot | Rule | Who draws it |
|---|---|---|---|
| `Templates/Nimbus` | centre | parts `EyeL`, `EyeR` (blink) | each client |
| `Templates/Pets/<CloudType>` | centre | about 2.5 studs | each client |
| `Templates/Clouds/StormCloud` | centre | storm clouds use it, else Rainy | server |
| `Templates/Decor/<DecorId>` | bottom | front -Z, at most 7 studs across | server |
| `Templates/Storm/StormKing` `FaceSad` | centre | optional: shown, `Face` hidden, when driven off | server |

Client copy: `Assets.init()` copies the client-drawn kinds (Nimbus, Pets) to
`ReplicatedStorage/ClientTemplates` before moving the shelf to ServerStorage, so Codex keeps one
contract (`Workspace/Templates/...`) and clients can still clone them.

Checks: `AssetContracts.checkOptional(templates)` checks each optional template only when present
(pivot, named parts, decor width). Run at server start with the others; Lune tests in Assets.spec.

### Not in this slice
- Worn Glider and island growth pieces: wait for Master's hub choice (below).
- Images (icons, stickers, skyboxes, logo): need uploads (Master's yes) and ids; wired when sent.
- `docs/ART_INTAKE.md` tracks every Codex folder, its slot and its state (blend, exported, on shelf).

### Open for Master
1. Codex's "one island hub" (one plaza island, a "My Island" portal to a private island) differs
   from today's 8 home islands around the plaza.
2. Codex's "Robux shop" sells coils for Robux; today and Codex's coil handoff use Sunbeams.

### Test
Lune tests for the client copy and optional checks; Studio playtest with a dummy template in each
slot (made in Play only, never saved) to see it used, then without to see the stand-in.

## 25. D30 Three playable islands (Codex handoff `catch-a-cloud-play-islands-2026-12-08.md`; Master 2026-12-08: "read the last handoff file from codex and start implementation")

Free, repeatable play on the quieter islands: no currency, inventory or save fields.

### Placement (relative to each island's pivot, the top-surface centre; walked in Studio 2026-12-08)
Raycast scan of flat ground at least 22 studs from Spawn, PortalHome, bounce pads and critters.
- Candy Sky: jelly staircase from (-20, 0, 20) toward -X; wafer above the far end. Spawn (67,0,22).
- Starry Night: star pads at (-30,0,0), (0,0,-25), (30,0,0). Spawn (-67,0,22).
- Bubble Bay: dock at (-60,0,-40); ride loop radius 22 round (-60,0,-40), 12 studs up, entirely
  over the island top so any pop lands on solid ground; 3 lily pads under the loop. Spawn (0,0,70).
Offsets live in `PlayConfig`, so a moved or rebuilt island keeps its activities.

### How it works
- `PlayService` (server) builds each island's props into `Workspace/PlayAreas/<WorldId>` at start
  (Codex's `Templates/Play/<Piece>` if present, else stand-ins), and writes world-space attributes.
- Candy Sky: jelly cubes are "Bounce" pads with `Jelly`, `Note` and `Aim`. `BounceController`
  aims the launch at the next cube or the wafer (`Play.aim`, ballistic), squashes the cube and
  plays its note (`SoundController.playNote`, a fixed pitch). Muted audio changes nothing else.
- Starry Night: `StarTrailController` (client only): progress per player; a right step lights a
  beam to the next pad, which twinkles; a wrong step keeps progress and pulses the expected pad;
  the third step sends a cloud bunny (the Bunny sticker on a billboard) hopping across the moon,
  then resets. `Play.starStep` is pure and tested.
- Bubble Bay: `BubbleRideController`: prompt on the dock; the client owns its character, so it
  drives the root along `Play.ridePoint` (Heartbeat, PlatformStand) for one loop, then lands at the
  dock. A big Pop button (touch) plus E / Space / ButtonA pops: the rider hops to the nearest lily
  pad (`Play.aim`). Ends on death, respawn, a portal trip (root far from the path) or leaving.
  Server `BubbleRide` remote sets a player attribute (rate limited, near the dock only) so every
  client draws the rider's bubble; cleared on respawn and leave.

### Test
Lune: `Play.aim` lands on its target, `starStep` order rules, ride path loops and returns, nearest
pad. Studio: each activity started, finished and repeated twice; two clients if Studio allows;
cloud catches, old bounce pads and return portals rechecked. Phone viewport where frames draw.

## 26. D31 Core loop rework (Master chose 2026-12-08; slice plan below)

**Master's words (2026-12-08).** "the game still feels incomplete with the core aspects of the
game being boring. look at the most popular "Catch A ___ " and "Steal A ___" games to understand
what they are doing."

### What the top games do (research 2026-12-08; fan guides and trackers, numbers approximate)

| Game | Core loop | Why it holds kids |
|---|---|---|
| Steal An Egg (top Roblox game, about 0.5M to 1.5M players at once) | Steal an egg from a guarded nest, carry it home, it hatches into a pet that pays cash every second | Carry-home risk, others can take it on the way, speed gates better zones, fuse 3 into 1 rarer |
| Steal a Brainrot (record 25M players at once) | Buy characters off a central belt or steal from unlocked bases; each one on your base pays cash per second | Every rare reveal is a moment, theft tension, base lock, rebirth resets for bigger slots |
| Catch and Tame | Lasso an animal, walk it to your pen, it pays per second (also offline), breed two | Lasso tier gates rarity, 7 mutations multiply income |
| Grow a Garden | Plant, harvest, sell; random shop stock | Weather mutations multiply value, admin events everyone rushes |
| Fish It! | Fish, sell, buy a better rod, repeat | Every cast rolls a rarity (Common to Secret); rod Luck raises the odds |
| Catch a Monster | Weaken, throw a ball, build a team, fight to rarer zones | Ranks E to S, timed bosses drop eggs |

**The shared recipe.**
1. **The thing you catch is your income engine, and it is visible.** It stands on your base and
   pays a number every second you can watch climb, online and (capped) offline.
2. **Every catch is a roll.** Rarity tier plus mutation, revealed with a big moment. Many kinds
   to chase (dozens), not a handful.
3. **Bring it home.** The catch is not safe until it reaches your base: a short walk with risk.
4. **One gear ladder gates rarity.** Better lasso, rod or speed opens rarer catches and zones.
   The goal is always "the next tier".
5. **Other players matter.** Stealing or racing for the same rare spawn, with a defence (lock).
6. **Big numbers and a reset.** Prices grow fast; rebirth trades everything for a permanent boost.
7. **Server moments.** A rare spawn or admin weather everyone runs to.

### What our game does instead (looked at the code)

- A caught cloud goes into a list. It earns nothing by itself and is not seen at home unless it
  is assigned to a garden plot. Income only comes from harvesting plants.
- Catches pay 1 to 22 fluff, and the plan target is about 60 fluff an hour. No number climbs.
- The cloud's kind is fixed by where it floats. Only Golden and Rainbow vary, on a timer. No roll
  on each catch, no reveal moment.
- Catches go straight to inventory and nobody else can affect them (D9: catches are shared).
- Upgrades never gate anything (§4 rule "never possible-only-if-upgraded"), so there is no ladder.
- Since D22 we added side activities (quests, critters, stickers, storms, trading, glide,
  bounce, play islands). They are fine, but they sit around a centre that has no pull.

**Diagnosis.** The core moment (catch) has no payoff you can see, and the payoff (harvest) is not
connected to the catch. The top games put both in one object: the creature you caught is the
thing on your base making money.

### Proposed loop (Ciel's recommendation, pending Master's choices below)

1. **Catch rolls a rarity.** Each catch rolls a tier: Common, Uncommon, Rare, Epic, Legendary,
   Mythic, Secret. Your net's Luck shifts the odds. Golden and Rainbow stay as mutations on top
   (x3, x5), plus weather mutations from the storm (for example Stormy, Starry).
2. **Big reveal.** Slow-down, colour burst by tier, name card ("LEGENDARY Candy Cloud!"), a
   server call-out for Mythic and Secret.
3. **Tow it home.** The caught cloud floats behind you on a string until you reach your island.
   Bigger tiers tow slower. (How others can interact with it is decision 2.)
4. **Cloud pens on your island.** Each docked cloud floats over its own pen and rains
   Sunbeams every second, with a pop-up number. Walk over the pen's pad to collect, like the
   top games' collect plates. Offline earnings keep the D5 cap.
5. **One ladder.** Net tiers (Luck and reach), more pens, island levels. Rarer clouds only roll
   with a better net. Sky Worlds open at island levels.
6. **Fuse.** Three of the same cloud and tier fuse into one of the next tier.
7. **Rebirth ("Rainbow Reset").** Later slice: trade Sunbeams and clouds for a permanent income
   multiplier and a new pen row.
8. **Garden.** Clouds in pens next to a plot water it (keeps D5 growth); see decision 4.

### Decisions only Master can make (blocking)

1. **Income source.** Clouds in pens pay per second (Recommended), or keep the garden as the
   earner and only juice the catch.
2. **Player vs player.** Real stealing (the top hook, but harsh for young kids, D21);
   **soft stealing (Recommended)**: another player can snatch a cloud you are towing or one in an
   unlocked pen and carry it to their island, where it earns for them for 3 minutes before it
   floats back to you, so nothing is lost for good; or none (race for rare spawns only).
3. **Rarity tiers on every catch.** Yes (Recommended) or keep fixed kinds.
4. **Garden.** Keep it as a side system watered by pens (Recommended), or retire it.
5. **Old saves.** Existing clouds become Common in pens (Recommended), or a fresh start.

### Master's choices (2026-12-08)

1. Income: **clouds in pens** pay Sunbeams every second.
2. Players: **soft stealing**.
3. Rarity: **roll every catch**.
4. Garden: **retired**. Master: "Remove the plots so the island centers on the pens and decorating
   your island."
5. Old saves (not asked; Ciel's default under the standing order): each existing cloud becomes a
   Common cloud that can be put in a pen. Sunbeams, fluff, decor, pets and stickers are kept.

### Slice plan

Branch `claude/core-loop`, cut from `claude/play-islands` (PR #6 is not merged yet; this stacks on
it). Each slice ends with Lune tests, syntax, StyLua, Selene, Rojo build, a Studio playtest and a
commit of 20 files or fewer. Numbers are placeholders in config, tuned from telemetry.

**S1 Rarity roll and reveal.**
- New pure `src/shared/Rarity.luau` and `src/shared/Config/RarityConfig.luau`. Seven tiers
  (Common, Uncommon, Rare, Epic, Legendary, Mythic, Secret), each with a weight, an income
  multiplier (1, 2, 5, 12, 30, 80, 250), a fluff multiplier, a colour and a call-out flag.
  `roll(u, luck)` takes a 0 to 1 number and the net's Luck, which multiplies every weight above
  Common, so tests can drive it.
- The net upgrade gains a `luck` value per tier (1, 1.5, 2.2, 3) next to its catch window.
- `CatchService` rolls the tier when the catch begins, locked with the variant (same rule as D23),
  so a slow minigame can't change it. The cloud entry saves `tier`; a missing tier reads as Common.
- The reveal: tier-coloured burst, a name card ("LEGENDARY Candy Cloud!"), a longer one for Epic
  and up. Mythic and Secret are called out to the whole server.
- Tests: weights, Luck shifting odds upward, never below Common, the schema taking a tier and
  refusing a bad one.

**S2 Cloud pens that pay every second.**
- New pure `src/shared/Pens.luau` and `src/shared/Config/PenConfig.luau`. A cloud's rate is its
  world's base rate times the tier and the Golden/Rainbow multiplier. Pens per island level (2 at
  level 1, up to 12). Each pen holds Sunbeams it has made, up to one hour of its rate; offline
  time pays with the D5 cap of 2 hours.
- Save gains `pens = { [slot] = { uid, pending } }`. Only clouds you own can go in, one pen each.
- New `PenService`: a 1 s tick adds to every loaded player's pens. Remotes `PlacePen`,
  `ClearPen`, `CollectPen`, each checked (own island, in range, rate limited).
- `IslandBuilder` lays out pens on the island top and first ring, clear of decor slots. Stand-in
  pen: a round collect pad, a low fence and the cloud model floating above it, so every visitor
  sees it. A sign shows "+12/s" and the Sunbeams waiting.
- New `PenController`: a "Put a cloud here" prompt opens a picker (your clouds, best rate first).
  Stepping on the pad collects, with a rising "+340" and a coin sound.
- Tests: rates, place and clear rules, the pending cap, offline cap, collect paying once.

**S3 Retire the garden (no save version bump, see Codex finding 4).** Two commits because it passes 20 files.
- Remove `GardenService`, `GardenController`, `Garden.luau`, `GardenConfig`, `PlantTypes`,
  the plant asset contracts, the garden remotes and their tests.
- Reconcile, not a migration: `plots` stays saved but unused; `gardenRetired` is set once and
  pays back planted seeds and the bought plot and growth upgrades at frozen prices; `pens` is
  added; existing clouds read as Common.
- The guided opening becomes: catch, put a cloud in a pen, catch two more, collect Sunbeams.
  Quests "Harvest" and "Plant" become "Collect %d Sunbeams" and "Fill %d pens".
- Upgrades keep the net; plots and growth go (pens come from island levels). Garden visits become
  island visits. Island, upgrade, trade, visit and Nimbus UI lose their garden lines.
- Tests: the migration (refunds once, keeps everything else, rejects bad data), quests, intro.

**S4 Tow it home.**
- A caught cloud joins your collection at once (nothing is ever lost) and floats behind you on a
  rope until you reach your island, where it docks in the first empty pen. It earns only once
  docked. Up to 3 tows; later catches wait at home, earning nothing, until put in a pen.
- The towed model is server-made so other players see it. Epic and up tow a little slower.
- Respawn and portals keep the tow. Leaving puts towed clouds in the collection, not in pens.

**S5 Soft stealing and the pen lock.**
- Another player can hold a "Snatch" prompt on a cloud you are towing (1.5 s) or on an unlocked
  pen (3 s). They tow it to their island's visitor pen, where it earns for them for 3 minutes,
  then it floats back to your pen. You can take it back by touching it while it is towed.
- The owner sees "Sam borrowed your Legendary Candy Cloud! Back in 3:00".
- Pen lock: a button on your island locks your pens for 90 s, then a 120 s wait. New players
  (island level 1 and 2) are always locked.
- A setting "Let others snatch" (on by default): off means you can't snatch and can't be
  snatched, so a parent or a shy kid can opt out.
- Borrowing is not saved. If either player leaves, the cloud goes home at once.
- Tests: snatch rules (lock, opt-out, owner, range), the return timer, leave handling.

**S6 Fuse.** Three of the same cloud and tier fuse into one of the next tier (Secret is the top),
from the collection screen. Pure function in `Rarity.luau`, with tests.

**S7 Tune.** Island level prices, decor prices and net prices against the new per-second income,
using telemetry from a Studio session. Rebirth is a later decision, not in this plan.

**Art for Codex (handoff after S2).** Pen model (bottom pivot, a named `Pad` part), tier reveal
effects, and more cloud kinds per world. Claude ships stand-ins first, per D29.

**Edge cases.** A cloud in a pen can't be traded or put in a second pen (trade checks pens). A
snatched cloud can't be traded, fused or put in another pen until it returns. Full collection
still converts to fluff (unchanged). Pens never pay for a cloud the player no longer owns.
Offline pay is computed from `lastSeen` once on load.

### Codex adversarial review (2026-12-08, gpt-6.1-sol) and Ciel's calls

Verdict "needs-attention", five findings. All accepted; the slices above change as follows.

1. **Tiers lost in trades and gifts (high).** `Transfer` copies only type and variant. S1 adds
   `tier` to transfer bundles, their cleaning, refunds and grants, and trade offers group by type,
   variant and tier. Tests: a trade and an aborted-trade refund keep two tiers of one kind apart.
2. **Borrowed income counted twice (high).** One earning place per cloud: while borrowed, the
   owner's pen pauses (in memory) and only the borrower's visitor pen earns. The cloud returns
   before either player's final save (PenService settles on PlayerRemoving before DataService
   saves). A server crash loses both in-memory states; the owner's offline pay can then cover at
   most one loan (3 minutes of one cloud). That bound is accepted and written down. Tests: owner
   leaves, borrower leaves, both rejoin, and the total paid stays within the bound.
3. **Snatching the same cloud again and again (high).** A returned cloud is safe for 10 minutes.
   An owner can have at most one cloud borrowed at a time, and a player can hold at most one
   borrowed cloud. Turning "Let others snatch" off, by either player, ends a loan at once. Worst
   case: one cloud away 3 minutes in every 13. Tests: repeat snatches across lock cycles.
4. **Save version 2 strands players on old servers (high).** No version bump. `plots` stays in the
   save, unused (still validated, so an older build can still load it). `pens` and a
   `gardenRetired` flag arrive by reconcile, like `book` did. The refund pays once, when the flag
   is first set, at prices frozen in the refund code. An older build reading a newer save keeps
   working; it just ignores pens.
5. **Instant docking skips the walk home (medium).** A towed cloud docks only when you arrive home.
   Respawn and portals keep the tow (it re-attaches). You can tow up to 3; later catches wait at
   home and earn nothing until you put them in a pen. Leaving the game puts towed clouds in your
   collection, not in pens. Docking is checked on the server (your island's area, a free pen).
6. **Economy first (next steps).** S2 starts with `PenConfig` pacing targets and a Lune test that
   checks pen rates against island level costs and net prices (each level about 4 to 10 minutes of
   active play with typical pens), before any earnings are saved.

### After Master's choices

Per the working rules: Codex adversarial review of this plan, then slices of 20 files or fewer,
each with all checks and a Studio playtest. Codex owns new art (pens, tier effects, new cloud
kinds); Claude builds stand-ins first.

## 27. D32 Island maps: each Sky World stands on its own Codex map (Master 2026-12-08: "fix the models so they match each island", confirmed "Yes, the island maps")

**Today.** All five Sky Worlds stand on the same code-built ground: a 220-stud cylinder `Top`
(top face at y = 52), `Layer1`-`Layer4`, `Rim`, three `Isle_n`, `Bridges`, and a `Decor` folder of
300 to 500 visual-only parts (no tags, scripts or prompts). Critters, clouds and pets already match
each world. Codex made one map per world (`ServerStorage/CodexArtReview/<id>`, 101 to 144
MeshParts, about 118 x 106 studs, pivot at the surface centre, its own props, a `Spawn` and `Gate`
marker, and its own return-portal art). Codex's intake handoff gives the swap to Claude.

**Blocker (art, Codex).** The staged maps render as a pastel checkerboard (UVs span many palette
cells of texture 140194402961492). Handoff sent:
`~/CIEL/Claude/_handoffs/outbox/catch-a-cloud-world-map-textures-to-codex-2026-12-08.md`. The code
below works with today's models and picks up the fixed ones with no change.

### Design

1. **Asset contract.** A map is an optional template at `Templates/Maps/<WorldId>` (moved to
   ServerStorage by `Assets.init`, like every template). No map: the stand-in ground stays, as
   today. Moving the five staged maps there is a place edit and needs Master's yes to save.
2. **Fit (pure, `src/shared/MapFit.luau`, Lune tested).** Uniform scale so the map's long axis
   equals the live `Top` diameter (220 / 118 = about 1.86; uniform so props are not sheared). The
   map's pivot goes to the world pivot (the top centre of `Top`); then it is raised or lowered so
   the top of the `<id> surface` part sits on y = 52. Yaw stays as Codex modelled it.
3. **Swap (server, `src/server/WorldMaps.luau`, called by WorldService before it reads the
   worlds).** For each world with a map: clone, fit, parent to `World/Worlds/<id>/Map`. Make the
   stand-in `Top` invisible but keep it as the floor (scripts can't set CollisionFidelity, so the
   flat cylinder stays the walking surface everywhere critters, pads and portals already sit);
   make `Layer1`-`Layer4` and `Rim` invisible and not collidable; destroy `Decor`. Hide the map's
   own `Spawn`, `Gate` and `Return *` pieces: the live `Spawn` and `PortalHome/Gate` stay the real
   ones (the manifest says so, and the play spots are measured from them). Map props keep
   collisions as Codex set them, except flat or airy pieces on a no-collide list in
   `MapFit` (`Cloud fringe`, `Visitor trail*`, `Waterfall mist`, `Waterfall ribbon`, `Rainbow
   ribbon`, `Lagoon*`, `Skate pond`, `Constellation marker`, `Bubble glint`, `Impact foam`).
4. **Unchanged.** `Spawn`, `PortalHome`, `BounceCloud`, `Isle_n` (cloud roaming spots read their
   pivots), `Bridges`, critters, play pieces (`PlayConfig` offsets are from the world pivot,
   which does not move). The world's PrimaryPart stays `Top`, so `radius` and cloud spots are the
   same.

### Edge cases

- The map is an ellipse (220 x about 197 after scale) on a 220 circle: a strip at the north and
  south edges is floor with no map over it. Codex's `Cloud fringe` ring may cover it; check in
  screenshots. If not, add an invisible edge or ask Codex for a rounder rim.
- A critter, play piece or bounce cloud may land inside a map prop (a hut, terrace or tree).
  Found by screenshots per world; fixed by moving our piece's offset, never by editing Codex's
  model.
- A broken map (no `<id> surface`, no MeshParts) is skipped with one `[Assets]` warning, and the
  stand-in stays.
- Streaming: worlds are Atomic models, so the map streams with its world.

### Test

Lune: scale, raise and no-collide list in `MapFit`. Studio Play (maps copied into
`Templates/Maps` in Edit, unsaved): each world shows its map, the stand-in ground is hidden,
spawn and the home portal work, a catch, the bounce cloud, the world's play activity, critters
visible and not buried, no new console errors. Screenshots of all five. Checks: Lune, syntax,
StyLua, Selene.

## 28. D33 Island map colours (Master 2026-12-09: "I want you to fix the map textures and add it")

- Problem: the five Codex maps share one palette texture whose UVs span many cells, so each map renders as a pastel checkerboard.
- Fix: at map placement, `WorldMaps` clears each part's TextureID and applies a flat paint from `MapPaint` (pure, Lune-tested): colour, material, transparency per world and part base name, with a per-world default for unknown names.
- Files: new `src/shared/MapPaint.luau`, `tests/MapPaint.spec.luau`; changed `src/server/WorldMaps.luau`, `tests/run.luau`.
- Check: every map part name in the staged maps has its own entry; colours in range; parts stay visible; stripes alternate; in Play each world shows its own palette with no checkerboard and the D32 fit and collision are unchanged.

## 29. D34 Phone pass (Master 2026-12-09: "It's on, go" with the Device Emulator)

- Panels taller than a short phone screen pop in scaled to fit (`UiKit.popToFit`, `UiMath.fitScale`).
- The portal world card sits between the top toast and the bottom hint (`UiMath.fitBetween`).
- `ViewStore` holds the latest player view so screens that start listening late still draw (the blank portal card).
- Check: at 750x381 every panel is inside the screen, the card title is clear of the toast, the card has its text, no console errors.

## 30. D36 Personal islands and one big shared island (Master 2026-12-10: "Approve A1, B1 and C1")

Brief: https://claude.ai/artifact/JoK3kL7M8rM4xkRSZtSBb9. No save changes in any slice.

### Slice 1: homes only for players here (built)
- `WorldConfig.HideFreeHomes`: unowned homes wait in `ServerStorage/HiddenHomes`; `assign` brings
  one back (`ShownAt`), `release` evacuates visitors to the plaza, sets `Fading`, hides after
  `HomeFadeTime`. `WorldService.onHomeVisibility` lets CloudService hide each home's starter cloud.
- Client `HomeFadeController`: fade in with a sparkle, fade out, undo if the owner returns.

### Slice 2: travel (built, layout revised by Master 2026-12-10: portal ring round my island)
- Plaza button beside Go home in the Visit panel (`VisitPlaza`, `WorldService.toPlaza`).
- Each home is moved at runtime to `Worlds.homeSite` on `WorldConfig.HomeRing` (1050), out of sight.
- `HomePortals.build` rings each home with portal isles and bridges (`WorldConfig.HomePortals`):
  Plaza in front, the five Sky Worlds around, the back kept free. The plaza has a "My Island" gate.
- A fall near the plaza (`PlazaFallReach`) lands on the plaza, otherwise at home.
- Two-player test passed in Studio (2026-12-11): visiting, the My Island gate on a friend's ring,
  and a leaving owner's visitor sent to the plaza while the island fades and hides.

### Slice 3: the bigger plaza (built as stand-ins, waiting on Master's look)
- `PlazaBuilder` (server, at startup, never saved) grows the plaza to `WorldConfig.Plaza.radius`
  (100, about twice the old 70) round the old plaza, which stays as it is, and builds each zone's
  stand-in from `WorldConfig.Plaza.zones`. `Worlds.plazaProblems` checks the layout (Lune test).
- Dance Stage (tag `DanceStage`): standing on it shows a Dance button that plays the avatar's own
  default dances (`PlazaController`). Island of the Hour (tag `IslandShowcase`): the board names
  the best `IslandScore` in the server, Visit goes there. Gift Post (tag `GiftPost`): a meeting
  spot whose prompt opens the Visit list (gifts work from anywhere, D28d). Sky Market: four
  `ShopStall` stalls (Coils, Movement, Pets, Cosmetics) that open the Shop. Bounce Course: four
  jelly pads (BounceController, each hop aimed at the next) up to a 24-stud deck; no Glider needed.
- Roaming clouds and drops now use the whole grown plaza (`IslandRadius` grows to 100).
- Layout picture: /mnt/project-files/d36/grown-plaza-layout.png. Run in Studio Play 2026-12-11
  (plugin only): every zone works, the jelly climb lands on the deck. Codex art brief after his look.

# Catch the Cloud: Handoff

Last updated: 2026-12-07. Owner: Emile (GitHub `EBallard07`).
Repo: https://github.com/EBallard07/catch-the-cloud (private), branch `main`.
War Room Brief: https://claude.ai/artifact/LZYQf9mPGiiWfWiLzu3MZc
Decision log: `docs/DECISIONS.md` (the source of truth for what is approved).

## 1. The one rule that governs everything

Emile war-rooms every major decision before approving it.

- Build only what an approved phase and approved decisions cover. **Today that is Phase 0 and
  Phase 1 only** (both built). Phases 2 to 6 are **not approved**.
- Before any dependent work, present each major decision with options, tradeoffs, a
  recommendation and what depends on it, then **wait for Emile's explicit approval**.
  Silence, enthusiasm, or "finish the game" is not approval of a specific decision.
- Major decisions: scope or core loop, monetization and prices, currencies and progression,
  saving and player data, multiplayer rules, architecture, dependencies, external services,
  replacing existing work, anything that changes player value.
- Routine, reversible details inside an approved plan can go ahead. Record meaningful
  assumptions in `docs/DECISIONS.md`.
- Always separate approval for: publishing, public uploads, spending Robux, creating live
  marketplace products, destructive edits.
- After every approval, update `docs/DECISIONS.md` with Emile's exact words and approved scope.

## 2. Game in one paragraph

Cozy Roblox collection and decoration game. Players catch friendly clouds with a skill-based
net minigame, bring them to a floating home island, and use their Sunny, Rainy or Windy weather
to grow a garden. They decorate their home, collect cloud varieties, and join a cooperative
storm event. Bright, chunky low-poly look. Mobile first. All ages (proposed, D2).

## 3. Current state (end of Phase 1)

| Area | State |
| --- | --- |
| Code | Phase 0 setup + Phase 1 catch prototype on `main` (Rojo project, 17 Luau files) |
| Checks in repo | `rojo build` passes, StyLua clean, all files compile, 20 Lune unit tests pass |
| Not yet run | Selene lint with Roblox std, Luau strict type check, real-phone test |
| Studio | Built in Emile's place "Catch A Cloud" via the Studio MCP; playtest started cleanly (server starts, island and 7 clouds spawn, HUD loads, no game errors) |
| Catch minigames | **Never played end to end yet.** Ring and Track both need a real playtest |
| Saving | None (session-only cloud count). Phase 2 |
| Garden, storm, shop, art, sound | Not built |

### What Phase 1 contains

- Gray-box island built by `WorldService` (no assets), placeholder beacon, 6 plot markers,
  spawn pad, fall reset.
- One cloud type (Sunny): one easy starter cloud in front of spawn plus 6 roaming clouds.
  Cloud motion is deterministic from a seed (`CloudPath`), so the server validates range
  without streaming positions and clients animate locally.
- Two switchable catch styles (D15): **Ring** (tap when the shrinking ring hits the gold band)
  and **Track** (drag the net onto the wobbling cloud for 2.5 s).
- Server-authoritative catching (`CatchService`): single-use challenges, range checks,
  recent-timestamp checks, cooldowns, plausibility checks on drag samples (`CatchMath`).
- Caught cloud follows the player. Telemetry compares the styles and measures time to first
  catch (`Telemetry`, AnalyticsService custom events, server output summary every 2 min).

## 4. Setup

### Repo on Emile's Mac

Cloned at `~/Documents/catch-the-cloud`. Tools are pinned in `rokit.toml`
(Rojo 7.7.1, Selene 0.33.0, StyLua 2.6.0, Lune 0.11.2) but **not installed yet**.
Installing Rokit puts tools outside the project, so ask Emile first.

```
rokit install
rojo serve                      # then connect from the Rojo plugin in Studio
rojo build -o build/catch-the-cloud.rbxlx
lune run tests/run              # unit tests
lune run tests/syntax           # compile check
stylua --check src tests
selene generate-roblox-std && selene src
```

### Studio and MCP

- The Roblox Studio MCP is added to Claude Code at user scope as `Roblox_Studio`
  (`/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP`). Studio must be open with a place
  loaded and the MCP enabled in Studio's Assistant settings. MCP tools load only when a Claude
  Code session starts.
- The Studio MCP can create scripts and run code, but scripts cannot set `Lighting.Technology`.
- Studio's save tool saves to Roblox, not to a local file. A local file needs Emile to use
  File > Save to File As.
- The Studio copy was made by hand-copying scripts, so it can drift from the repo. Prefer
  `rojo serve` once Rojo is installed. The repo is the source of truth.

## 5. Decision status

| ID | Decision | Status | Approved scope or note |
| --- | --- | --- | --- |
| D1 | Core loop | **Approved** | Catch, home, grow, decorate, co-op storm; built in phases, catching first |
| D2 | Audience and maturity | Needs War Room | Proposed: all ages, core 9 to 14, Minimal or Mild label |
| D3 | First playable scope | **Approved** | Rundown slice; only Phases 0 and 1 approved to build so far |
| D4 | Currencies | Needs War Room | Proposed: one soft currency + cloud fluff, no premium currency |
| D5 | Saving and player data | Needs War Room | Proposed: session-locked ProfileStore, schema versions, capped offline growth |
| D6 | When to monetize | **Discussing** | Emile: "keep paid products because the goal is being optimized for revenue." No-products option rejected; timing (soft launch vs launch) open |
| D7 | Products and prices | Needs War Room | Must be war-roomed before any product work |
| D8 | Shop presentation | Needs War Room | Must be war-roomed before any shop UI |
| D9 | Multiplayer rules | Needs War Room | Prototype uses per-player catches as a config flag, not a decision |
| D10 | Event cadence | Needs War Room | Proposed: server-local storm every 15 to 20 min |
| D11 | Architecture | **Approved** | Rojo + private Git repo, services/controllers layout |
| D12 | Art pipeline | Needs War Room | Proposed: Studio parts + some Blender, modular kits |
| D13 | Dependencies and tools | **Approved** | Rojo, ProfileStore, a Luau test runner (Lune harness), Studio MCP, no third-party services |
| D14 | Publishing, ads, spending | Needs War Room | Separate approval at Phase 5 |
| D15 | Catch style | **Approved** | Prototype Ring and Track, keep the better one after playtests |

### Standing product rules (project instructions)

Keep catching, collecting, gardening and basic progression free. No paid random rewards,
misleading odds, hard progression walls or pressure prompts. Emile has set revenue as an
explicit goal; these rules still apply unless he changes them. If revenue ideas conflict with
them, raise it as a war-room decision instead of choosing.

## 6. Remaining phases (each needs approval before it starts)

| Phase | Goal | Decisions needed first | Gate to pass |
| --- | --- | --- | --- |
| 1 gate (now) | Playtest catching | None | 5+ testers say catching feels good; first catch within 10 s on mobile; pick Ring or Track (closes D15) |
| 2 Core loop | 3 cloud types, weather garden, soft currency, upgrades, saving with session locking | D4, D5 (and D2 for tone) | Loop playable end to end; data survives rejoin, server hop, forced shutdown, schema migration |
| 3 Storm and social | Shared island with personal plots, co-op storm, rewards | D9, D10 | 4 to 8 player storm test with no desync or exploits |
| 4 Art and polish | Original low-poly kits, cloud models, VFX, UI art, sound, tutorial | D12 | Mobile FPS targets met; tutorial funnel above 70% in tests |
| 5 Soft launch | Private test, then public with small ad budget, thumbnails, gameplay video | D14 | Day-1 retention, playtime and funnel reviewed before continuing |
| 6 Shop | Products, prices, placement, purchase handling | D6, D7, D8, plus separate approval to create live products | Purchases tested end to end in Studio and a private server |

Technical requirements that carry through all phases: server-authoritative state, validated
and rate-limited remotes, one `ProcessReceipt` handler that records each PurchaseId and saves
before returning `PurchaseGranted`, PolicyService gating where required, AnalyticsService
funnels (onboarding, economy, custom), mobile performance budgets (ShadowMap lighting,
CastShadow off on small parts, simple collision on decor). Re-check APIs against the current
Roblox Creator Hub docs before using them.

## 7. Known issues and loose ends

1. **The Studio place may be unsaved.** It was built in the open session. Emile needs to use
   File > Save to File As > `~/Documents/catch-the-cloud/build/catch-the-cloud-phase1.rbxl`
   (the folder is gitignored). Rebuilding from the repo with Rojo is always possible.
2. **Old SpawnLocation at the world origin** remains from the Baseplate template, with no
   floor under it. Players may spawn there, fall and respawn. Delete it in the Studio place
   (waiting on Emile's go-ahead).
3. **Lighting.Technology** must be set to ShadowMap by hand in Studio Properties (scripts
   can't set it). `default.project.json` sets it when built with Rojo.
4. Catch minigames not yet played end to end; Selene lint and strict type checking not yet run.
5. Track style has no gamepad support yet. Touch movement on the thumbstick may also move the
   Track reticle; check on a real phone.
6. A perfect Ring tap can be forged by an exploiter within the 0.4 s latency window. Accepted
   for a cozy non-competitive game; range, cooldowns and single-use challenges still apply.
7. Six of nine reference images were never viewed (bridge, net, cloud pet, home garden,
   weather plants, storm). Ask Emile to attach them before Phase 4 art.

## 8. Where things are

| Thing | Location |
| --- | --- |
| Code | `src/shared`, `src/server`, `src/client` (see README layout) |
| Tunable numbers | `src/shared/Config/CatchConfig.luau`, `CloudTypes.luau` |
| Tests | `tests/` (Lune) |
| Conventions | `docs/CONVENTIONS.md` |
| Playtest guide | `docs/PLAYTEST_PHASE1.md` |
| Decisions | `docs/DECISIONS.md` |
| This handoff | `docs/HANDOFF.md` |
| Paste-in prompt | `docs/CLAUDE_CODE_PROMPT.md` |

# Catch the Cloud: Handoff

Last updated: 2026-12-21 (old version: `docs/handoffs/archive/HANDOFF-2026-12-16.md`).
Owner: Emile (GitHub `EBallard07`). Repo `EBallard07/catch-a-cloud`, branch `main`.
Source of truth for approvals: `docs/DECISIONS.md`. Launch plan: decisions L1 to L8 (approved 2026-12-14).

## Rules that govern everything

- Build only what `docs/DECISIONS.md` approves. New major decisions (scope, money, prices,
  currencies, player data, multiplayer, architecture, dependencies, services) get options, a
  recommendation and Emile's explicit yes, recorded in his own words.
- Publishing, public uploads, spending Robux, creating live products, place saves and destructive
  edits each need their own yes.
- Server-authoritative state, remotes carry intent only, tunables in `src/shared/Config`, pure
  modules tested with Lune, mobile first (`docs/CONVENTIONS.md`).

## State (2026-12-21)

- Everything approved is built and merged through PR #48 (phone playtest fixes, W1 to W5) and #36
  (art intake folder). Main 89c0856: CI green, 429 Lune tests pass, syntax, StyLua and Rojo build
  pass.
- The experience is still private (Emile, 2026-12-21: "I have not gone public yet"). Testers play
  the private place; icon and thumbnails were uploaded by Emile.
- Go-public plan (L1 as changed 2026-12-16): 16+ audience first, free; all ages (age check, 2FA,
  1,000 R$ fee) after the phone test. Going public, the fee and each publish still need his yes.
- Snow Festival is live (20 Dec 08:00 UTC to 4 Jan 08:00 UTC). Passes on: 2x Sunbeams, VIP,
  Supporter Pack.
- W5 alpha flag: `DataConfig.AlphaCutoffUtc` is still Fri 2026-12-18 22:00 UTC. Every save that
  exists when the flag first ships is marked, so the stale date only misses testers whose first
  join falls between that ship and going public. It can never mark public players.

## Setup

- Mac clone `~/Documents/catch-the-cloud`; Rojo 7.7.1 serves it to Studio on port 34872. To test a
  branch, check it out there; Studio syncs live.
- Checks: `lune run tests/run`, `lune run tests/syntax`, `stylua --check src tests`,
  `rojo build -o build/catch-the-cloud.rbxlx` (`mkdir -p build` first). Selene runs only in CI.
- Studio MCP tools drive Play tests; screen captures with a camera override do not draw
  always-on-top billboards.

## Open items

1. Studio place saved 2026-12-21 as v194 "Release candidate (main 89c0856)" with every script
   matching main (smoke Play clean, tutorial shows). Not yet published: publishing needs Emile's yes.
2. PRs #46 and #47 (decision-log docs only) wait for Emile's merge.
3. The five new cloud types borrow recoloured models until Codex makes their own.
4. `World/FallReset` is missing in the place; the server builds a stand-in plane and warns.
5. Real purchase test with a second account, phone test, questionnaire (L8).

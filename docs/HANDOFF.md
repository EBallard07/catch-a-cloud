# Catch the Cloud: Handoff

Last updated: 2026-12-16 (old version: `docs/handoffs/archive/HANDOFF-2026-12-11.md`).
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

## State (2026-12-16)

- Merged through PR #44: overhaul D38 to D45, Cloud Kingdom D46 to D51, cloud sizes, new upgrades
  and the Sky Boutique D52 to D54, launch prices L6, Snow Festival L5, three launch passes L2.
- PR #45 (open): three cloud types in every world, a starter cloud that moves, the home tree off
  decor spot 2, a "what's next" guide (next level, next island and a beam over its gate), the
  retired garden's plant models removed.
- Launch target: Sun 2026-12-20 (PT). Publishing, the 1,000 R$ all-ages fee and creating the passes
  each still need Emile's yes. The real-phone test is the very last step.

## Setup

- Mac clone `~/Documents/catch-the-cloud`; Rojo 7.7.1 serves it to Studio on port 34872. To test a
  branch, check it out there; Studio syncs live.
- Checks: `lune run tests/run`, `lune run tests/syntax`, `stylua --check src tests`,
  `rojo build -o build/catch-the-cloud.rbxlx` (`mkdir -p build` first). Selene runs only in CI.
- Studio MCP tools drive Play tests; screen captures with a camera override do not draw
  always-on-top billboards.

## Open items

1. Done 2026-12-16: the five Sky World maps are in `Workspace/Templates/Maps` (place v188, saved,
   not published). Originals stay in `ServerStorage/CodexArtReview`; v187 is the rollback.
2. The five new cloud types borrow recoloured models until Codex makes their own
   (`Templates/Clouds/<Id>` replaces the borrowed look with no code change).
3. `World/FallReset` is missing in the place; the server builds a stand-in plane and warns.
4. Phone test, private-place test with friends, store page and questionnaire (L8).

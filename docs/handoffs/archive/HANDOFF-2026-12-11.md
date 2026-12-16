# Catch the Cloud: Handoff

Last updated: 2026-12-11 (overhaul D38 to D45 row added to section 3; sections 5 to 8 last refreshed 2026-12-09). Owner: Emile (GitHub `EBallard07`).
Repo: https://github.com/EBallard07/catch-a-cloud (public; the old name `catch-the-cloud` redirects), branch `main`.
War Room Brief: https://claude.ai/artifact/LZYQf9mPGiiWfWiLzu3MZc
Decision log: `docs/DECISIONS.md` (the source of truth for what is approved).

## 1. The one rule that governs everything

Emile war-rooms every major decision before approving it.

- Build only what approved decisions cover. **Today that is everything merged in PRs #2 to #10**
  (see section 5 and `docs/DECISIONS.md`). Robux products, publishing and D29's open items are
  not approved.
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

Cozy Roblox collection and decoration game. Players catch friendly clouds with a drag-the-net
minigame; every catch rolls a rarity tier. They tow clouds home to their floating island, where
cloud pens earn Sunbeams every second, decorate and level up the island, explore Sky Worlds,
trade and gift at the Grand Sky Plaza, and join the hub storm boss. Bright, chunky low-poly look.
Mobile first. All ages, core 9 to 14 (D2).

## 3. Current state (after PR #10, 2026-12-09)

Sections 3, 5 to 8 were refreshed on 2026-12-09. Everything below section 4 that still says
"Phase 1" in older wording is replaced by this section.

| Area | State |
| --- | --- |
| Code | Rojo project, 134 Luau files (plus ProfileStore in `src/server/Packages`), all decisions through D34 built and merged (PRs #2 to #10) |
| Checks | GitHub Actions "Checks" runs Lune tests, syntax, StyLua, Selene and a Rojo build on every PR and on `main`. All green on `main` at PR #10 (286 Lune tests) |
| Catching | Track for everyone (D15 closed in D27). Every catch rolls one of seven rarity tiers (D31) |
| Home | Home islands round the Grand Sky Plaza. Cloud pens pay Sunbeams every second (D31); the garden is retired |
| Saving | ProfileStore with session locking, schema versions and capped offline earnings (D5) |
| Worlds | Five Sky Worlds on Codex's island maps with their own colours (D25, D26, D32, D33), three playable islands (D30) |
| Social | Towing, soft stealing with a pen lock and an opt out, gifts, plaza trades, island visits, the hub storm boss (D27, D28, D31) |
| Shop | Sunbeam Sky Shop. The one Robux cosmetic (Sun Crown) is in config with product id 0, so it is off. Robux products, prices and shop placement (D6 to D8) are not approved |
| Phone | Panels fit a 750x381 landscape phone (D34). Not yet tested on a real phone |
| Overhaul (D38 to D45) | Built in PR #32: 220-stud home, Cloud Ranches on each Sky World, goal-unlocked gates, Go home button, 500-stud Plaza (Catch Field, obby, three minigames, ten Easter eggs), Inventory with 20 wearables, 8 companion pets (2 limited). Needs a Studio check and Codex art. Sky Boutique, paid pets, badges and event dates still need Emile |
| Not done | Phase 1 playtest gate with real testers, real two-player tests of trades, gifts and snatching, publishing (D14) |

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

`docs/DECISIONS.md` is the source of truth, starting with its "Status at a glance" table (added
in PR #11). In short, as of 2026-12-09:

- Approved: everything Emile merged in PRs #2 to #10 (his answer "Merges count as approval"),
  plus the decisions he approved in words (D1 to D5, D11, D13, D15, D25, D28b, D32 to D34).
- Not approved: Robux products, prices and shop placement (D6, D7, D8), the Sun Crown's price,
  D29's open items (Codex's one-island hub with a private My Island, Codex's Robux coils),
  and publishing, ads and spending (D14).
- Whether future merges count as approval was not asked. Ask before treating a merge that way.

### Standing product rules (project instructions)

Keep catching, collecting, pens and basic progression free. No paid random rewards,
misleading odds, hard progression walls or pressure prompts. Emile has set revenue as an
explicit goal; these rules still apply unless he changes them. If revenue ideas conflict with
them, raise it as a war-room decision instead of choosing.

## 6. What comes next (each needs Emile's approval before it starts)

| Step | Decisions needed first | Gate |
| --- | --- | --- |
| Playtest gate | None | 5+ testers, first catch within 10 s on a real phone, two testers aged 9 to 11 with a parent's consent (D21); soft stealing still feels kind |
| Two-player tests | None | Trades, gifts, snatching, take back and loans tested with two real players, no duplicated or lost clouds |
| Robux shop | D6, D7, D8, then a separate yes to create each live product | Purchases tested end to end in Studio and a private server |
| Soft launch | D14 | Day-1 retention, playtime and funnel reviewed before continuing |
| Later ideas | Their own war room | Rebirth ("Rainbow Reset"), weather mutations, music, localization, private servers |

Technical requirements that carry through: server-authoritative state, validated and
rate-limited remotes, one `ProcessReceipt` handler that records each PurchaseId and saves before
returning `PurchaseGranted`, PolicyService gating where required, AnalyticsService funnels,
mobile performance budgets. Re-check APIs against the current Roblox Creator Hub docs.

## 7. Known issues and loose ends

1. **The repo is public.** The developer code lives only in the place (`ServerStorage/DevCode`,
   D28a); `tools/DevCode.example.luau` shows the shape. Never commit the real code or
   limited-time codes.
2. **Studio place edits need their own yes to save** (D14). Codex's maps were staged in
   `ServerStorage/CodexArtReview`; D32 says moving them to `Templates/Maps` is a place edit.
3. **Selene can't run in a cloud container** (it can't fetch the Roblox API dump through the
   proxy). The Checks workflow runs it on every PR.
4. **A strict type check (luau-lsp) is not part of the checks.** A trial run on 2026-12-09
   reported about 670 messages, almost all from mixed-type tables and the old type solver;
   a sample found no real bugs.
5. **Snatching after a server crash** can pay an owner for at most one loan (3 minutes of one
   cloud), as accepted in PLAN.md section 26 (Codex finding 2).
6. A perfect catch can be forged by an exploiter within the latency window. Accepted for a
   cozy non-competitive game; range, cooldowns and single-use challenges still apply.
7. Track has no gamepad support yet; check touch movement against the Track reticle on a real
   phone.

## 8. Where things are

| Thing | Location |
| --- | --- |
| Code | `src/shared` (pure rules and config), `src/server/Services`, `src/client/Controllers` (see README layout) |
| Plan, slice by slice | `PLAN.md` (sections 13 to 29 cover D12 to D34) |
| Checks workflow | `.github/workflows/` |
| Tunable numbers | `src/shared/Config/` (one file per system: Catch, Pen, Rarity, Tow, Snatch, Economy, ...) |
| Tests | `tests/` (Lune) |
| Conventions | `docs/CONVENTIONS.md` |
| Playtest guide | `docs/PLAYTEST_PHASE1.md` |
| Decisions | `docs/DECISIONS.md` |
| This handoff | `docs/HANDOFF.md` |
| Paste-in prompt | `docs/CLAUDE_CODE_PROMPT.md` |

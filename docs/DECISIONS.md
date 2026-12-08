# Catch the Cloud: Decision Log

Last updated: 2026-12-07 (latest approval: D21, 2026-12-07; D22 built on Emile's instruction, awaiting his review)
Full brief: Catch the Cloud: War Room Brief (https://claude.ai/artifact/LZYQf9mPGiiWfWiLzu3MZc)

## Current approval state

Emile's exact words (2026-12-07): "keep paid products because the goal is being optimized for revenue. Approve Phase 0 and 1 with D1, D3, D11, D13 and D15."

**Approved scope:** Phase 0 (setup) and Phase 1 (catch prototype) only, using decisions D1, D3, D11, D13 and D15 as recommended in the brief. Phases 2 to 6 are not approved. All other decisions remain unapproved. Silence or enthusiasm is not approval.

Emile's exact words (2026-12-07 05:53 UTC), answering "Do you approve D2, D4 and D5 as recommended?" after the Phase 2 War Room: "Approve all three"

**Approved scope:** D2, D4 and D5 as recommended (Option A each; D5 with a 2 hour offline growth cap). This approves the decisions only. **Phase 2 itself is not yet approved** and needs its own yes before any Phase 2 build work starts. The Phase 1 gate's human playtests (5+ testers, first catch within 10 s on a phone, Ring vs Track pick) are still open.

Emile's exact words (2026-12-07 05:54 UTC), answering "Should we run the Phase 1 human playtests first, or start Phase 2 now?": "Start Phase 2"

**Approved scope:** start Phase 2 (core loop: 3 cloud types, weather garden, soft currency, upgrades, saving with session locking), built on D2, D4 and D5. Emile chose to start before the Phase 1 human playtests; those stay open and still decide Ring vs Track (D15). Per Emile's working rules, Phase 2 code waits for his OK on PLAN.md. Any new major decision found while planning (for example progression or plot ownership) goes back to him first.

Emile's exact words (2026-12-07 05:59 UTC), answering "Do you approve D9, D16 and D17 as recommended, plus the plan and the ProfileStore download, or do you want to discuss first?": "Approve all"

**Approved scope:** D9 Option A, D16 Option A, D17 Option A (see register), PLAN.md as committed in `63ecc77`, and downloading ProfileStore 1.0.3 (`ProfileStore.luau` plus LICENSE) from github.com/MadStudioRoblox/ProfileStore into `src/server/Packages/`. **Not covered:** turning on Studio API access and publishing a private test place (D14); both are asked separately at the gate.

Emile's exact words (2026-12-07 08:02 UTC), answering "Do you approve D12 Option A (models in the repo, Blender added piece by piece)?": "Approve D12 A"

**Approved scope:** D12 Option A, pulled forward from Phase 4. The world (islands, clouds, plots, plants and other visible elements) moves from code-built parts to model files kept in the repo and synced by Rojo; scripts clone and place them. Blender meshes replace pieces one at a time later. Milestone 4 continues meanwhile. **Not covered:** installing Blender, uploading any asset to Roblox (Studio 3D Importer or Open Cloud), creating Open Cloud API keys, or AI-generated 3D beyond concepts. Each needs its own yes. The conversion itself waits for Emile's OK on its plan (PLAN.md section 13).

Emile's exact words (2026-12-07 08:15 UTC), answering "Is the model plan (PLAN.md section 13) OK, and which snapshot method should it use?": "OK, option A"

**Approved scope:** PLAN.md section 13 as committed in `a28b93c`, snapshot method A: Emile saves the place to a local file (File > Save to File As, into the gitignored `build/` folder) before each snapshot; the place itself stays cloud-saved. Ciel builds the kit in Studio and switches the scripts to clone it. **Not covered:** saving the place to Roblox on Emile's behalf, installing Blender, any asset upload.

Emile's exact words (2026-12-07), answering "Do you approve D18 Option A (hand-placed world, editable in Edit mode)?": "Approve D18 A"

**Approved scope:** D18 Option A. The islands (Shared and Home_1 to Home_8) and the fall reset are placed in `Workspace/World` in the place, so Emile can see and edit them in Edit mode; WorldService finds and assigns them instead of cloning. Cloud and plant templates sit on a visible Templates shelf in Workspace that the server moves out of sight at startup and clones from. A helper copies Home_1 to the other homes while keeping their positions. Replaces the runtime island placement from D12/section 13 (the models stay Studio-built and snapshotted in `assets/`). The build waits for Emile's OK on its plan (PLAN.md section 14). **Not covered:** deleting the stray "Hello world" scripts or the default SpawnLocation in Workspace, and saving the place to Roblox; each needs its own yes.

Emile's exact words (2026-12-07), answering "Is the D18 plan OK to build, including the commit of about 34 files?": "Plan OK, build it"

**Approved scope:** PLAN.md section 14 as committed in `b7f21af`, including one commit of about 34 files (over the 20-file line). **Not covered:** deleting the stray scripts or default SpawnLocation, saving the place to Roblox, plugin installs.

Emile's exact words (2026-12-07), answering "For Blender (D19), which option should I use?": "B: MCP connector"

**Approved scope:** D19 Option B: connect Claude to Blender 5.3 through a Blender MCP connector to build and improve models, and keep what is learned as a reusable Blender-to-Roblox guide for Emile's other games. **Not covered (each needs its own yes, naming the action):** downloading the connector, installing its Blender add-on or its server, any change to Claude's settings (Emile makes that change himself under CIEL Law 1), uploading any mesh to Roblox, and replacing models in the place.

Emile's exact words (2026-12-07 18:34 UTC), answering "Do you approve D20 as the council recommends?" after the War Room on the first Blender model: "Approve D20"

**Approved scope:** D20 as recommended. Sunny is the first Blender model, then a plant, then a decor prop, the island last. Route A: export from Blender and import by hand with Studio's 3D Importer, into a scratch place first. Constraints: one evening timebox; an invisible anchor Part stays the PrimaryPart with one welded MeshPart at the centre pivot; vertex colors or one material, no SurfaceAppearance; low triangle count and Box collision; the startup check and tests pass unchanged; the Part version stays as a switch-back toggle; the .blend file, export script and an asset ID list are committed. No second model before the Phase 1 playtests; Milestone 5 stays the priority. The build waits for Emile's OK on its plan (PLAN.md section 15). **Not covered (each needs its own yes):** any upload to Roblox, choosing or creating the account or group that owns uploads, Open Cloud API keys, and replacing models in the place.

Emile's exact words (2026-12-07), answering "Is the Sunny plan (PLAN.md section 15) OK to build?": "Plan OK, build it"

**Approved scope:** PLAN.md section 15 as committed in `b150766`: the Blender build script, .blend and FBX export, the `PartArt`/`MeshArt` folders with the `CloudArt` switch, and its test. **Not covered:** the mesh upload through the 3D Importer and the choice of its owner (asked at the gate), saving the place to Roblox, pushing.

Emile's exact words (2026-12-07), answering "Who should own Sunny's mesh upload?": "My account"

**Approved scope:** meshes uploaded for this game are owned by Emile's personal Roblox account (not a group). **Not covered:** the upload itself, which still needs its own yes.

Emile's exact words (2026-12-07), answering "Do you approve uploading Sunny.fbx to your account with Studio's 3D Importer?" with the choice between importing it himself and the Roblox Studio MCP `rbx-import-asset` skill: "Use the MCP skill"

**Approved scope:** one upload of `art/export/Sunny.fbx` to Emile's account as a Model asset through the Roblox Studio MCP (`open_cloud_invoke`, Studio's own login, no API key), then inserting it, repairing scale, colour, rotation and anchoring, and placing the mesh in `Templates/Clouds/Sunny/MeshArt`. This changes D20's route from A (manual import) to the MCP upload for this mesh. **Not covered:** a second upload of the same file (a pending or failed moderation is waited out, not re-uploaded), image uploads beyond what the skill needs to repair this mesh, saving the place to Roblox, pushing.

Emile's exact words (2026-12-07), answering "Do you approve D21 as the council laid it out?" after the War Room on young-audience changes: "Approve D21"

**Approved scope:** D21 as the council laid it out. Emile completes the Content Ratings Questionnaire himself, answering honestly (default Roblox chat is on; planned paid products count). Slice 1, no new assets or uploads, in order: hide the Ring/Track toggle from players; fix the spawn camera and tree canopy (checked on a phone emulator); a beam and a "Tap the cloud!" line to the starter cloud, removed after the first catch; a simple fall reset (fade, move to the home pad, fade in, cancel any catch in progress, no death; fallback a near-zero respawn delay); a bigger CATCH button and prompt text only; a spawn timestamp so Telemetry logs spawn-to-first-catch beside join-to-first-catch; a gate test for each change. Done when a fresh player on a phone emulator catches within 10 s of spawn, with a screenshot and passing checks. Dropped: showing one currency first (every upgrade costs both). Rejected: purchase offers aimed at young players. Deferred to after the Phase 1 playtest (which must include at least two testers aged 9 to 11 with a parent's consent): sound (one free library chime, own yes), wider text and icon work, music. The build waits for Emile's OK on PLAN.md section 16. **Not covered:** any audio or image upload, saving the place to Roblox, pushing, the questionnaire itself (Emile's).

Emile's exact words (2026-12-07), answering "Is PLAN.md section 16 OK to build?": "Plan OK, build it". Answering "how should Phase 1 playtesters get Ring or Track so D15 can still be compared?": "Alternate by join (Recommended)"

**Approved scope:** PLAN.md section 16 as committed in `45765dc`, with the catch style assigned by join order (odd Ring, even Track; the server uses the assigned style for players without dev tools; the owner and Studio keep the switch). Checks, Studio phone-emulator playtest, local commits. **Not covered:** saving the place to Roblox, pushing, any upload.

Emile's exact words (2026-12-07): "the game still looks pretty boring right now make it more interesting", then, while Ciel was planning: "do not wait for me to answer each decision I will approve the final product or make changes then."

**Scope Ciel took from this (D22, decided by Ciel, not yet approved by Emile):** make the world look and feel more alive, with no change to rules, rewards, prices or saving. Ciel makes each design call, records it here and in PLAN.md section 17, and Emile approves or changes the finished result. No War Room was run, at Emile's instruction not to wait. **Still needs its own yes:** saving the place to Roblox (the island decoration lives in the place), any upload (images, sounds), pushing.

Emile's exact words (2026-12-07): "there isnt much to do. research the top 10 "catch a ___", "steal a ___", and Up-and-coming games on roblox to see what they do and take what relates to my game and add it." His standing instruction from D22 applies: "do not wait for me to answer each decision I will approve the final product or make changes then."

**Scope Ciel took from this (D23, decided by Ciel, not yet approved by Emile):** add the features the research found in most top games that fit a cozy, no-PvP cloud game: rare Golden and Rainbow clouds (the mutation idea), a server-wide call when a Rainbow cloud appears (the rush for a rare spawn, without stealing), and a Cloud Book collection with a one-time Sunbeam bonus per new entry (the index idea). Rejected: stealing (D9 no PvP, young audience), rebirth resets, stat-gated zones (D17 no hard walls), paid luck boosts (no paid random rewards). Weather events stay with D10. **Still needs its own yes:** saving the place, pushing, any paid product.

Standing rule: plan approval never covers publishing, spending Robux, creating live marketplace products, public uploads or destructive edits. Each needs its own explicit approval.

## Decision register

Status values: Needs War Room, Discussing, Approved by Emile, Deferred.

| ID | Decision | Options discussed | Recommendation | Unblocks | Status | Exact approved scope |
| --- | --- | --- | --- | --- | --- | --- |
| D1 | Core loop | A: catch, home, grow, decorate, co-op storm. B: catch-and-collect only. C: garden-first | A, built in phases, catching first | Everything | Approved by Emile | Option A core loop (catch, home, grow, decorate, co-op storm), built in phases with catching first |
| D2 | Audience and maturity | A: all ages, core 9 to 14, Minimal or Mild. B: 13+. C: 16+ | A | Art tone, UI, shop | Approved by Emile | Option A: all ages, core audience 9 to 14, aim for a Minimal or Mild maturity label. Applies to art tone, UI wording and shop rules. |
| D3 | First playable scope | A: rundown slice (1 island, short route, 3 clouds, garden, saving, 1 storm). B: catch-only test. C: larger | A, with an internal catch-only gate in Phase 1 | Phases 1 to 4 | Approved by Emile | Option A rundown slice, with Phase 1 as an internal catch-only gate. Only Phases 0 and 1 are approved to build now. |
| D4 | Currencies | A: one soft currency + cloud fluff, no premium currency. B: add premium currency. C: no currency | A | Economy, pricing | Approved by Emile | Option A: one soft currency plus cloud fluff (a material), no premium currency. Any Robux purchases buy items directly at a clear price. Names and amounts are Phase 2 tuning, not part of this approval. |
| D5 | Saving and player data | A: session-locked DataStore, schema versions, capped offline growth. B: no offline growth. C: full offline growth | A, 1 to 2 hour offline cap | Phase 2 | Approved by Emile | Option A with a 2 hour cap: session-locked saving with ProfileStore (approved in D13), versioned data with migrations, offline growth capped at 2 hours. ProfileStore's current API to be checked against official docs before use. |
| D6 | When to monetize | A: no paid products in slice. B: small cosmetic shop at soft launch. C: full shop at launch | A (or B for early revenue data) | Phase 6 | Discussing | Emile: "keep paid products because the goal is being optimized for revenue." Option A (no paid products) is rejected. Timing (B at soft launch vs C full shop at launch) is not yet chosen. |
| D7 | Products and prices | Cosmetics, decor, garden themes, convenience passes, supporter pack. Illustrative bands only: 25 to 150, 150 to 400, 100 to 400, 300 to 800 Robux | Decide after D6 | Phase 6 | Needs War Room | none |
| D8 | Shop presentation | A: shop building + button, never auto-opened. B: pop-up offers. C: HUD shop | A | Phase 6 UI | Needs War Room | none |
| D9 | Multiplayer rules | A: shared island, personal plots, non-exclusive catches, no PvP. B: private instances. C: competitive | A | Phases 2 to 3 | Approved by Emile (Phase 2 part) | Option A as refined for Phase 2: each player gets a small personal home island set around a shared cloud sky (6 to 8 players per server); catches stay non-exclusive (per player); no PvP. Storm co-op rules are still open for Phase 3. |
| D10 | Event cadence | A: server-local storm every 15 to 20 min. B: global schedule. C: player-triggered | A | Phase 3 | Needs War Room | none |
| D11 | Project architecture | A: Rojo + private Git, services/controllers. B: Studio-only Team Create | A | Phase 0 | Approved by Emile | Rojo plus private Git repo, services/controllers layout |
| D12 | Art pipeline | A: Studio parts + some Blender, modular kits. B: all Blender. C: AI 3D with cleanup | A (C for concepts only) | Phase 2 onward (pulled forward from Phase 4) | Approved by Emile | Option A: world elements become model files in the repo (Rojo synced), scripts clone them; Blender meshes added piece by piece. Installs, uploads and API keys need separate approval. |
| D13 | Dependencies, tools, external services | Rojo, ProfileStore, Luau test runner, Studio MCP server, third-party analytics | Rojo, ProfileStore, test runner; Studio MCP if Emile is comfortable; no third-party services | Phases 0 to 2 | Approved by Emile | Rojo, ProfileStore, a Luau test runner, no third-party services. Studio MCP server confirmed by Emile on 2026-12-07 ("use the Roblox mcp to create the game in roblox studio"). |
| D14 | Publishing, ads, spending | Private test, public release, ad budget | Separate approval at Phase 5 | Phase 5 | Needs War Room | none |
| D16 | Garden loop | A: plant a seed, assign a cloud of matching weather, real-time growth, harvest for currency. B: clouds at home produce currency, garden is decor. C: carry clouds and water plants by hand | A | Phase 2 garden | Approved by Emile | Option A: weather-matched plots, real-time growth (offline capped at 2 h per D5), harvest pays soft currency. Numbers are config placeholders tuned in playtests. |
| D17 | Progression and upgrades | A: short upgrade list (plots 3 to 6, net tiers, growth speed), no levels, all cloud types catchable from day one. B: player levels gate Rainy and Windy. C: areas unlocked with currency | A | Phase 2 upgrades | Approved by Emile | Option A: short upgrade list bought with soft currency and fluff, no levels, no content gated behind upgrades. Fluff anti-farm limits per PLAN.md. |
| D15 | Catch minigame style | A: timing ring tap. B: drag to track. C: hold-release meter | Prototype A and B, keep the better | Phase 1 | Approved by Emile | Prototype A (timing ring) and B (drag to track) in Phase 1, keep the better one after testing |
| D18 | Edit-mode world | A: hand-placed islands in Workspace, visible template shelf for clouds and plants, Home_1 copy helper. B: keep runtime build, add an Edit-mode preview that is thrown away | A | Editing the world by hand in Studio | Approved by Emile | Option A: islands and fall reset placed in Workspace/World and assigned by WorldService; cloud and plant templates on a visible shelf moved out of sight at startup; Home_1 copy helper. Plan in PLAN.md section 14 needs its own OK. |
| D19 | Blender connection | A: Blender Python scripts in the repo, run headless, no install. B: a Blender MCP connector (add-on plus server in Claude settings), live and interactive | A | Blender-made models for this and later games | Approved by Emile | Option B: a Blender MCP connector. Downloads, installs, settings changes and Roblox uploads each need their own yes. |
| D20 | First Blender model and route into Roblox | Model: Sunny cloud, a plant, the home island, or a decor prop. Route: A: export and import by hand with Studio's 3D Importer. B: upload by script through Open Cloud | Sunny first behind an invisible anchor Part, Route A, one evening timebox, playtests before a second model | Blender art in the game; the Blender-to-Roblox guide | Approved by Emile | Sunny first (then plant, prop, island), Route A, anchor Part plus one welded MeshPart, vertex colors, contracts and tests unchanged, Part version kept as a toggle, .blend and asset IDs committed. Uploads and upload ownership need their own yes. |
| D23 | Features from top catch-a, steal-a and rising games | A: Golden and Rainbow clouds, Rainbow call-out, Cloud Book with a one-time bonus. B: also passive income from shown clouds. C: stealing or rebirth | A | Catch rewards, save data (new `book` field), HUD | Built by Ciel on Emile's instruction, awaiting his review | Free random only, no paid luck. Variants never touch starter clouds. Bonuses are small and one-time. |
| D24 | More to do between and around catches | A: Sky Quests, Sun Drops, server-local Cloud Storm every ~8 min with a team goal. B: also fluff x2 in storms and bounce pads. C: daily login streaks | A | Rewards, save data (new `quests`, `questsDone`), HUD, D10 (storm cadence) | Built by Ciel on Emile's instruction, awaiting his review | Sets D10 as server-local storms about every 8 min (not 15 to 20) until Emile says otherwise. No pressure prompts, nothing paid, drops are per player (D9). |
| D25 | Sky Worlds and kid extras | Worlds: A: sky islands in the same server, opened with Sunbeams. B: separate places with teleports. C: theme swaps. Extras: bounce clouds and slides, cloud pet, critter hunt, dance pads | A, with cloud pet and critter hunt | A Sunbeam sink; save data (new `worlds`, `pet`, `critters`, `bookPages`); 4 new cloud types; Cloud Book pages; changes D17 | Approved by Emile | Emile approved PLAN.md section 20 ("Plan OK, build it"). He chose "Sky islands, same server (Recommended)", "Cloud pet follows you" and "Hide-and-seek critters". Built in slices A1, A2, B. Prices are placeholders (1,500 and 4,000 Sunbeams). Place saves need their own yes. |
| D22 | Make the world more interesting to look at | A: presentation only (sky and light, cloud sea, distant islands, living clouds, catch celebration, island decoration). B: new gameplay (rare clouds, events). C: both | A now; B stays with D10 and the playtests | Look and feel; phone performance | Built by Ciel on Emile's instruction, awaiting his review | No rule, reward or save changes. No uploads; built-in particle textures only. Place save needed for the island decoration. |
| D21 | Young-audience changes | A hide tester toggle, B gentle fall reset, C bigger text and icons, D guide to the starter cloud, E sound, F spawn camera, G one currency first, H content questionnaire (Emile) | H first; slice 1: A, F, D, simple B, CATCH text, spawn timer, gate tests; G dropped; sound and C after the kid playtest | Reaching players under 13; the Phase 1 playtest build | Approved by Emile | As in "Current approval state" (D21). Plan in PLAN.md section 16 needs its own OK. Uploads, place saves and pushes need their own yes. |

## Implementation assumptions (routine, within approved scope)

Recorded 2026-12-07 during Phase 0 and 1. None changes scope, player data, monetization or project structure beyond D11/D13.

- Test runner (D13): a minimal in-repo harness run with Lune (standalone Luau runtime, dev-only tool), testing pure modules. No package manager or test library added.
- Dev tools pinned in rokit.toml: Rojo 7.7.1, Selene 0.33.0, StyLua 2.6.0, Lune 0.11.2.
- ProfileStore is approved but not added yet: saving is Phase 2.
- Prototype catches are per player (catching doesn't remove the cloud for others). This is a config flag, not a D9 decision.
- Prototype telemetry uses Roblox AnalyticsService custom events only (no third-party services).
- Code lives in Emile's private repo EBallard07/catch-the-cloud (pushed 2026-12-07).
- Studio MCP server: confirmed 2026-12-07; used to build the place on Emile's Mac (no publishing).
- Dev tooling installed 2026-12-07 with Emile's yes: Rokit 1.2.0 ("Yes, install Rokit"), the four pinned tools above, and the Rojo Studio plugin ("Yes, install plugin"). Studio now syncs from the repo with `rojo serve`.
- Phase 1 cleanup (approved Phase 1 work) is in PR #1: the Track minigame ignores presses outside its panel, and the repo is formatted with StyLua.

## Proposed deferrals (not yet confirmed by Emile)

(Emile has said paid products stay in the plan; when and which ones is D6 to D8.) extra islands and cloud families; trading, gifting, friend visits, leaderboards; daily quests and streaks; cloud evolution or breeding; private servers, subscriptions, ads; localization beyond English.

## Project rules that apply to every decision

- Keep catching, collecting, gardening and basic progression free.
- No paid random rewards, misleading odds, hard progression walls or pressure prompts.
- Server-authoritative gameplay and purchase state; validated remotes; safe receipt handling (record PurchaseId, save, then PurchaseGranted).
- Original assets and branding; references guide shape, scale, lighting and composition only.
- Verify APIs against current official Roblox Creator Hub docs.

## Source notes (what was actually inspected, 2026-12-07)

- Project rundown and image links file: read in full.
- Reference images: 1, 7, 9 viewed; 2, 3, 4, 5, 6, 8 not reachable (captions only).
- Catch_the_Cloud_Video_Context.md: not found in project files.
- No existing Roblox project or repository exists.
- Roblox Context folder: 15 MP4s (14 unique). Reviewed by sampled frames and on-screen text only; audio not transcribed.
- YouTube: two named videos reviewed by full transcript (not watched); playlist of 11 reviewed by titles, 4 by transcript.
- Creator revenue claims (2,000,000 Robux, 1.3 billion Robux/year, $1,219,879, Net a Fish! dashboard numbers) are unverified.
- The "2,000,000 Robux" video advises 16+ targeting and "must buy" passes; both conflict with project rules and are not recommended.

## Change history

| Date | Change |
| --- | --- |
| 2026-12-07 | D25 built in three slices on branch claude/sky-worlds, all checks and Studio playtests passing (awaiting Emile's review; not pushed, place not saved). Choices made while building: a pet is saved as a cloud kind ("CottonCandy:Golden") instead of a uid, because the client view never carries uids; critters live in their own folder, Workspace/World/Critters/<worldId>, so the island snapshots stay untouched; the critter find range on the server is 12 studs (10 planned) to allow for lag; Candy Sky and Starry Night looks avoid every property the Cloud Storm changes. Still open: a real-phone frame-rate test with several players. |
| 2026-12-07 | Emile: "build the rest without askijng for approval I will approve at the end or make changes." Ciel builds slices A1, A2 and B of D25 without stopping; pushes and place saves still wait for his yes. |
| 2026-12-07 | Emile approved PLAN.md section 20 with the Codex review taken in ("Plan OK, build it"). Slice A1 build starts on claude/sky-worlds. |
| 2026-12-07 | Emile: "there isnt much to do in the game add different worlds and anything that would entertain kids." He chose "Sky islands, same server (Recommended)" and the extras "Cloud pet follows you" and "Hide-and-seek critters". Ciel wrote D25 and PLAN.md section 20 on branch claude/sky-worlds; it changes D17 (worlds opened with earned Sunbeams), so the build waits for his OK on the plan. |
| 2026-12-07 | D24 harvest and plant quests checked in Studio (the open item from the D24 playtest). Three free Sun Melons finished "Plant 3 seeds" (+20 Sunbeams) and a new quest rolled in; two Sunny clouds on two plots grew in about 120 s, two harvests paid 12 each and finished "Harvest 2 plants" (+30), replaced by "Collect 8 Sun Drops". Console showed only the Studio DataStore notice and three "rbxassetid://203785492 Asset type does not match" warnings; that id is not in the repo or in any Texture, Image, Mesh or Sound property in the place, so its source is unknown. |
| 2026-12-07 | D24 built and playtested in Studio. Three Sky Quests showed on join; a Sun Drop paid +1 Sunbeam and hid; a forced storm fixed its goal at 10 for one player; scripted Ring catches moved "Catch 6 clouds" and the storm bar together, the quest paid +25 and was replaced by a different quest, and clearing the storm paid +50 with the "Storm cleared!" bar (wallet 27 to 107, including a +5 book entry). Fixed in testing: lines starting with `(` were read as calls (QuestUI, DropService); the storm bar and quest list now sit under the banner line; the toast no longer leaves a gap. Codex reviewed the plan first (notes in PLAN.md section 19). 120 tests, syntax, StyLua, Selene and the Rojo build pass. Not verified: rain is faint in Studio's background render; harvest and plant quests not exercised in Studio (same code path as catches); phone layout. |
| 2026-12-07 | Emile: "there isnt much to do in the game. make it more fun". Ciel logged D24 (Sky Quests, Sun Drops, Cloud Storm) and PLAN.md section 19, on branch claude/more-to-do, under Emile's standing instruction to decide and let him review the result. |
| 2026-12-07 | Emile asked for a GitHub Actions workflow. Added `.github/workflows/checks.yml`: on pull requests, pushes to main and manual runs, it installs Rokit 1.2.0 from rojo-rbx's own script with the tools pinned in rokit.toml, then runs the Lune tests, syntax check, StyLua, Selene (generating roblox.yml first) and a Rojo build. The third-party setup-rokit action was not used, so the repo token stays with GitHub and rojo-rbx. Every step was run in a fresh clone on the Mac and passed. Not yet run on GitHub (needs a push). |
| 2026-12-07 | D23 built (Golden and Rainbow clouds, Rainbow call-out, Cloud Book) and playtested in Studio. Forced Rainbow and Golden clouds showed the glow, sparkles and the Rainbow pillar and banner. Scripted Ring catches paid Rainbow Rainy 15 fluff plus a 40 Sunbeam book bonus and Golden Sunny 3 fluff plus 15. The Cloud Book showed 2/9. Natural Golden clouds appeared on non-starter clouds and stayed within the cap of 2. 108 tests, syntax, StyLua, Selene and the Rojo build all passed. Code only, no place save needed. Phone frame rate not checked. |
| 2026-12-07 | Emile asked for research on top catch-a, steal-a and rising Roblox games and to add what fits. Ciel researched (Steal An Egg, Steal a Brainrot, Grow a Garden, Fish It!, Catch a Monster, Catch and Tame, Snipe For Animals, Throw An Egg Into Space), logged D23 and PLAN.md section 18, and started building. |
| 2026-12-07 | With Emile's yes ("Yes, save it"), Ciel saved the Studio place to Roblox (place version 39, a save, not a publish). It keeps the D22 island decoration (228 parts under `World/Shared/Decor/Extra`) and lighting; the D22 code lives in the repo (`205c2fd`). |
| 2026-12-07 | D22 built and playtested (`7fb26fd` and the next commit): pastel sky and light in `default.project.json`, cloud sea and far islands and sky clouds (`AmbienceController`, 251 client parts), clouds that bob and sparkle, multicolour catch confetti and a "+N fluff" that rises and holds about 1 s (`EffectsController`), island decoration placed in Studio by `tools/DecorateIsland.luau` (75 pieces, 228 parts, under `World/Shared/Decor/Extra`). Checked in play: a fall drops through the cloud sea and lands home alive; the confetti and text render; frame rate the same with and without the new pieces (Studio caps background rendering at 15, physics 60). Not checked: a real phone's frame rate. The decoration and lighting in the place are not saved to Roblox yet (needs Emile's yes). Awaiting Emile's review. |
| 2026-12-07 | Emile asked to make the game more interesting and said not to wait on each decision. Ciel logged D22 (presentation only) and PLAN.md section 17, and started building. |
| 2026-12-07 | With Emile's yes ("Yes, save it"), Ciel saved the Studio place to Roblox (place version 36, a save, not a publish). It keeps the deletion of the stray default SpawnLocation; D21 code lives in the repo (`d079d0b`). |
| 2026-12-07 | Emile chose "Try one more fix" for the camera after a fall. Debug logging showed the committed code already works: after a fall the camera set runs and holds (10 frames), and a fall triggered from the server shows the camera behind the player facing the starter cloud. The earlier failure was the test method: falls were triggered from a client script, and the Studio MCP resets the client camera around client calls. No code change. Full-screen fade and the beam after a fall also confirmed in play. |
| 2026-12-07 | D21 slice 1 built (local commit, not saved to Roblox, not pushed). Verified in Studio on an iPhone 17 Pro emulator: Ring/Track switch owner-only, styles by join order, spawn camera behind the player (root cause: the camera kept its shared-spawn angle and sat inside the home tree), beam to the starter cloud cleared by the first catch, falls send the player home without dying and cancel an open catch, 8 of 8 respawns on the pad, CATCH 140 px. Open: after a fall the camera keeps its old angle (stopped after two tries; the Studio MCP may reset the camera itself); the 10 s first catch needs a human tap. Ciel changed two details from the plan: Studio alone no longer shows the switch (owner only, so Studio test players see what players see), and the beam shows even when in range (the starter is already in range at spawn). |
| 2026-12-07 | Emile approved PLAN.md section 16 ("Plan OK, build it") and chose catch styles by join order ("Alternate by join (Recommended)"). Ciel corrected a War Room claim: the first-catch clock already starts at the first character spawn, not at join. |
| 2026-12-07 | War Room on young-audience changes (5 advisors, anonymous peer review, chairman; code checked: FirstCatchSeconds already logged from join, every upgrade costs both currencies, the style toggle is UI only). Emile approved D21 ("Approve D21"). Rating questionnaire is his step; slice 1 waits for the PLAN.md section 16 OK. |
| 2026-12-07 | Respawn bug: Studio's default `Workspace/SpawnLocation` at (0, 0.5, 0) sat under the shared island, and Roblox picked it on about half of spawns (3 of 6 in a test). Emile chose "Delete it (Recommended)"; deleted in Studio (not yet saved to Roblox). New startup check and test: any enabled SpawnLocation other than World/Shared/Spawn is reported. After: 8 of 8 respawns start on the island. |
| 2026-12-07 | With Emile's yes ("Yes, save it"), Ciel saved the Studio place to Roblox (place version 30, a save, not a publish) so the Sunny template with PartArt and MeshArt (asset 113309692284724) is kept. |
| 2026-12-07 | Emile approved one upload of Sunny.fbx to his account through the Studio MCP import skill ("Use the MCP skill"); route for this mesh changes from A to the MCP upload. |
| 2026-12-07 | Emile chose his personal account as the owner of uploaded meshes ("My account"). Sunny built in Blender and the CloudArt switch committed (`459dd40`). |
| 2026-12-07 | Emile approved PLAN.md section 15 ("Plan OK, build it"). Sunny build starts; the upload stays gated. |
| 2026-12-07 | War Room on the first Blender model (5 advisors, anonymous peer review, chairman; code checked: CloudVisualController only moves and scales the whole model). Emile approved D20 ("Approve D20"): Sunny first, Route A, one evening timebox. Upload ownership still open. |
| 2026-12-07 | D19 steps 1 and 2 done: blender_mcp v1.0.3 cloned to ~/CIEL/Claude/Repos/blender_mcp (`2cea8d5`, code reviewed: localhost only, no outbound network), add-on built (`mcp-1.0.3.zip`, 17,975 bytes) and installed and enabled in Blender 5.3. A community add-on (`mcp-for-blender` v2.2, used by ashen-grimoire) already listens on 9876, so with Emile's yes ("Yes, use 9877") the official add-on moved to port 9877. Registration as `blender-lab` is Emile's step. |
| 2026-12-07 | Emile approved D19 install steps 1 and 2 ("Approve steps 1 and 2"): clone projects.blender.org/lab/blender_mcp at v1.0.3 into ~/CIEL/Claude/Repos/blender_mcp (read before use) and install its add-on into Blender 5.3. Registering the server in Claude settings is Emile's own step. |
| 2026-12-07 | Emile chose D19 Option B ("B: MCP connector") for Blender 5.3. Install steps go to him one by one. |
| 2026-12-07 | With Emile's yes ("Yes, save it"), Ciel saved the Studio place to Roblox (place version 26, a save, not a publish) so the hand-placed D18 world is kept. |
| 2026-12-07 | D18 built: the world is hand-placed in `Workspace/World` (Shared, Home_1 to Home_8, FallReset) and the cloud and plant templates sit on a `Workspace/Templates` shelf moved to ServerStorage at server start. WorldService finds homes instead of placing them; contract checks (names, pivots, plots on their island) shared by the game and the tests; `tools/CopyHome.luau` added. Studio did not accept an undo waypoint from the MCP edit. Snapshot rebuilt in `assets/World` and `assets/Templates`. |
| 2026-12-07 | Emile approved the D18 plan, PLAN.md section 14, and the ~34-file commit ("Plan OK, build it"). |
| 2026-12-07 | Emile asked that everything be editable in Edit mode and approved D18 Option A ("Approve D18 A"). Plan goes in PLAN.md section 14. |
| 2026-12-07 | Studio's save dialog could not be driven remotely, so Emile chose the Luau export ("Export via Luau") for the first asset snapshot: Studio dump to JSON, Lune rebuild of `build/place.rbxl`, then `rojo syncback` into `assets/`. All 1,974 dumped values across 219 instances matched after the round trip. Contract test `tests/Assets.spec.luau` added. |
| 2026-12-07 | With Emile's yes ("Yes, save it"), Ciel saved the Studio place to Roblox (place version 21, a save, not a publish) so the Studio-built models in ServerStorage/Assets are kept. World switched to those models (7a77a9d). |
| 2026-12-07 | Emile approved PLAN.md section 13 with snapshot option A ("OK, option A"). Milestone 4 committed (a28b93c). |
| 2026-12-07 | Emile approved D12 Option A ("Approve D12 A"), pulled forward from Phase 4, after asking that clouds, islands and other elements be models rather than code and that Blender be used. Milestones 2 and 3 committed (64dc71e, 26236ae). |
| 2026-12-07 | Emile approved D9 (Phase 2 part), D16, D17, PLAN.md and the ProfileStore download ("Approve all"). Phase 2 build starts with milestone 1. |
| 2026-12-07 | Emile approved starting Phase 2 ("Start Phase 2"), ahead of the Phase 1 human playtests. Code waits on PLAN.md approval. |
| 2026-12-07 | Emile approved D2, D4 and D5 as recommended ("Approve all three"). Phase 2 itself still needs its own approval. |
| 2026-12-07 | Phase 1 cleanup: playtested both catch styles via the Studio MCP, fixed Track off-panel touches, formatted with StyLua, opened PR #1. Rokit, the pinned tools and the Rojo plugin installed with Emile's yes. |
| 2026-12-07 | Code pushed to EBallard07/catch-the-cloud. Emile confirmed the Studio MCP server (D13). |
| 2026-12-07 | Phase 0 and Phase 1 prototype built and committed locally. Gate review pending (Emile playtests). |
| 2026-12-07 | Emile approved Phase 0 and 1 with D1, D3, D11, D13, D15. D6 moved to Discussing (paid products stay; timing open). Revenue is now an explicit goal; project rules (no paid random rewards, pressure prompts or hard walls) still apply unless Emile changes them. |
| 2026-12-07 | Initial War Room Brief and register created. All decisions Needs War Room. No approvals. |

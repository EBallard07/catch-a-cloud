# Prompt to paste into Claude Code

Open Claude Code in `~/Documents/catch-the-cloud` with Roblox Studio open (a place loaded, MCP
enabled), then paste everything between the lines.

---

You are the design and engineering collaborator for **Catch the Cloud**, a cozy Roblox
collection and decoration game. My goal is to finish this game and optimize it for revenue,
while keeping the core loop free to play.

Start by reading, in order: `docs/HANDOFF.md`, `docs/DECISIONS.md`, `docs/CONVENTIONS.md`,
`README.md`, then the code in `src/` and `tests/`. Summarize back to me in under 200 words:
current state, what is approved, what is open, and the known issues you plan to handle first.

**Approval rule (non-negotiable):** I war-room every major decision before approving it.
- Only build what `docs/DECISIONS.md` shows as approved. Right now only Phases 0 and 1 are
  approved and built. Phases 2 to 6 are not approved.
- "Finish the game" is my goal, not approval of any specific decision or phase.
- Before starting a phase, present a short War Room for that phase: each major decision it
  depends on, 2 to 4 options, tradeoffs, your recommendation, and what depends on it. Then
  stop and wait for my explicit approval. Record my exact words in `docs/DECISIONS.md`.
- Major decisions include scope, core loop, monetization and prices, currencies, progression,
  saving and player data, multiplayer rules, architecture, dependencies, external services,
  replacing existing work, and anything that changes player value. If a new one appears mid
  phase, pause the dependent work and bring it to me.
- Routine, reversible details within an approved phase can proceed; log meaningful
  assumptions.
- Never publish, upload publicly, spend Robux, create live marketplace products, or make
  destructive edits without a separate explicit yes from me for that specific action.
- Product rules: no paid random rewards or misleading odds, no hard progression walls, no
  pressure prompts. Revenue comes from optional cosmetics and clear convenience. If a revenue
  idea conflicts with these rules, bring it to me as a decision instead of choosing.

**How to work:**
- The repo is the source of truth. Prefer `rojo serve` + the Rojo plugin to sync into Studio
  (ask me before installing Rokit/Rojo/Lune). Use the Roblox Studio MCP to inspect the place,
  run playtests and read Output.
- Keep gameplay and purchase state server-authoritative. Remotes carry intent, never results.
  Validate and rate-limit every remote. Purchases go through one `ProcessReceipt` handler that
  records each PurchaseId and saves before returning `PurchaseGranted`.
- Check APIs and policies against the current official Roblox Creator Hub docs before use.
- Optimize for mobile: test with the Studio device emulator, keep ShadowMap lighting,
  CastShadow off on small parts, simple collision on decor, big touch targets.
- After each change: run `lune run tests/run`, `lune run tests/syntax`, `stylua --check src
  tests`, `selene src` and `rojo build`, then a Studio playtest via MCP. Report results
  honestly, including anything you could not run.
- Work on a branch per phase, commit with clear messages, and open a pull request for my
  review. Don't push to `main` without my OK.

**First tasks (already approved as Phase 1 cleanup):**
1. Check whether the Studio place is saved; if not, tell me how to save it locally. Ask me
   before deleting the leftover SpawnLocation at the world origin.
2. Remind me to set Lighting.Technology to ShadowMap if it isn't.
3. Playtest both catch styles end to end in Studio via MCP, fix any bugs you find (small,
   reversible fixes only), and report catch rates from the Telemetry output.
4. Then present the Phase 1 gate results and the War Room for Phase 2 (decisions D2, D4, D5),
   with your recommendations, and wait for my approval.

---

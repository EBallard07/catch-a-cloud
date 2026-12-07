# Catch the Cloud: instructions for Claude

Read `docs/HANDOFF.md` and `docs/DECISIONS.md` before any work.

- Build only what `docs/DECISIONS.md` marks as approved. Present any new major decision
  (scope, monetization, prices, currencies, player data, multiplayer, architecture,
  dependencies, external services) with options, tradeoffs and a recommendation, then wait
  for Emile's explicit approval. Record his exact words in `docs/DECISIONS.md`.
- Never publish, upload publicly, spend Robux, create live products or make destructive edits
  without separate explicit approval for that action.
- Follow `docs/CONVENTIONS.md`: server-authoritative state, remotes carry intent only, tunables
  in `src/shared/Config`, pure modules testable with Lune, mobile-first performance.
- Checks: `lune run tests/run`, `lune run tests/syntax`, `stylua --check src tests`,
  `selene src`, `rojo build -o build/catch-the-cloud.rbxlx`.

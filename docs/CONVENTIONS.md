# Conventions

## Scope and approvals

- Build only what an approved phase and decision covers (see `DECISIONS.md`).
- A new major decision (scope, monetization, currencies, player data, multiplayer rules,
  architecture, dependencies, external services) pauses dependent work until Emile approves it.
- Publishing, spending Robux, creating live products and public uploads always need
  separate explicit approval.

## Server authority

- The server owns all gameplay state: clouds, catches, inventory, and later currency,
  garden and purchases.
- Remotes carry **intent** ("I tried to catch cloud 42 at time t"), never results
  ("give me a cloud"). Every remote handler validates types, ranges, timing and rate.
- Rules that both sides need (scoring, motion) live in pure modules in `src/shared`, so the
  client can draw exactly what the server will check.

## Code

- Luau with `--!strict` at the top of every module.
- Services (server) and controllers (client) expose `init()` for setup and `start()` for
  connecting events. Bootstraps call all `init`s, then all `start`s.
- Tunable numbers go in `src/shared/Config`, not inline.
- Pure modules (`Rng`, `CloudPath`, `CatchMath`) use no Roblox globals so Lune can test them.
  They load siblings with `if script then require(script.Parent.X) else require("./X")`.
- Format with StyLua (tabs, 110 columns). Lint with Selene.
- UI is built in code for now. Touch targets are at least 44 px. The main action button is
  thumb-reachable at the bottom right.

## Performance (mobile first)

- `CastShadow = false` on small or decorative parts. `CanCollide`/`CanTouch` off on
  anything players don't stand on.
- Lighting uses ShadowMap, not Future.
- Clouds animate on the client from a seed; the server doesn't stream positions.

## Git

- `main` holds working code. Use short branches per task.
- Commit messages: imperative summary line, then what and why.

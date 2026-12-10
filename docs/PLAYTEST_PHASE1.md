# Phase 1 playtest guide: catching

> Out of date since D27 (Track for everyone) and D31 (pens, towing, soft stealing). Use
> `docs/PLAYTEST.md` for current sessions. Kept for the history of the D15 Ring and Track test.

Goal of this phase: find out whether catching feels good on a phone, and which catch style
(Ring or Track) to keep (decision D15).

## Gate to pass (from the War Room Brief)

- 5 or more testers say catching feels good.
- First catch within 10 seconds of spawning, on mobile.

## How to run a session

1. Sync with `rojo serve` (see README) or open the built place file.
2. Test in Studio first with the device emulator (Test tab > Device) on a phone profile.
3. For real phones, publish to a **private** place only after Emile approves publishing (D14).
4. Ask each tester to play 5 minutes: 2 minutes on Ring, 2 on Track, then 1 on whichever
   they liked. Don't explain the controls beyond the on-screen hints.
5. Read the server output: it prints catch rates per style and each player's time to first
   catch every 2 minutes and when the server closes.

## Questions to ask each tester

1. Was it clear what to do in the first few seconds?
2. Which style was more fun: tapping the ring, or dragging to track? Why?
3. Did any catch feel unfair (you think you hit it, but it missed)?
4. Was anything hard to press or see on the phone?
5. Would you want to keep catching clouds for another 10 minutes?

## What to record

| Tester | Device | Time to first catch | Ring catch rate | Track catch rate | Preferred style | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| | | | | | | |

## Persona checks (can be done by Claude or a person)

- **Speedrunner:** spam the Catch button and taps. Expect cooldown messages, no errors.
- **Exploiter:** fire remotes with wrong types, old timestamps, or perfect fake drag data.
  Expect rejections, and no catches from far away.
- **Little kid:** tap everything everywhere. Nothing should break or get stuck.
- **Bored player:** stop after 30 seconds. Was the first catch already done by then?

## Tuning knobs

All in `src/shared/Config`: ring speed and band width per cloud type (`CloudTypes`), catch
range, grace time, track duration and pass rate (`CatchConfig`).

## Known prototype limits

- Gray-box art only; no garden, saving, storm, shop or sound.
- A perfect timing tap can be forged by an exploiter within the 0.4 s latency window. This is
  acceptable for a cozy, non-competitive game; the server still enforces range, cooldowns,
  single-use challenges and recent timestamps.
- Track style has no gamepad support yet (touch and mouse only).
- Catches are per player (catching doesn't take the cloud from anyone else). This is a
  prototype setting, not the D9 multiplayer decision.

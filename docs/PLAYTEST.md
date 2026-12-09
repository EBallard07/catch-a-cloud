# Playtest guide (after D34)

This replaces `PLAYTEST_PHASE1.md` for the game as it stands after PR #10. It covers the two
open gates in `docs/DECISIONS.md`: the Phase 1 playtest gate and the real two-player tests.
Nothing here needs publishing. A real-phone test needs a private place, and publishing one
needs Emile's separate yes (D14).

## Gates to pass

1. **Catching (Phase 1 gate, D21).** 5 or more testers say catching feels good. First catch
   within 10 seconds of spawning, on a real phone. At least two testers aged 9 to 11, each with
   a parent's consent.
2. **Two players (D27, D28, D31).** Trades, gifts, snatching, take back and loans tested with two
   real players. No cloud is duplicated or lost, and nobody ends up with Sunbeams they didn't earn.
3. **Kindness (D31).** Young testers who get a cloud borrowed still say the game feels friendly.

## How to run a session

1. Sync with `rojo serve` (see README) or open the built place file. Make sure the place has
   `ServerStorage/DevCode` if you want the Dev panel (D28a); testers should not have the code.
2. Studio first: Test tab > Device, a landscape phone profile (750x381 is the one D34 used).
   For two players: Test tab > Clients and Servers > 2 players.
3. Each tester plays 10 minutes with no help beyond the on-screen hints.
4. Read the server output. Every 2 minutes and at shutdown it prints a catch summary
   (`[Telemetry] catch summary`: started, caught, failed and why) and each player's time to
   first catch.

## Script: one player (10 minutes)

| Minute | What the tester should manage on their own | Watch for |
| --- | --- | --- |
| 0 to 1 | Catch the starter cloud in front of spawn | Time to first catch; did they find the Catch button? |
| 1 to 3 | Walk home with the cloud on its rope; it docks in a pen | Did they know where home is? Did the cloud follow through a respawn? |
| 3 to 5 | Catch two more, collect Sunbeams by stepping on a pen pad | Are the pen counters ("+3/s" and the Sunbeams waiting) clear? |
| 5 to 8 | Buy something: an island level, decor or a net | Did any price feel like a wall? |
| 8 to 10 | Go through a portal to a Sky World, catch a cloud there | Map looks right, no falling through, clouds reachable |

## Script: two players (15 minutes)

Do each step with both players watching their own screen. Before and after, note each player's
Sunbeams and cloud count from the island sign or the Cloud Book.

1. **Gift.** A gifts B one cloud and one decor. B taps No thanks once, then accept a second gift.
   Expect: a declined gift never leaves A; an accepted one leaves A and arrives at B once.
2. **Trade.** Both stand in the plaza Trade Circle. Offer, change the offer (Ready unticks and
   locks for 3 s), both Ready, both Confirm. Expect: items swap once.
3. **Trade, walk away.** Start a trade and have one player leave the circle before Confirm.
   Expect: "Someone left the Trade Circle", nothing moves.
4. **Snatch a towed cloud.** A catches a cloud and starts walking home. B holds Snatch on it.
   Expect: A sees who borrowed it and when it's back; B tows it home to the visitor pen.
5. **Take back.** Repeat 4, and A holds the "Take back" prompt on the borrowed cloud while B is
   still towing it.
   Expect: it goes back to A at once.
6. **Snatch from a pen.** B holds Snatch on A's pen (A's island level 3 or higher). Expect: A's
   pen shows "borrowed" and pauses; after the visit it floats home and A's pen earns again.
7. **Pen lock and safe islands.** A presses the lock button; B can't snatch for 90 s. A level 1
   or 2 island can never be snatched from.
8. **Opt out.** A switches the "Snatch: On" button to "Snatch: Off". Expect: any loan ends at once, and A can neither
   snatch nor be snatched.
9. **Leave mid-loan.** While B holds A's cloud, B leaves. Expect: the cloud goes home to A at
   once. Repeat with A leaving.
10. **Same cloud again.** Try to snatch a cloud that just came home. Expect: refused for 10 minutes.

## Questions to ask each tester

1. Was it clear what to do in the first few seconds?
2. Did any catch feel unfair (you think you got it, but it missed)?
3. Was anything hard to press or read on the phone?
4. When someone borrowed your cloud, how did that feel? Did you understand it would come back?
5. Would you play again tomorrow? What would you do first?

## What to record

| Tester | Age band | Device | First catch (s) | Caught / tried | Found home? | Borrow felt OK? | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| | | | | | | | |

For two-player runs, add before and after Sunbeams and cloud counts for both players at each
step, and any console errors.

## Persona checks (Claude or a person)

- **Speedrunner:** spam Catch, Collect and Snatch. Expect cooldown messages, no errors.
- **Exploiter:** fire remotes with wrong types, far-away pens, other players' slots, a Snatch
  with no hold first. Expect rejections.
- **Little kid:** tap everything everywhere. Nothing breaks or gets stuck.
- **Bored player:** stops after 30 seconds. Was the first catch already done?

## Tuning knobs

All in `src/shared/Config`: catching (`CatchConfig`, `CloudTypes`), pens (`PenConfig`), rarity
odds (`RarityConfig`), towing (`TowConfig`), snatching times and ranges (`SnatchConfig`), prices
(`IslandConfig`, `DecorConfig`, `UpgradeConfig`, `WorldConfig`). Prices are placeholders,
approved as built and tunable after playtests (decision log, open item 4).

## Known limits

- Track has no gamepad support yet.
- A perfect catch can be forged within the latency window (accepted; range, cooldowns and
  single-use challenges still apply).
- A server crash during a loan can pay the owner for at most one loan (PLAN.md section 26).

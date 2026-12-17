--!strict
-- D42 (Emile approved 2026-12-11): the massive Grand Sky Plaza's free things
-- to do: the obby, three minigames and ten Easter eggs. Everything is free;
-- rewards are small fluff amounts, capped per UTC day, plus two looks that are
-- earned and never sold. Placeholders, tuned in playtests. Where each zone
-- stands is in WorldConfig.Plaza; stand-in shapes until Codex makes the art.

local PlazaConfig = {
	-- one cap for every minigame and the daily obby clear together
	DailyFluffCap = 120,

	Obby = {
		-- the course runs along the obby zone's tangent, studs from its start
		checkpoints = 3, -- a fall on the course lands on the last one reached
		firstClearItem = "ObbyTrail", -- a free look, once
		dailyFluff = 25, -- each UTC day's first clear
		fallReach = 70, -- studs from the obby zone's centre that count as "on the course"
		minSeconds = 12, -- W3: a faster clear is not a real run, so it never sets the best time
	},

	Dash = {
		seconds = 60,
		orbs = 24, -- sun orbs round the track
		fluffPerOrb = 1,
		grace = 3, -- seconds of network slack on the finish
		minGap = 0.4, -- seconds a fair run needs between two orbs, at least
	},

	Toss = {
		period = 3, -- seconds the target ring takes to swing across and back
		window = 0.18, -- how close to the middle (0..1 of a half swing) counts as through the ring
		latency = 0.35, -- seconds back in time the server also checks (network delay)
		cooldown = 1.2, -- seconds between two tosses
		fluffPerHit = 2,
	},

	Puddle = {
		-- W3 (Emile approved 2026-12-17): a round starts whenever someone steps
		-- on the arena and none is running (was only every 600 s), and one
		-- player can play alone: stay on for soloSeconds.
		every = 600, -- seconds between rounds when nobody starts one (the old schedule)
		joinSeconds = 15, -- the call to join, before the round starts (was 20)
		restSeconds = 8, -- a pause after a round before the arena starts another
		callReach = 450, -- studs from the arena that hear the call to join
		soloSeconds = 45, -- one player wins by staying on this long
		soloPopEvery = 1.1, -- seconds between two puddles popping in a solo round
		soloFluff = 8,
		grid = 7, -- 7 x 7 tiles
		tile = 6, -- studs per tile
		popEvery = 0.9, -- seconds between two puddles popping
		maxSeconds = 75,
		winners = 3, -- the round ends when this many (or fewer) are left
		fluff = 15, -- each winner
		minPlayers = 1, -- W3: was 2
	},

	-- the ten hidden Easter eggs: where each sits from the plaza centre (angle
	-- in degrees, distance and height in studs; by a zone with `zone`, `out`
	-- studs further out and `side` degrees round; or on top of a named plaza
	-- part with `anchor`) and the Cloud Book hint.
	-- "Rainbow" has no spot: four players on the Dance Stage at once find it.
	Eggs = {
		{
			id = "SleepyCloud",
			-- tucked under the core's rim, found by peeking over the edge
			-- (playtest 2026-12-14: at dist 52 it sat inside the rock)
			angle = 12,
			dist = 247,
			y = -7.5,
			range = 14,
			hint = "Something small sleeps under the plaza.",
		},
		{
			id = "GoldenPigeon",
			-- on the beacon's orb, the tallest spot in the middle, found from
			-- its foot, looking up (playtest 2026-12-14: it floated in open air, out of
			-- reach). The angle spot is only a fallback if the beacon is gone.
			anchor = "BeaconOrb",
			range = 24,
			angle = 95,
			dist = 30,
			y = 34,
			hint = "Look up at the tallest spot in the middle.",
		},
		{
			id = "StallDoor",
			angle = 232,
			dist = 118,
			y = 1,
			hint = "One market stall has a door at the back.",
		},
		{ id = "Rainbow", hint = "Dance on the stage with three friends." },
		{
			id = "Bottle",
			anchor = "Pond",
			hint = "A bottle drifts in the Catch Field pond.",
		},
		{
			id = "TinyHat",
			angle = 170,
			dist = 246,
			y = 1,
			hint = "A tiny hat sits right on the plaza's edge.",
		},
		{
			id = "SunStone",
			zone = "Toss",
			out = 38,
			y = 0.6,
			hint = "A warm stone hides behind the Fluff Toss.",
		},
		{
			id = "MoonCookie",
			zone = "Dash",
			out = 66,
			side = 4,
			y = 0.6,
			hint = "Someone dropped a cookie off the Dash track.",
		},
		{ id = "StarSeed", anchor = "ObbyDeck", hint = "The obby's top deck holds a secret." },
		{ id = "Feather", zone = "Puddle", out = -44, y = 0.6, hint = "A soft feather by the puddle arena." },
	},
	EggRange = 10, -- studs from an egg a find is accepted (an egg's own `range` wins)
	EggsItem = "ExplorerHat", -- all ten found: a free look
	EggsTitle = "Sky Explorer", -- and a title on your name tag
	RainbowDancers = 4, -- players on the stage at once
}

return PlazaConfig

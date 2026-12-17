--!strict
-- Sky Quests, Sun Drops and the Cloud Storm (D24, PLAN.md section 19). All
-- placeholders, tuned in playtests. Change values here, not in code.

export type QuestDef = {
	id: string,
	event: string, -- "catch", "collect" (Sunbeams from pens), "pen" or "drop"
	cloudType: string?, -- catch quests: only this cloud type counts
	variant: string?, -- catch quests: only this variant counts
	world: string?, -- D25: only offered once this Sky World is open
	goal: number,
	reward: number, -- Sunbeams, paid once when the quest is done
	text: string, -- shown to the player; %d is the goal
}

local ActivityConfig = {
	Quests = {
		ActiveCount = 3, -- quests on screen at once
		PenMinutes = 2, -- D31 S7: a quest pays at least this many minutes of pen income
		Pool = {
			{ id = "catchAny", event = "catch", goal = 6, reward = 25, text = "Catch %d clouds" },
			{
				id = "catchRainy",
				event = "catch",
				cloudType = "Rainy",
				goal = 3,
				reward = 30,
				text = "Catch %d Rainy clouds",
			},
			{
				id = "catchWindy",
				event = "catch",
				cloudType = "Windy",
				goal = 2,
				reward = 40,
				text = "Catch %d Windy clouds",
			},
			{
				id = "catchGolden",
				event = "catch",
				variant = "Golden",
				goal = 1,
				reward = 45,
				text = "Catch a Golden cloud",
			},
			{
				id = "catchCandy",
				event = "catch",
				cloudType = "CottonCandy",
				world = "CandySky",
				goal = 3,
				reward = 35,
				text = "Catch %d Cotton Candy clouds",
			},
			{
				id = "catchStar",
				event = "catch",
				cloudType = "StarPuff",
				world = "StarryNight",
				goal = 2,
				reward = 45,
				text = "Catch %d Star Puffs",
			},
			{
				id = "catchMist",
				event = "catch",
				cloudType = "MistCloud",
				world = "RainbowFalls",
				goal = 3,
				reward = 55,
				text = "Catch %d Mist Clouds",
			},
			{
				id = "catchSnow",
				event = "catch",
				cloudType = "Snowflake",
				world = "SnowglobeHills",
				goal = 3,
				reward = 65,
				text = "Catch %d Snowflake Clouds",
			},
			{
				id = "catchCoral",
				event = "catch",
				cloudType = "CoralPuff",
				world = "BubbleBay",
				goal = 2,
				reward = 75,
				text = "Catch %d Coral Puffs",
			},
			{
				id = "collect",
				event = "collect",
				goal = 300,
				reward = 30,
				text = "Collect %d Sunbeams from pens",
			},
			{ id = "pen", event = "pen", goal = 2, reward = 20, text = "Put %d clouds in pens" },
			{ id = "drops", event = "drop", goal = 8, reward = 25, text = "Collect %d Sun Drops" },
		} :: { QuestDef },
	},
	Drops = {
		PerPlayer = 10, -- Sun Drops each player has on the shared island
		Value = 1, -- Sunbeams per drop
		RespawnSeconds = 40, -- a collected drop comes back somewhere else after this
		EdgeMargin = 10, -- studs kept clear of the island edge
		CollectRange = 10, -- the server pays only if the player is this close (lag allowance)
		MaxSpeed = 60, -- studs per second between two collects; faster is refused (teleports)
		TouchRange = 4.5, -- the client asks to collect at this distance
		HeightAboveGround = 2.5,
	},
	Storm = {
		-- D28e: the hub storm boss. The Storm King hangs over the plaza's
		-- StormArena; storm clouds circle it and every catch of one is a hit.
		EverySeconds = 8 * 60, -- about this long between storms (D10, Ciel's call)
		Jitter = 0.25, -- each wait is EverySeconds times (1 - Jitter) to (1 + Jitter)
		FirstDelaySeconds = 3 * 60, -- the first storm comes sooner, so new servers see one
		-- W2 (Emile approved 2026-12-17): shorter and harder. Was 120 s, 3 hits
		-- per player, at least 6.
		LastsSeconds = 75,
		HPPerPlayer = 5, -- hits needed per player in the server
		HPMin = 8,
		HPMax = 40,
		OrbitClouds = 6, -- storm clouds circling at once (a caught one comes back)
		OrbitRadius = 26, -- studs from the arena centre
		CloudHeight = 12, -- studs above the arena floor
		KingHeight = 34,
		CloudType = "Rainy", -- the model and the cloud a catch adds (stand-in until Codex's StormCloud)
		RespawnSeconds = 2,
		-- W2: a win pays Reward + RewardPerHit per hit (the per-hit part capped at
		-- RewardHitCap), and the top hitter (ties too) gets TopHitterBonus more.
		-- Was a flat 60 Sunbeams + 20 fluff.
		Reward = 90, -- Sunbeams to each player who hit the King, when it is driven off
		RewardFluff = 25,
		RewardPerHit = 10,
		RewardHitCap = 100,
		TopHitterBonus = 0.5,
		-- W2: storm clouds are harder to net than their Rainy look suggests
		TrackDifficultyMult = 1.35,
		TrackHitMult = 0.85,
		-- W2: lightning. Every `every` seconds the King marks `strikes` circles
		-- (one on a random player near the arena, the rest at random) for `warn`
		-- seconds, then strikes: anyone inside is stunned for `stun` seconds (no
		-- catching, the catch in progress ends, feet stuck).
		Lightning = { every = 5, strikes = 2, warn = 1.3, radius = 7, stun = 1.5, reach = 60 },
		-- W2: when the King wins, the storm clouds caught in that fight blow away
		-- (not ones already put in a pen). Saved Sunbeams are never taken.
		LossTakesFightClouds = true,
		PrizeChance = 0.25, -- chance per win of the storm-only Storm Aura, for players without one
		Prize = "StormAura",
	},
}

return ActivityConfig

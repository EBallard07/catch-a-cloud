--!strict
-- What the island buildings do (D37, Emile approved option A on 2026-12-11).
-- The ladder itself (which level builds what) is IslandConfig.Buildings; the
-- pen buildings (Pen Barn, Upper Tier, the Palace's hold) are in PenConfig.
-- Every number is a placeholder, tuned from the playtest.

local BuildingConfig = {
	-- level 2: a free cloud drifts onto your island now and then; only you can catch it
	Nursery = {
		everySeconds = 600,
		staysSeconds = 600, -- it drifts away if nobody catches it
		types = { "Sunny", "Rainy", "Windy" },
		distance = 12, -- studs out from the home top's centre, over the island
		height = 9,
	},
	-- level 3: a cloud about to turn Golden or Rainbow in your world is shown early
	Telescope = { leadSeconds = 20 },
	-- level 5: fluff made over time, tapped at the pond to collect
	FluffPond = { everySeconds = 300, max = 30, reach = 14 },
	-- level 7: storms warn you early; you earn more for driving the Storm King off
	WeatherVane = { warnSeconds = 60, rewardMult = 1.25 },
	-- level 9: a fuse may give one of its three clouds back
	Workshop = { refundChance = 0.1 },
	-- level 10: once a UTC day when your save loads; minutes of pen income, at least the floor
	SkyPalace = { chestPenMinutes = 10, chestSunbeams = 1000, chestFluff = 40, title = "🏰 Palace" },
}

return BuildingConfig

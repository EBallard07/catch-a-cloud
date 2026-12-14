--!strict
-- Cloud pens (D31 S2, PLAN.md section 26): clouds placed in pens on your
-- island earn Sunbeams every second. A cloud's rate is its world's base rate
-- times its rarity tier and its Golden or Rainbow multiplier. A pen holds what
-- it made, up to HoldSeconds of its rate, until you step on its pad; that hold
-- is also the offline cap (inside D5's two hours). Placeholders, tuned from
-- telemetry; tests/Pens.spec checks the pacing against island levels.

local PenConfig = {
	-- pens open per island level (index = level); the Extra Pen pass adds one
	PensByLevel = { 2, 3, 4, 4, 5, 5, 6, 6, 6, 6 },
	-- one per plot spot on the home island: Plot_1 to Plot_6 are hand-placed;
	-- the 7th opens only with the Extra Pen pass (D7, RobuxConfig.MaxExtraPens)
	MaxPens = 7,
	-- where spots past the sixth sit, from the home island's pivot (studs; the
	-- top is a 36-stud disc). Clear of the plots, the visitor pen, the tree,
	-- the spawn pad and the decor slots; a placed Plot_7 replaces it.
	ExtraPlotSpots = { { -13, 0.2, 4.5 } },

	-- Sunbeams per second for a Common, Normal cloud from each world
	BaseRate = {
		Meadow = 1,
		CandySky = 3,
		StarryNight = 6,
		RainbowFalls = 10,
		SnowglobeHills = 16,
		BubbleBay = 25,
	} :: { [string]: number },

	-- income multipliers for the timed variants (D23)
	VariantIncome = { Golden = 2, Rainbow = 4 } :: { [string]: number },

	HoldSeconds = 3600, -- a pen stops filling after an hour of its rate
	-- D37 island buildings (IslandConfig.Buildings; tests check the levels match):
	-- the Pen Barn (level 4) and the Sky Palace (level 10) hold longer
	HoldSteps = { { level = 4, seconds = 7200 }, { level = 10, seconds = 10800 } },
	-- the Upper Tier (level 8): Golden and Rainbow clouds in pens earn more
	VariantBoost = { level = 8, mult = 1.25 },
	CollectRange = 14, -- studs from the pad's centre a collect is accepted

	-- D39 (Emile approved 2026-12-11): a Cloud Ranch on every Sky World, one row
	-- of pens per player (the row matches their home slot). Ranch pens open with
	-- their world, are safe from snatching, and a cloud from that world earns
	-- homeBonus more there. Save keys "<WorldId>:<n>". Stand-in art until Codex.
	Ranch = {
		worlds = { "CandySky", "StarryNight", "RainbowFalls", "SnowglobeHills", "BubbleBay" },
		pens = 2, -- per player per world
		homeBonus = 0.25,
		rows = 8, -- one per home slot
		distance = 58, -- studs from the world's centre, on the side away from its spawn
		rowStep = 10, -- studs between rows (front to back)
		columnStep = 18, -- studs between the two columns of rows
		penStep = 7, -- studs between the two pens of a row
	},
}

return PenConfig

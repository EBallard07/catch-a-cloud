--!strict
-- Cloud pens (D31 S2, PLAN.md section 26): clouds placed in pens on your
-- island earn Sunbeams every second. A cloud's rate is its world's base rate
-- times its rarity tier and its Golden or Rainbow multiplier. A pen holds what
-- it made, up to HoldSeconds of its rate, until you step on its pad; that hold
-- is also the offline cap (inside D5's two hours). Placeholders, tuned from
-- telemetry; tests/Pens.spec checks the pacing against island levels.

local PenConfig = {
	-- pens open per island level (index = level); at most MaxPens
	PensByLevel = { 2, 3, 4, 4, 5, 5, 6, 6, 6, 6 },
	MaxPens = 6, -- one per hand-placed plot spot on the home island (Plot_1 to Plot_6)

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
	CollectRange = 14, -- studs from the pad's centre a collect is accepted
}

return PenConfig

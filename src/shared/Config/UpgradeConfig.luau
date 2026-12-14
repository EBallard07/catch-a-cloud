--!strict
-- Upgrades (D17): bought with Sunbeams and fluff. D31 retired the garden, so
-- the plots and growth upgrades are gone (their cost was refunded once, see
-- DataSchema); the net remains and adds Luck for rarer clouds. Placeholders.

export type Tier = { sunbeams: number, fluff: number, effect: number, luck: number?, shown: string? } -- luck: D31 rarity odds; shown: D53 how the panel words the effect
export type Upgrade = {
	id: string, -- matches the key in the save's `upgrades` table
	displayName: string,
	describe: string, -- shown under the name; %s is the next tier's effect
	order: number,
	tiers: { Tier }, -- tier n is bought at level n - 1
}

local UpgradeConfig: { [string]: Upgrade } = {
	net = {
		id = "net",
		displayName = "Better net",
		describe = "Catch window x%s, more rare clouds",
		order = 1,
		-- effect: multiplier on the Track net (hit radius)
		-- luck (D31): multiplies every rarity weight above Common
		tiers = {
			-- D31: priced against pen income (IslandConfig level prices)
			{ sunbeams = 1000, fluff = 15, effect = 1.15, luck = 1.5 },
			{ sunbeams = 20000, fluff = 45, effect = 1.3, luck = 2.2 },
			{ sunbeams = 150000, fluff = 100, effect = 1.45, luck = 3 },
			{ sunbeams = 600000, fluff = 200, effect = 1.55, luck = 4 },
			{ sunbeams = 2000000, fluff = 350, effect = 1.65, luck = 5 },
		},
	},
	-- D53 (Emile approved 2026-12-14: "Approve as recommended"): four more
	-- tracks next to the net. None changes snatching, pen locks or take back,
	-- and none is sold for Robux. Sunbeam prices from the L6 table Emile
	-- approved on 2026-12-14; fluff costs are placeholders.
	steady = {
		id = "steady",
		displayName = "Steady Hands",
		describe = "Clouds wobble %s less while you catch them",
		order = 2,
		-- effect: share of the Track wobble taken away (Sizes.trackTuning caps it)
		tiers = {
			{ sunbeams = 600, fluff = 10, effect = 0.06, shown = "6%" },
			{ sunbeams = 8000, fluff = 25, effect = 0.12, shown = "12%" },
			{ sunbeams = 60000, fluff = 60, effect = 0.18, shown = "18%" },
			{ sunbeams = 300000, fluff = 120, effect = 0.24, shown = "24%" },
			{ sunbeams = 1000000, fluff = 220, effect = 0.3, shown = "30%" },
		},
	},
	tow = {
		id = "tow",
		displayName = "Tow Rope",
		describe = "Tow %s clouds home at once",
		order = 3,
		-- effect: extra clouds on the rope on top of TowConfig.Max
		tiers = {
			{ sunbeams = 800, fluff = 10, effect = 1, shown = "4" },
			{ sunbeams = 10000, fluff = 30, effect = 2, shown = "5" },
			{ sunbeams = 80000, fluff = 70, effect = 3, shown = "6" },
			{ sunbeams = 400000, fluff = 140, effect = 4, shown = "7" },
			{ sunbeams = 1200000, fluff = 260, effect = 5, shown = "8" },
		},
	},
	polish = {
		id = "polish",
		displayName = "Pen Polish",
		describe = "Pens earn x%s Sunbeams",
		order = 4,
		-- effect: multiplier on every pen's income (earned, never sold)
		tiers = {
			{ sunbeams = 2000, fluff = 20, effect = 1.1, shown = "1.1" },
			{ sunbeams = 25000, fluff = 50, effect = 1.2, shown = "1.2" },
			{ sunbeams = 150000, fluff = 100, effect = 1.3, shown = "1.3" },
			{ sunbeams = 600000, fluff = 200, effect = 1.4, shown = "1.4" },
			{ sunbeams = 2000000, fluff = 380, effect = 1.5, shown = "1.5" },
		},
	},
	sense = {
		id = "sense",
		displayName = "Cloud Sense",
		describe = "See big clouds up to %s studs away",
		order = 5,
		-- effect: studs within which Big, Giant and King clouds show a marker
		tiers = {
			{ sunbeams = 500, fluff = 8, effect = 150, shown = "150" },
			{ sunbeams = 6000, fluff = 20, effect = 220, shown = "220" },
			{ sunbeams = 50000, fluff = 50, effect = 320, shown = "320" },
			{ sunbeams = 250000, fluff = 100, effect = 450, shown = "450" },
			{ sunbeams = 800000, fluff = 200, effect = 650, shown = "650" },
		},
	},
}

return UpgradeConfig

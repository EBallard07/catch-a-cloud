--!strict
-- Upgrades (D17): a short list bought with Sunbeams and fluff, no levels, and
-- nothing gated behind them (every cloud type and plant works without any
-- upgrade). All numbers are placeholders, tuned in playtests.

export type Tier = { sunbeams: number, fluff: number, effect: number, luck: number? } -- luck: D31 rarity odds
export type Upgrade = {
	id: string, -- matches the key in the save's `upgrades` table
	displayName: string,
	describe: string, -- shown under the name; %s is the next tier's effect
	order: number,
	tiers: { Tier }, -- tier n is bought at level n - 1
}

local UpgradeConfig: { [string]: Upgrade } = {
	plots = {
		id = "plots",
		displayName = "More plots",
		describe = "Unlocks garden plot %s",
		order = 1,
		-- effect: the plot number this tier unlocks
		tiers = {
			{ sunbeams = 30, fluff = 10, effect = 4 },
			{ sunbeams = 90, fluff = 30, effect = 5 },
			{ sunbeams = 220, fluff = 70, effect = 6 },
		},
	},
	net = {
		id = "net",
		displayName = "Better net",
		describe = "Catch window x%s, more rare clouds",
		order = 2,
		-- effect: multiplier on the Track net (hit radius)
		-- luck (D31): multiplies every rarity weight above Common
		tiers = {
			{ sunbeams = 20, fluff = 15, effect = 1.15, luck = 1.5 },
			{ sunbeams = 70, fluff = 45, effect = 1.3, luck = 2.2 },
			{ sunbeams = 180, fluff = 100, effect = 1.45, luck = 3 },
		},
	},
	growth = {
		id = "growth",
		displayName = "Faster growth",
		describe = "Plants grow x%s faster",
		order = 3,
		-- effect: multiplier on garden growth speed
		tiers = {
			{ sunbeams = 40, fluff = 10, effect = 1.25 },
			{ sunbeams = 120, fluff = 35, effect = 1.5 },
			{ sunbeams = 300, fluff = 80, effect = 1.75 },
		},
	},
}

return UpgradeConfig

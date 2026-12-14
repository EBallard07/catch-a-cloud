--!strict
-- Upgrades (D17): bought with Sunbeams and fluff. D31 retired the garden, so
-- the plots and growth upgrades are gone (their cost was refunded once, see
-- DataSchema); the net remains and adds Luck for rarer clouds. Placeholders.

export type Tier = { sunbeams: number, fluff: number, effect: number, luck: number? } -- luck: D31 rarity odds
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
}

return UpgradeConfig

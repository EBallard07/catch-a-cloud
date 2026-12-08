--!strict
-- Rarity tiers (D31 S1, PLAN.md section 26): every catch rolls one. A tier
-- multiplies what a cloud earns in a pen and the fluff its catch pays. The
-- net's Luck multiplies every weight above Common, so a better net shifts
-- the odds upward. All placeholders, tuned from telemetry.

local function rgb(r: number, g: number, b: number): Color3?
	-- Color3 does not exist under Lune tests; config stays loadable there.
	if Color3 then
		return Color3.fromRGB(r, g, b)
	end
	return nil
end

export type Tier = {
	id: string,
	displayName: string,
	weight: number, -- relative chance before Luck
	income: number, -- times the cloud's base pen rate
	fluff: number, -- times the cloud's catch fluff
	callout: boolean, -- tell the whole server
	bigReveal: boolean, -- the long reveal card
	color: Color3?,
}

local RarityConfig = {
	-- lowest first; Order[1] is the tier a cloud has when its save says nothing
	Order = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" },
	Tiers = {
		Common = {
			id = "Common",
			displayName = "Common",
			weight = 600,
			income = 1,
			fluff = 1,
			callout = false,
			bigReveal = false,
			color = rgb(225, 232, 240),
		},
		Uncommon = {
			id = "Uncommon",
			displayName = "Uncommon",
			weight = 250,
			income = 2,
			fluff = 1,
			callout = false,
			bigReveal = false,
			color = rgb(120, 220, 120),
		},
		Rare = {
			id = "Rare",
			displayName = "Rare",
			weight = 100,
			income = 5,
			fluff = 2,
			callout = false,
			bigReveal = false,
			color = rgb(90, 160, 255),
		},
		Epic = {
			id = "Epic",
			displayName = "Epic",
			weight = 40,
			income = 12,
			fluff = 3,
			callout = false,
			bigReveal = true,
			color = rgb(180, 110, 255),
		},
		Legendary = {
			id = "Legendary",
			displayName = "Legendary",
			weight = 9,
			income = 30,
			fluff = 5,
			callout = false,
			bigReveal = true,
			color = rgb(255, 190, 60),
		},
		Mythic = {
			id = "Mythic",
			displayName = "Mythic",
			weight = 0.9,
			income = 80,
			fluff = 8,
			callout = true,
			bigReveal = true,
			color = rgb(255, 90, 140),
		},
		Secret = {
			id = "Secret",
			displayName = "Secret",
			weight = 0.1,
			income = 250,
			fluff = 12,
			callout = true,
			bigReveal = true,
			color = rgb(30, 30, 40),
		},
	} :: { [string]: Tier },
	StarterTier = "Common", -- starter clouds never roll (the first catch stays easy and fair)
}

return RarityConfig

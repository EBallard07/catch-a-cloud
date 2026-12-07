--!strict
-- The names each Studio-built template must contain (D12, PLAN.md 13), as paths
-- below the template. Pure data, so the Lune contract test reads the same list
-- the game checks at startup.

local AssetContracts = {}

AssetContracts.templates = {
	["Islands/Shared"] = { "Spawn" },
	["Islands/Home"] = {
		"SpawnPad",
		"Plots/Plot_1",
		"Plots/Plot_2",
		"Plots/Plot_3",
		"Plots/Plot_4",
		"Plots/Plot_5",
		"Plots/Plot_6",
	},
	["Clouds/Sunny"] = {},
	["Clouds/Rainy"] = {},
	["Clouds/Windy"] = {},
	["Plants/SunMelon"] = {},
	["Plants/RainLily"] = {},
	["Plants/BreezeBerry"] = {},
} :: { [string]: { string } }

-- Found anywhere below the home island, and must be a TextLabel.
AssetContracts.ownerLabel = "OwnerLabel"

return AssetContracts

--!strict
-- Garden and home island numbers (D9, D16). Placeholders, tuned in playtests.

local GardenConfig = {
	TickSeconds = 5, -- how often the server grows plots
	FreeSeedHarvests = 3, -- starter seeds are free until this many harvests
	InteractRange = 45, -- studs from the home island centre a garden action is allowed

	-- growing by playing (D27 S4b): catches and taps grow plants, not only waiting
	CatchBoost = 0.25, -- growth each planted plot gets from any catch
	CatchBoostMatch = 0.4, -- growth when the caught cloud brings the plant's weather
	WaterBoost = 0.08, -- growth from tapping a growing plant
	WaterCooldown = 4, -- seconds between waterings of the same plant
	FirstPlantSeconds = 20, -- a save's first starter plant grows this fast, no cloud needed
	GiantChance = 1 / 8, -- chance a harvest is a Giant plant
	GiantMultiplier = 3, -- a Giant plant pays this many times the reward

	-- home islands placed in Workspace/World/Homes (D9: 6 to 8 players per server; D18).
	-- The game uses the homes that are placed; the startup check warns if the
	-- count differs from this. Set Max Players to match.
	HomeCount = 8,
}

return GardenConfig

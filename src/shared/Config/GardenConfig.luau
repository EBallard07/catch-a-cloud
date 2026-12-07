--!strict
-- Garden and home island numbers (D9, D16). Placeholders, tuned in playtests.

local GardenConfig = {
	TickSeconds = 5, -- how often the server grows plots
	FreeSeedHarvests = 3, -- starter seeds are free until this many harvests
	InteractRange = 45, -- studs from the home island centre a garden action is allowed

	-- home islands placed in Workspace/World/Homes (D9: 6 to 8 players per server; D18).
	-- The game uses the homes that are placed; the startup check warns if the
	-- count differs from this. Set Max Players to match.
	HomeCount = 8,
}

return GardenConfig

--!strict
-- Garden and home island numbers (D9, D16). Placeholders, tuned in playtests.

local GardenConfig = {
	TickSeconds = 5, -- how often the server grows plots
	FreeSeedHarvests = 3, -- starter seeds are free until this many harvests
	InteractRange = 45, -- studs from the home island centre a garden action is allowed

	-- home islands around the shared island (D9: 6 to 8 players per server)
	HomeCount = 8,
	HomeRadius = 18, -- size of each home island
	HomeRingRadius = 84, -- distance of each home island's centre from the shared island centre
}

return GardenConfig

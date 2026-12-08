--!strict
-- Tunable numbers for the Phase 1 catch prototype. Change values here, not in code.

local CatchConfig = {
	-- D15 closed by Emile (D27): everyone catches with Track (drag the net onto the cloud)

	CatchRange = 38, -- studs from the player's root part to the cloud
	RangeTolerance = 8, -- extra studs forgiven for latency and movement
	LeadIn = 0.35, -- seconds between challenge creation and minigame start

	Track = {
		duration = 2.5,
		sampleInterval = 0.1,
		maxSpeed = 6,
		passFraction = 0.6,
		grabMargin = 0.15, -- share of panel width around it where a press still grabs the net
	},

	AttemptCooldown = 0.4, -- seconds between catch attempts per player
	RecatchCooldown = 8, -- seconds before the same player can catch the same cloud again

	-- Prototype multiplayer behaviour. NOT a D9 decision: catches are per player
	-- (a catch does not remove the cloud for anyone else). Revisit with D9.
	PerPlayerCatches = true,

	StarterCloudOffset = { x = 0, y = 7, z = -16 }, -- easy cloud in front of spawn
}

return CatchConfig

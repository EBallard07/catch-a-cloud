--!strict
-- Tunable numbers for the Phase 1 catch prototype. Change values here, not in code.

local CatchConfig = {
	Styles = { "Ring", "Track" }, -- D15: both prototyped, tester can switch
	DefaultStyle = "Ring",

	CatchRange = 38, -- studs from the player's root part to the cloud
	RangeTolerance = 8, -- extra studs forgiven for latency and movement
	LeadIn = 0.35, -- seconds between challenge creation and minigame start
	MaxLatency = 0.4, -- how old a submitted tap time may be, in seconds
	RingGrace = 0.05, -- seconds of timing forgiveness on the ring
	RingTimeoutCycles = 6, -- ring cycles before a challenge expires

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

	CloudCount = 6, -- roaming clouds around the island
	StarterCloudOffset = { x = 0, y = 7, z = -16 }, -- easy cloud in front of spawn
}

return CatchConfig

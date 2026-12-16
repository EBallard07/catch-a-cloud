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

	-- Each player waits RecatchCooldown before catching the same cloud again.
	-- Since D27 a caught roaming cloud also poofs and moves for everyone
	-- (Roaming below); a catch already running still lands (challenge snapshot).
	PerPlayerCatches = true,

	-- Roaming clouds move (D27): random spots, a random lifetime, and a move
	-- after every catch. Starter clouds move too, but only round their pad
	-- (Starter below).
	Roaming = {
		lifetime = { 70, 150 }, -- seconds before a cloud drifts somewhere new
		poofAfterCatch = 1.5, -- seconds a caught cloud stays before it poofs
		respawnDelay = { 3, 6 }, -- seconds until it reappears elsewhere
		minGap = 20, -- studs kept between clouds when there is room
		avoidRadius = 30, -- studs kept clear around spawns and portals
		moveAtLeast = 45, -- studs a moved cloud lands from where it was, when there is room
		-- 2026-12-14, Emile: "there are barely any clouds spawning ... clouds
		-- should randomly spawn throughout each island". Each world holds one
		-- cloud per areaPerCloud square studs of land (never fewer than its
		-- types' spawnCounts), up to maxPerWorld; each home island holds
		-- Meadow clouds the same way while its owner is here, up to maxPerHome.
		-- 2026-12-14 playtest, Emile: "There are still so few clouds to be
		-- caught throughout the islands." About 1.7x as many: a Sky World
		-- goes from about 11 to about 20, a home island from 16 to 26, the
		-- plaza from 18 to 28 (plus its Catch Field's own). Phones only
		-- animate clouds within animateRange, so far clouds cost nothing.
		areaPerCloud = 2600,
		maxPerWorld = 28,
		maxPerHome = 26,
		animateRange = 320, -- studs from the player a cloud bobs and drifts on screen
		bandFloor = 0.1, -- every type's band reaches in to this share of the radius
		homeBand = { 0.15, 0.95 }, -- a home cloud's band over its core and each lobe
	},

	StarterCloudOffset = { x = 0, y = 7, z = -16 }, -- easy cloud in front of spawn
	-- 2026-12-16, Emile: "there is a singular sunny cloud that spawns in the
	-- same place every single time that should change". The easy cloud by
	-- each spawn pad now appears at a random spot in front of the pad (always
	-- in view, always close), and moves to a new one after a catch or when
	-- its stay is up.
	Starter = {
		arc = 60, -- degrees either side of straight ahead
		distance = { 11, 22 }, -- studs out from the pad
		height = { 5.5, 8.5 }, -- studs above the pad
		stay = { 45, 90 }, -- seconds before it drifts to a new spot
		moveAtLeast = 7, -- studs a moved starter lands from where it was
		respawnDelay = 1.2, -- seconds between the poof and the new one
	},
}

return CatchConfig

--!strict
-- Scenery on the home islands and the Plaza (Emile, 2026-12-14: "The islands
-- shouldn't be bare and empty"). Free, looks only, the same for every player
-- and never saved. Props stand in clusters (groves, meadows, rock gardens,
-- cloud tufts) over the open land, with lamp-lit paths to each gate. Stand-in
-- shapes are in SceneryShapes; Codex's models replace them by kind at
-- Templates/Scenery/<kind> (pivot at the bottom centre). Numbers are
-- placeholders, tuned on a real phone.

local SceneryConfig = {
	-- clusters, each a theme of prop kinds and their weights
	Themes = {
		Grove = { Tree = 4, BlossomTree = 2, PineTree = 2, Bush = 3 },
		Meadow = { Flowers = 5, SunFlower = 2, Mushroom = 2, Bush = 1 },
		RockGarden = { Rock = 4, Bush = 2, Flowers = 1, Mushroom = 1 },
		CloudTufts = { CloudTuft = 4, Flowers = 2, BlossomTree = 1 },
	},
	-- studs kept round a prop of each kind, so props never crowd (bigger kinds need more)
	Gap = {
		Tree = 18,
		BlossomTree = 18,
		PineTree = 14,
		Bush = 10,
		Flowers = 8,
		SunFlower = 6,
		Mushroom = 6,
		Rock = 10,
		CloudTuft = 12,
		LampPost = 4,
	},
	-- each prop's random size: the homes are about 490 studs across, so
	-- props stand about twice a player's height to read from across the island
	Scale = { 1.5, 2.4 },
	LampScale = 1.5,
	ClusterRadius = 34, -- studs a cluster's props spread from its centre
	Edge = 0.9, -- props stay inside this share of each land circle's radius
	Tries = 30, -- spots tried per prop before giving up on it

	Home = {
		clusters = 20,
		props = 110,
		keepCentre = 78, -- studs from the centre kept clear (pens, decor rows, pond, tier)
		laneHalfWidth = 9, -- studs kept clear each side of the walk to every gate
		lanePath = true, -- a soft path along each walk
		pathWidth = 7,
		lampEvery = 26, -- studs between lamp posts along each path (both sides)
		maxParts = 450, -- the streaming budget for one home's scenery
	},

	Plaza = {
		clusters = 22,
		props = 110,
		zoneMargin = 10, -- studs kept clear round each activity zone
		laneHalfWidth = 16, -- studs kept clear on the walk from the core to each lobe
		coreClear = 120, -- studs from the plaza centre kept clear (the old plaza and its stalls)
		maxParts = 480,
	},

	-- 2026-12-17 phone playtest: "the area [Sunbeam Dash] is too bare and
	-- plain". Low flowers inside the orb loop (nothing tall, so the orbs stay
	-- in view), rainbow flags round its outside and a sun arch over the start.
	Dash = {
		props = 16,
		clusters = 4,
		theme = { Flowers = 5, SunFlower = 3, Mushroom = 2, Bush = 2 },
		clusterRadius = 16, -- studs a flower bed spreads from its centre
		startClear = 11, -- studs round the start pad kept clear
		flags = 12, -- flag poles round the outside of the track
		maxParts = 90,
	},
}

return SceneryConfig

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
		Tree = 9,
		BlossomTree = 9,
		PineTree = 7,
		Bush = 5,
		Flowers = 4,
		SunFlower = 3,
		Mushroom = 3,
		Rock = 5,
		CloudTuft = 6,
		LampPost = 3,
	},
	Scale = { 0.85, 1.35 }, -- each prop's random size
	ClusterRadius = 22, -- studs a cluster's props spread from its centre
	Edge = 0.9, -- props stay inside this share of each land circle's radius
	Tries = 30, -- spots tried per prop before giving up on it

	Home = {
		clusters = 16,
		props = 80,
		keepCentre = 78, -- studs from the centre kept clear (pens, decor rows, pond, tier)
		laneHalfWidth = 9, -- studs kept clear each side of the walk to every gate
		lanePath = true, -- a soft path along each walk
		pathWidth = 7,
		lampEvery = 26, -- studs between lamp posts along each path (both sides)
		spawnClear = 30, -- studs kept clear round the spawn pad
		maxParts = 380, -- the streaming budget for one home's scenery
	},

	Plaza = {
		clusters = 22,
		props = 110,
		zoneMargin = 10, -- studs kept clear round each activity zone
		laneHalfWidth = 16, -- studs kept clear on the walk from the core to each lobe
		coreClear = 120, -- studs from the plaza centre kept clear (the old plaza and its stalls)
		maxParts = 480,
	},
}

return SceneryConfig

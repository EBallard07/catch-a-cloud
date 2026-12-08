--!strict
-- Sky island levels (D27 S5, PLAN.md section 22): the game's goal is to grow
-- the best sky island. Each level costs Sunbeams and fluff and needs a total
-- catch count; it adds land and decor slots. Level 2 is cheap on purpose: the
-- guided opening pays for it, so the island visibly grows in the first few
-- minutes. Numbers are placeholders, tuned from playtest telemetry.

export type Level = { sunbeams: number, fluff: number, catches: number, slots: number }

local IslandConfig = {
	MaxLevel = 10,
	Levels = {
		{ sunbeams = 0, fluff = 0, catches = 0, slots = 2 }, -- level 1: where everyone starts
		{ sunbeams = 40, fluff = 0, catches = 3, slots = 4 }, -- the guided opening pays for this
		{ sunbeams = 400, fluff = 20, catches = 25, slots = 6 },
		{ sunbeams = 900, fluff = 50, catches = 50, slots = 8 },
		{ sunbeams = 1800, fluff = 100, catches = 90, slots = 11 }, -- a pond and waterfall
		{ sunbeams = 3200, fluff = 180, catches = 140, slots = 13 },
		{ sunbeams = 5500, fluff = 300, catches = 210, slots = 15 },
		{ sunbeams = 9000, fluff = 450, catches = 300, slots = 18 }, -- a second floating tier
		{ sunbeams = 15000, fluff = 650, catches = 420, slots = 20 },
		{ sunbeams = 25000, fluff = 900, catches = 600, slots = 23 }, -- the Sky Palace
	} :: { Level },

	-- Island Score = level x LevelPoints + decor points + BookPoints per Cloud Book entry + Hearts
	LevelPoints = 100,
	BookPoints = 5,

	-- generated land (IslandBuilder): soft blobs ringed round the home island
	BlobsPerLevel = 8,
	MaxGrowthParts = 350, -- the streaming budget for one island's growth (Codex review)
}

return IslandConfig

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
		{ sunbeams = 2000, fluff = 20, catches = 25, slots = 5 }, -- D31: prices follow pen income
		{ sunbeams = 5000, fluff = 50, catches = 50, slots = 7 },
		{ sunbeams = 8000, fluff = 100, catches = 90, slots = 9 }, -- a pond and waterfall
		{ sunbeams = 15000, fluff = 180, catches = 140, slots = 11 },
		{ sunbeams = 22000, fluff = 300, catches = 210, slots = 14 },
		{ sunbeams = 35000, fluff = 450, catches = 300, slots = 17 }, -- a second floating tier
		{ sunbeams = 55000, fluff = 650, catches = 420, slots = 20 },
		{ sunbeams = 90000, fluff = 900, catches = 600, slots = 23 }, -- the Sky Palace
	} :: { Level },

	-- Island Score = level x LevelPoints + decor points + BookPoints per Cloud Book entry + Hearts
	LevelPoints = 100,
	BookPoints = 5,

	-- generated land (IslandBuilder): soft blobs ringed round the home island
	BlobsPerLevel = 8,
	MaxGrowthParts = 350, -- the streaming budget for one island's growth (Codex review)
	TopRadius = 18, -- the home island's own top (a 36-stud cylinder)
	RingStep = 4.5, -- studs each level pushes the land outward

	-- decor slots (Island.slotOffset): two on the home top, the rest in rows on
	-- the grown land. A row at `d` studs out opens once the land reaches it,
	-- and each level's slot count above stays within the rows its land has
	-- (tests check it). Slots in a row are SlotChord studs apart, and rows
	-- alternate odd and even counts, so every slot is at least 9 studs from
	-- the next and items (DecorShapes reach 5 at most) do not overlap.
	SlotRows = {
		{ d = 22, count = 3 },
		{ d = 31, count = 4 },
		{ d = 40, count = 5 },
		{ d = 49, count = 6 },
		{ d = 58, count = 6 },
	},
	SlotChord = 11,
	MaxDecorParts = 12, -- parts in one decor item (DecorShapes), for the streaming budget

	-- grown land features (IslandBuilder), placed outside the slot rows' fan
	-- (at most 32 degrees either side) so they never sit on decor
	Pond = { d = 31, angle = 45, radius = 4 }, -- level 5, with a waterfall off the edge
	TierAngle = -50, -- level 8: the floating tier, beyond the far edge

	FloatingClouds = 12, -- caught clouds that float round the island

	-- home islands placed in Workspace/World/Homes (D9: 6 to 8 players per server; D18).
	-- The game uses the homes that are placed; the startup check warns if the
	-- count differs from this. Set Max Players to match. (Moved from the
	-- retired GardenConfig in D31.)
	HomeCount = 8,
}

return IslandConfig

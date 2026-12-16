--!strict
-- Sky island levels (D27 S5, PLAN.md section 22): the game's goal is to grow
-- the best sky island. Each level costs Sunbeams and fluff and needs a total
-- catch count; it adds land and decor slots. Level 2 is cheap on purpose: the
-- guided opening pays for it, so the island visibly grows in the first few
-- minutes. Numbers are placeholders, tuned from playtest telemetry.

export type Level = { sunbeams: number, fluff: number, catches: number, slots: number }

local IslandConfig = {
	MaxLevel = 10,
	-- Sunbeam prices: launch plan L6 (Emile approved 2026-12-14), set so Sunbeams
	-- run out about when each level's catch count is met (tools/economy-sim).
	Levels = {
		{ sunbeams = 0, fluff = 0, catches = 0, slots = 2 }, -- level 1: where everyone starts
		{ sunbeams = 40, fluff = 0, catches = 3, slots = 4 }, -- the guided opening pays for this
		{ sunbeams = 10000, fluff = 20, catches = 25, slots = 5 },
		{ sunbeams = 35000, fluff = 50, catches = 50, slots = 7 },
		{ sunbeams = 100000, fluff = 100, catches = 90, slots = 9 }, -- a pond and waterfall
		{ sunbeams = 250000, fluff = 180, catches = 140, slots = 11 },
		{ sunbeams = 600000, fluff = 300, catches = 210, slots = 14 },
		{ sunbeams = 2500000, fluff = 450, catches = 300, slots = 17 }, -- a second floating tier
		{ sunbeams = 4000000, fluff = 650, catches = 420, slots = 20 },
		{ sunbeams = 6000000, fluff = 900, catches = 600, slots = 23 }, -- the Sky Palace
	} :: { Level },

	-- D37 (Emile approved option A, 2026-12-11): every level from 2 builds one
	-- working building. Free from play, never sold; no Island Score of their
	-- own. Effects live in their own config below and in the systems that use
	-- them; numbers are placeholders for the playtest.
	Buildings = {
		{
			level = 2,
			id = "Nursery",
			name = "Cloud Nursery",
			icon = "🐣",
			text = "A free cloud drifts onto your island every 10 minutes",
		},
		{
			level = 3,
			id = "Telescope",
			name = "Lookout Telescope",
			icon = "🔭",
			text = "See where the next rare cloud appears, 20 seconds early",
		},
		{
			level = 4,
			id = "PenBarn",
			name = "Pen Barn",
			icon = "🛖",
			text = "Pens hold 2 hours of Sunbeams instead of 1",
		},
		{
			level = 5,
			id = "FluffPond",
			name = "Fluff Pond",
			icon = "🌊",
			text = "Makes 1 fluff every 5 minutes, up to 30",
		},
		{
			level = 6,
			id = "CloudBridge",
			name = "Cloud Bridge",
			icon = "🌉",
			text = "Pens pay you when you land on your island",
		},
		{
			level = 7,
			id = "WeatherVane",
			name = "Weather Vane",
			icon = "🌬️",
			text = "Storms warn you a minute early; +25% storm rewards",
		},
		{
			level = 8,
			id = "UpperTier",
			name = "Upper Tier",
			icon = "⛰️",
			text = "Golden and Rainbow clouds in pens earn +25%",
		},
		{
			level = 9,
			id = "Workshop",
			name = "Cloud Workshop",
			icon = "🛠️",
			text = "Each fuse has a 10% chance to give a cloud back",
		},
		{
			level = 10,
			id = "SkyPalace",
			name = "Sky Palace",
			icon = "🏰",
			text = "A daily Palace chest, a palace title and 3 hour pens",
		},
	} :: { { level: number, id: string, name: string, icon: string, text: string } },

	-- Island Score = level x LevelPoints + decor points + BookPoints per Cloud Book entry + Hearts
	LevelPoints = 100,
	BookPoints = 5,

	-- generated land (IslandBuilder): soft blobs ringed round the home island
	BlobsPerLevel = 8,
	MaxGrowthParts = 350, -- the streaming budget for one island's growth (Codex review)
	TopRadius = 18, -- the home island's own top (a 36-stud cylinder)
	-- D38 (Emile approved 2026-12-11): every home is a full island from level 1;
	-- levels open zones on it. Emile, 2026-12-11 23:36 UTC: "make the island
	-- even bigger. it does not have to be a circle." So a 300-stud core with
	-- four big lobes between the portal gates, about 490 studs tip to tip.
	FullRadius = 150, -- the round core; decor rows and buildings stay on it
	RimBlobs = 22, -- soft bumps round the core's edge
	-- lobes: degrees from the island's outward line (the side away from its
	-- spawn), centre distance and radius. Each sits between two gates.
	Lobes = {
		{ angle = 90, d = 170, radius = 75 },
		{ angle = -90, d = 160, radius = 65 },
		{ angle = 150, d = 165, radius = 60 },
		{ angle = -150, d = 172, radius = 70 },
	},
	LobeRimBlobs = 5, -- bumps round each lobe's outer edge
	RingStep = 4.5, -- studs each level pushes the land outward

	-- decor slots (Island.slotOffset): two on the home top, the rest in five
	-- gardens (D49, Emile approved 2026-12-14): the castle courtyard and one
	-- garden on each lobe, so decor fills the whole island. Slots past the
	-- top are dealt to the gardens in turn (courtyard, lobe 1 to 4, then
	-- round again), so every level adds to more than one place. Positions:
	-- `angle` degrees from the outward line (turning right), `d` studs out.
	-- A lobe garden's slots stand `GardenRadius` studs round its lobe's
	-- centre, at 45, 135, 225 and 315 degrees.
	Courtyard = {
		{ angle = 35, d = 28 },
		{ angle = -35, d = 28 },
		{ angle = 100, d = 30 },
		{ angle = -100, d = 30 },
		{ angle = 150, d = 28 },
	},
	GardenRadius = 20,
	GardenSlots = 4, -- per lobe
	DecorScale = 1.5, -- lobe garden decor is drawn this much bigger (the home top and courtyard stay 1)
	MaxDecorParts = 16, -- parts in one decor item (DecorShapes), for the streaming budget
	MaxDecorReach = 8, -- studs an item reaches from its slot at scale 1

	-- 2026-12-16, Emile: "There is a tree that is in the way of a decor slot".
	-- The place's home top has a small tree (Home_n/Decor/Tree) standing on
	-- decor spot 2. The server moves it here at start, in the same frame as
	-- the decor slots (studs out along the outward line, studs across to the
	-- right): behind the pens, clear of every slot, plot and the starter cloud.
	TopTreeSpot = { out = 8, across = -22 },

	FloatingClouds = 12, -- caught clouds that float round the island

	-- home islands placed in Workspace/World/Homes (D9: 6 to 8 players per server; D18).
	-- The game uses the homes that are placed; the startup check warns if the
	-- count differs from this. Set Max Players to match. (Moved from the
	-- retired GardenConfig in D31.)
	HomeCount = 8,
}

return IslandConfig

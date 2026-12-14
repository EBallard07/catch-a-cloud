--!strict
-- Cloud sizes (D52, Emile approved 2026-12-14: "Approve as recommended").
-- Every roaming cloud on every island gets a size when it appears, and
-- everyone sees it. Bigger clouds are rarer, roam further out, are harder to
-- catch and earn more in a pen. The rarity roll on catch (D31) stays on top.
-- A save entry with no size is Little, so old clouds keep their income.
-- All numbers are placeholders, tuned on the L6 tuning day.

export type Size = {
	id: string,
	displayName: string,
	weight: number, -- relative chance when a roaming cloud appears
	income: number, -- times the cloud's pen rate (multiplies rarity and variant)
	wobble: number, -- times the Track wobble speed (harder to follow)
	hitRadius: number, -- times the Track target radius (smaller = harder)
	scale: number, -- model scale on the island
	penScale: number, -- model scale in a pen or on a tow rope (pens are small)
	band: { number }, -- {min, max} share of an island's radius it roams in
	maxPerArea: number?, -- at most this many at once per world or home island
	glow: boolean, -- a soft glow so it reads from far away
}

local SizeConfig = {
	-- smallest first; Order[1] is the size of a cloud whose save says nothing
	Order = { "Little", "Fluffy", "Big", "Giant", "King" },
	Sizes = {
		Little = {
			id = "Little",
			displayName = "Little",
			weight = 45,
			income = 1,
			wobble = 1,
			hitRadius = 1,
			scale = 1,
			penScale = 1,
			band = { 0.1, 0.75 },
			glow = false,
		},
		Fluffy = {
			id = "Fluffy",
			displayName = "Fluffy",
			weight = 28,
			income = 1.5,
			wobble = 1.1,
			hitRadius = 0.95,
			scale = 1.3,
			penScale = 1.05,
			band = { 0.2, 0.85 },
			glow = false,
		},
		Big = {
			id = "Big",
			displayName = "Big",
			weight = 16,
			income = 2.5,
			wobble = 1.2,
			hitRadius = 0.92,
			scale = 1.7,
			penScale = 1.1,
			band = { 0.35, 0.95 },
			glow = false,
		},
		Giant = {
			id = "Giant",
			displayName = "Giant",
			weight = 8,
			income = 4,
			wobble = 1.3,
			hitRadius = 0.9,
			scale = 2.2,
			penScale = 1.15,
			band = { 0.5, 1.0 },
			glow = true,
		},
		King = {
			id = "King",
			displayName = "King",
			weight = 3,
			income = 6,
			wobble = 1.4,
			hitRadius = 0.88,
			scale = 2.8,
			penScale = 1.2,
			band = { 0.6, 1.0 },
			maxPerArea = 1,
			glow = true,
		},
	} :: { [string]: Size },
	-- studs a cloud is raised per 1x of extra scale, so a big cloud does not sink
	-- into the ground it hovers over (2026-12-14, Emile: "make the big clouds drawn larger")
	LiftPerScale = 2.5,
	-- starter, storm and Nursery clouds are always this size
	PlainSize = "Little",
}

return SizeConfig

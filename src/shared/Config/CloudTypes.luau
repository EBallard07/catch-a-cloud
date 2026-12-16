--!strict
-- Cloud type definitions. The three Meadow types are catchable from the start
-- (no hard walls); harder types drift further out, move faster and pay more
-- fluff. Each Sky World (D25) has three types that live around its own island,
-- one for each weather (Emile, 2026-12-16: "every world should have 3
-- different cloud types"). A type with `lookFrom` and no Studio model of its
-- own wears a recoloured copy of that type's model (Assets.fillCloudShelf).

export type CloudType = {
	id: string,
	displayName: string,
	enabled: boolean,
	world: string, -- the island it roams around (WorldConfig id)
	weather: string, -- the garden weather it brings: Sunny, Rainy or Windy
	color: Color3?,
	accent: Color3?,
	driftRadius: number, -- studs a cloud wanders from its home point
	driftSpeed: number, -- multiplier on wander speed
	-- drag to track (the catch minigame, D27)
	trackDifficulty: number, -- wobble speed multiplier
	trackHitRadius: number, -- normalised radius counted as on target
	-- spawning and reward (Phase 2)
	spawnCount: number, -- roaming clouds of this type around the island
	spawnBand: { number }, -- {min, max} distance from its island's centre, as a share of that island's radius
	fluff: number, -- cloud fluff per catch (EconomyConfig limits apply)
	lookFrom: string?, -- 2026-12-16: the type whose model it borrows until it has its own
}

local function rgb(r: number, g: number, b: number): Color3?
	-- Color3 does not exist under Lune tests; config stays loadable there.
	if Color3 then
		return Color3.fromRGB(r, g, b)
	end
	return nil
end

local CloudTypes: { [string]: CloudType } = {
	Sunny = {
		id = "Sunny",
		displayName = "Sunny Cloud",
		enabled = true,
		world = "Meadow",
		weather = "Sunny",
		color = rgb(255, 244, 214),
		accent = rgb(255, 205, 80),
		driftRadius = 10,
		driftSpeed = 1,
		trackDifficulty = 1.0,
		trackHitRadius = 0.12,
		spawnCount = 3,
		spawnBand = { 0.35, 0.75 },
		fluff = 1,
	},
	Rainy = {
		id = "Rainy",
		displayName = "Rainy Cloud",
		enabled = true,
		world = "Meadow",
		weather = "Rainy",
		color = rgb(196, 214, 232),
		accent = rgb(90, 150, 220),
		driftRadius = 14,
		driftSpeed = 1.3,
		trackDifficulty = 1.3,
		trackHitRadius = 0.1,
		spawnCount = 2,
		spawnBand = { 0.75, 1.0 },
		fluff = 3,
	},
	Windy = {
		id = "Windy",
		displayName = "Windy Cloud",
		enabled = true,
		world = "Meadow",
		weather = "Windy",
		color = rgb(222, 248, 244),
		accent = rgb(80, 200, 190),
		driftRadius = 18,
		driftSpeed = 1.7,
		trackDifficulty = 1.7,
		trackHitRadius = 0.085,
		spawnCount = 2,
		spawnBand = { 0.95, 1.2 },
		fluff = 5,
	},
	-- Candy Sky (D25): sweet and bouncy
	CottonCandy = {
		id = "CottonCandy",
		displayName = "Cotton Candy Cloud",
		enabled = true,
		world = "CandySky",
		weather = "Sunny",
		color = rgb(255, 196, 228),
		accent = rgb(255, 120, 190),
		driftRadius = 12,
		driftSpeed = 1.2,
		trackDifficulty = 1.25,
		trackHitRadius = 0.1,
		spawnCount = 3, -- with its partner, five roaming clouds per world (D26)
		spawnBand = { 0.4, 0.8 },
		fluff = 4,
	},
	Bubblegum = {
		id = "Bubblegum",
		displayName = "Bubblegum Cloud",
		enabled = true,
		world = "CandySky",
		weather = "Rainy",
		color = rgb(196, 240, 226),
		accent = rgb(80, 210, 170),
		driftRadius = 15,
		driftSpeed = 1.45,
		trackDifficulty = 1.45,
		trackHitRadius = 0.095,
		spawnCount = 2,
		spawnBand = { 0.75, 1.05 },
		fluff = 6,
	},
	SherbetSwirl = {
		id = "SherbetSwirl",
		displayName = "Sherbet Swirl",
		enabled = true,
		world = "CandySky",
		weather = "Windy",
		color = rgb(255, 214, 170),
		accent = rgb(255, 150, 90),
		driftRadius = 16,
		driftSpeed = 1.55,
		trackDifficulty = 1.55,
		trackHitRadius = 0.092,
		spawnCount = 2,
		spawnBand = { 0.8, 1.1 },
		fluff = 7,
		lookFrom = "Windy", -- a peach swirl that zips round the candy
	},
	-- Starry Night (D25): glowing night clouds
	MoonCloud = {
		id = "MoonCloud",
		displayName = "Moon Cloud",
		enabled = true,
		world = "StarryNight",
		weather = "Windy",
		color = rgb(214, 222, 255),
		accent = rgb(150, 170, 255),
		driftRadius = 16,
		driftSpeed = 1.6,
		trackDifficulty = 1.6,
		trackHitRadius = 0.09,
		spawnCount = 3, -- with its partner, five roaming clouds per world (D26)
		spawnBand = { 0.45, 0.85 },
		fluff = 8,
	},
	StarPuff = {
		id = "StarPuff",
		displayName = "Star Puff",
		enabled = true,
		world = "StarryNight",
		weather = "Sunny",
		color = rgb(255, 240, 170),
		accent = rgb(255, 210, 60),
		driftRadius = 18,
		driftSpeed = 1.8,
		trackDifficulty = 1.8,
		trackHitRadius = 0.08,
		spawnCount = 2,
		spawnBand = { 0.8, 1.1 },
		fluff = 10,
	},
	NebulaCloud = {
		id = "NebulaCloud",
		displayName = "Nebula Cloud",
		enabled = true,
		world = "StarryNight",
		weather = "Rainy",
		color = rgb(200, 170, 250),
		accent = rgb(160, 110, 240),
		driftRadius = 18,
		driftSpeed = 1.85,
		trackDifficulty = 1.85,
		trackHitRadius = 0.08,
		spawnCount = 2,
		spawnBand = { 0.85, 1.15 },
		fluff = 11,
		lookFrom = "Rainy", -- violet drizzle under the stars
	},
	-- Rainbow Falls (D26): misty falls and rainbow light
	MistCloud = {
		id = "MistCloud",
		displayName = "Mist Cloud",
		enabled = true,
		world = "RainbowFalls",
		weather = "Rainy",
		color = rgb(226, 236, 248),
		accent = rgb(150, 190, 230),
		driftRadius = 16,
		driftSpeed = 1.5,
		trackDifficulty = 1.55,
		trackHitRadius = 0.09,
		spawnCount = 3, -- with its partner, five roaming clouds per world (D26)
		spawnBand = { 0.4, 0.85 },
		fluff = 12,
	},
	PrismCloud = {
		id = "PrismCloud",
		displayName = "Prism Cloud",
		enabled = true,
		world = "RainbowFalls",
		weather = "Windy",
		color = rgb(236, 226, 255),
		accent = rgb(180, 140, 255),
		driftRadius = 18,
		driftSpeed = 1.75,
		trackDifficulty = 1.75,
		trackHitRadius = 0.085,
		spawnCount = 2,
		spawnBand = { 0.8, 1.1 },
		fluff = 14,
	},
	SunbowCloud = {
		id = "SunbowCloud",
		displayName = "Sunbow Cloud",
		enabled = true,
		world = "RainbowFalls",
		weather = "Sunny",
		color = rgb(255, 226, 186),
		accent = rgb(255, 150, 120),
		driftRadius = 19,
		driftSpeed = 1.8,
		trackDifficulty = 1.8,
		trackHitRadius = 0.082,
		spawnCount = 2,
		spawnBand = { 0.85, 1.15 },
		fluff = 15,
		lookFrom = "Sunny", -- warm light where the rainbow ends
	},
	-- Snowglobe Hills (D26): snowy and cosy
	Snowflake = {
		id = "Snowflake",
		displayName = "Snowflake Cloud",
		enabled = true,
		world = "SnowglobeHills",
		weather = "Windy",
		color = rgb(236, 246, 255),
		accent = rgb(140, 200, 255),
		driftRadius = 17,
		driftSpeed = 1.65,
		trackDifficulty = 1.65,
		trackHitRadius = 0.088,
		spawnCount = 3, -- with its partner, five roaming clouds per world (D26)
		spawnBand = { 0.4, 0.85 },
		fluff = 16,
	},
	CocoaPuff = {
		id = "CocoaPuff",
		displayName = "Cocoa Puff",
		enabled = true,
		world = "SnowglobeHills",
		weather = "Sunny",
		color = rgb(214, 176, 146),
		accent = rgb(150, 100, 70),
		driftRadius = 19,
		driftSpeed = 1.85,
		trackDifficulty = 1.85,
		trackHitRadius = 0.08,
		spawnCount = 2,
		spawnBand = { 0.8, 1.1 },
		fluff = 18,
	},
	SleetCloud = {
		id = "SleetCloud",
		displayName = "Sleet Cloud",
		enabled = true,
		world = "SnowglobeHills",
		weather = "Rainy",
		color = rgb(200, 222, 240),
		accent = rgb(110, 160, 210),
		driftRadius = 20,
		driftSpeed = 1.9,
		trackDifficulty = 1.9,
		trackHitRadius = 0.078,
		spawnCount = 2,
		spawnBand = { 0.85, 1.15 },
		fluff = 19,
		lookFrom = "Rainy", -- icy drizzle over the hills
	},
	-- Bubble Bay (D26): sea foam and coral
	Seafoam = {
		id = "Seafoam",
		displayName = "Seafoam Cloud",
		enabled = true,
		world = "BubbleBay",
		weather = "Rainy",
		color = rgb(190, 245, 235),
		accent = rgb(60, 200, 190),
		driftRadius = 18,
		driftSpeed = 1.7,
		trackDifficulty = 1.7,
		trackHitRadius = 0.085,
		spawnCount = 3, -- with its partner, five roaming clouds per world (D26)
		spawnBand = { 0.45, 0.85 },
		fluff = 20,
	},
	CoralPuff = {
		id = "CoralPuff",
		displayName = "Coral Puff",
		enabled = true,
		world = "BubbleBay",
		weather = "Sunny",
		color = rgb(255, 192, 174),
		accent = rgb(255, 120, 110),
		driftRadius = 20,
		driftSpeed = 1.9,
		trackDifficulty = 1.9,
		trackHitRadius = 0.078,
		spawnCount = 2,
		spawnBand = { 0.8, 1.1 },
		fluff = 22,
	},
	TideCloud = {
		id = "TideCloud",
		displayName = "Tide Cloud",
		enabled = true,
		world = "BubbleBay",
		weather = "Windy",
		color = rgb(170, 220, 250),
		accent = rgb(40, 150, 220),
		driftRadius = 21,
		driftSpeed = 1.95,
		trackDifficulty = 1.95,
		trackHitRadius = 0.075,
		spawnCount = 2,
		spawnBand = { 0.85, 1.15 },
		fluff = 24,
		lookFrom = "Windy", -- rides the sea breeze
	},
}

return CloudTypes

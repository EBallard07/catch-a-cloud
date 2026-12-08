--!strict
-- Cloud type definitions. The three Meadow types are catchable from the start
-- (no hard walls); harder types drift further out, move faster and pay more
-- fluff. Each Sky World (D25) adds two types that live around its own island
-- and count as one of the three weathers in the garden.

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
	-- timing ring (style A)
	ringPeriod: number, -- seconds for the ring to shrink from 1 to 0
	ringTarget: number, -- ring scale at the centre of the target band
	ringWindow: number, -- band width in ring-scale units
	-- drag to track (style B)
	trackDifficulty: number, -- wobble speed multiplier
	trackHitRadius: number, -- normalised radius counted as on target
	-- spawning and reward (Phase 2)
	spawnCount: number, -- roaming clouds of this type around the island
	spawnBand: { number }, -- {min, max} distance from its island's centre, as a share of that island's radius
	fluff: number, -- cloud fluff per catch (EconomyConfig limits apply)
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
		ringPeriod = 1.6,
		ringTarget = 0.45,
		ringWindow = 0.22,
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
		ringPeriod = 1.3,
		ringTarget = 0.4,
		ringWindow = 0.16,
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
		ringPeriod = 1.05,
		ringTarget = 0.4,
		ringWindow = 0.12,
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
		ringPeriod = 1.35,
		ringTarget = 0.42,
		ringWindow = 0.17,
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
		ringPeriod = 1.2,
		ringTarget = 0.4,
		ringWindow = 0.14,
		trackDifficulty = 1.45,
		trackHitRadius = 0.095,
		spawnCount = 2,
		spawnBand = { 0.75, 1.05 },
		fluff = 6,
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
		ringPeriod = 1.1,
		ringTarget = 0.4,
		ringWindow = 0.13,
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
		ringPeriod = 1.0,
		ringTarget = 0.4,
		ringWindow = 0.11,
		trackDifficulty = 1.8,
		trackHitRadius = 0.08,
		spawnCount = 2,
		spawnBand = { 0.8, 1.1 },
		fluff = 10,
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
		ringPeriod = 1.15,
		ringTarget = 0.4,
		ringWindow = 0.13,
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
		ringPeriod = 1.0,
		ringTarget = 0.4,
		ringWindow = 0.115,
		trackDifficulty = 1.75,
		trackHitRadius = 0.085,
		spawnCount = 2,
		spawnBand = { 0.8, 1.1 },
		fluff = 14,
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
		ringPeriod = 1.08,
		ringTarget = 0.4,
		ringWindow = 0.12,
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
		ringPeriod = 0.98,
		ringTarget = 0.4,
		ringWindow = 0.11,
		trackDifficulty = 1.85,
		trackHitRadius = 0.08,
		spawnCount = 2,
		spawnBand = { 0.8, 1.1 },
		fluff = 18,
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
		ringPeriod = 1.02,
		ringTarget = 0.4,
		ringWindow = 0.115,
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
		ringPeriod = 0.95,
		ringTarget = 0.4,
		ringWindow = 0.105,
		trackDifficulty = 1.9,
		trackHitRadius = 0.078,
		spawnCount = 2,
		spawnBand = { 0.8, 1.1 },
		fluff = 22,
	},
}

return CloudTypes

--!strict
-- Cloud type definitions. All three types are catchable from the start (no hard
-- walls); harder types drift further out, move faster and pay more fluff.

export type CloudType = {
	id: string,
	displayName: string,
	enabled: boolean,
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
	spawnBand: { number }, -- {min, max} distance from island centre, as a share of island radius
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
}

return CloudTypes

--!strict
-- Cloud type definitions. Phase 1 enables only Sunny (one cloud type).
-- Rainy and Windy are listed so later phases add data, not new code paths.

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
	},
	Rainy = {
		id = "Rainy",
		displayName = "Rainy Cloud",
		enabled = false,
		color = rgb(196, 214, 232),
		accent = rgb(90, 150, 220),
		driftRadius = 14,
		driftSpeed = 1.3,
		ringPeriod = 1.3,
		ringTarget = 0.4,
		ringWindow = 0.16,
		trackDifficulty = 1.3,
		trackHitRadius = 0.1,
	},
	Windy = {
		id = "Windy",
		displayName = "Windy Cloud",
		enabled = false,
		color = rgb(222, 248, 244),
		accent = rgb(80, 200, 190),
		driftRadius = 18,
		driftSpeed = 1.7,
		ringPeriod = 1.05,
		ringTarget = 0.4,
		ringWindow = 0.12,
		trackDifficulty = 1.7,
		trackHitRadius = 0.085,
	},
}

return CloudTypes

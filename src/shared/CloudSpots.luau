--!strict
-- Random places for roaming clouds (D27). Clouds used to sit at evenly spaced
-- angles and never move, so players learned every spot in a minute. Now each
-- cloud gets a random island of its world (bigger islands more often), a
-- random angle and a random distance inside its type's band, kept clear of
-- other clouds and of places players arrive (spawns, portals).
-- Pure Luau: the caller passes the random source, so Lune can test it.

local CloudSpots = {}

export type Spot = { x: number, y: number, z: number, r: number }
export type Point = { x: number, z: number }
export type Zone = { x: number, z: number, r: number }

CloudSpots.TRIES = 24 -- candidate points tried before taking the best one seen

-- Picks a spot index, bigger islands more often (by area).
function CloudSpots.pickIsland(spots: { Spot }, roll: number): number
	local total = 0
	for _, s in spots do
		total += s.r * s.r
	end
	if total <= 0 then
		return 1
	end
	local target = math.clamp(roll, 0, 0.999999) * total
	local acc = 0
	for i, s in spots do
		acc += s.r * s.r
		if target < acc then
			return i
		end
	end
	return #spots
end

-- Distance from (x, z) to the nearest other cloud, or math.huge.
local function nearest(x: number, z: number, taken: { Point }): number
	local best = math.huge
	for _, p in taken do
		local d = math.sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2)
		if d < best then
			best = d
		end
	end
	return best
end

local function inZone(x: number, z: number, avoid: { Zone }): boolean
	for _, zone in avoid do
		if (zone.x - x) ^ 2 + (zone.z - z) ^ 2 < zone.r * zone.r then
			return true
		end
	end
	return false
end

-- A random home point for one roaming cloud. `band` is {min, max} share of the
-- island's radius; `rand` returns numbers in [0, 1). Returns x, z and the
-- island's ground height. Tries TRIES points and keeps the first that is at
-- least `minGap` from every taken cloud and outside every avoid zone; if none
-- passes, it keeps the candidate farthest from other clouds that is outside
-- the avoid zones (or, failing that, the farthest one), so it always answers.
function CloudSpots.pick(
	spots: { Spot },
	band: { number },
	rand: () -> number,
	taken: { Point },
	avoid: { Zone },
	minGap: number
): (number, number, number)
	assert(#spots > 0, "no islands")
	local lo, hi = band[1], band[2]
	local bestX, bestZ, bestY, bestScore = 0, 0, 0, -math.huge
	for _ = 1, CloudSpots.TRIES do
		local spot = spots[CloudSpots.pickIsland(spots, rand())]
		local angle = rand() * math.pi * 2
		-- sqrt keeps the points evenly spread over the band's area
		local share = math.sqrt(lo * lo + rand() * (hi * hi - lo * lo))
		local d = spot.r * share
		local x = spot.x + math.cos(angle) * d
		local z = spot.z + math.sin(angle) * d
		local gap = nearest(x, z, taken)
		local blocked = inZone(x, z, avoid)
		if not blocked and gap >= minGap then
			return x, z, spot.y
		end
		-- blocked candidates rank below every clear one
		local score = if blocked then gap - 1e6 else gap
		if score > bestScore then
			bestX, bestZ, bestY, bestScore = x, z, spot.y, score
		end
	end
	return bestX, bestZ, bestY
end

-- Seconds a roaming cloud stays before it drifts somewhere new.
function CloudSpots.lifetime(range: { number }, roll: number): number
	return range[1] + (range[2] - range[1]) * math.clamp(roll, 0, 1)
end

return CloudSpots

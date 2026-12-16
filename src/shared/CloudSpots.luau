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

-- A spot for a starter cloud (2026-12-16): `forward` and `right` distances
-- and a height from its spawn pad, inside `cfg`'s arc in front of the pad.
-- With `leaving` (the old forward, right), it tries to land at least
-- cfg.moveAtLeast away from it; it always answers.
function CloudSpots.starter(
	cfg: { arc: number, distance: { number }, height: { number }, moveAtLeast: number },
	rand: () -> number,
	leaving: { number }?
): (number, number, number)
	local best, bestGap = { 0, 0, 0 }, -1
	for _ = 1, CloudSpots.TRIES do
		local a = math.rad((rand() * 2 - 1) * cfg.arc)
		local d = cfg.distance[1] + rand() * (cfg.distance[2] - cfg.distance[1])
		local h = cfg.height[1] + rand() * (cfg.height[2] - cfg.height[1])
		local f, r = math.cos(a) * d, math.sin(a) * d
		local gap = if leaving then math.sqrt((f - leaving[1]) ^ 2 + (r - leaving[2]) ^ 2) else math.huge
		if gap >= cfg.moveAtLeast then
			return f, r, h
		end
		if gap > bestGap then
			best, bestGap = { f, r, h }, gap
		end
	end
	return best[1], best[2], best[3]
end

-- Seconds a roaming cloud stays before it drifts somewhere new.
function CloudSpots.lifetime(range: { number }, roll: number): number
	return range[1] + (range[2] - range[1]) * math.clamp(roll, 0, 1)
end

-- Flat area covered by a world's islands (overlaps counted twice; good
-- enough to size a cloud count).
function CloudSpots.area(spots: { Spot }): number
	local total = 0
	for _, s in spots do
		total += math.pi * s.r * s.r
	end
	return total
end

-- How many roaming clouds a world holds (Emile, 2026-12-14: "clouds should
-- randomly spawn throughout each island"): one per `areaPerCloud` square
-- studs of island, never fewer than `base` (the per-type counts) and never
-- more than `max` (the mobile budget), unless `base` itself is higher.
function CloudSpots.target(spots: { Spot }, base: number, areaPerCloud: number, max: number): number
	local byArea = math.floor(CloudSpots.area(spots) / math.max(areaPerCloud, 1) + 0.5)
	return math.max(base, math.min(byArea, max))
end

-- Splits `total` clouds between types in proportion to their `weights` (the
-- configured spawnCount of each), largest remainder first, every type with a
-- weight above 0 getting at least one. Ties break by id, so every server agrees.
function CloudSpots.split(weights: { [string]: number }, total: number): { [string]: number }
	local ids = {}
	local sum = 0
	for id, w in weights do
		if w > 0 then
			table.insert(ids, id)
			sum += w
		end
	end
	table.sort(ids)
	local out: { [string]: number } = {}
	if #ids == 0 then
		return out
	end
	total = math.max(total, #ids)
	local given = 0
	local rest = {}
	for _, id in ids do
		local exact = total * weights[id] / sum
		local n = math.max(1, math.floor(exact))
		out[id] = n
		given += n
		table.insert(rest, { id = id, frac = exact - math.floor(exact) })
	end
	table.sort(rest, function(a, b)
		if a.frac ~= b.frac then
			return a.frac > b.frac
		end
		return a.id < b.id
	end)
	local i = 1
	while given < total do
		local id = rest[((i - 1) % #rest) + 1].id
		out[id] += 1
		given += 1
		i += 1
	end
	return out
end

-- A type's distance band, opened inward to `floor` so its clouds spread over
-- the whole island instead of a ring near the edge. Harder types keep their
-- outer reach (past the edge, over the void).
function CloudSpots.spread(band: { number }, floor: number): { number }
	return { math.min(band[1], floor), band[2] }
end

return CloudSpots

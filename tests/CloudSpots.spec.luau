-- Gate tests for D27 S2 (PLAN.md section 22): random cloud spots.
local CloudSpots = require("../src/shared/CloudSpots")
local Rng = require("../src/shared/Rng")
local CatchConfig = require("../src/shared/Config/CatchConfig")
local Island = require("../src/shared/Island")
local IslandConfig = require("../src/shared/Config/IslandConfig")

local tests = {}

local ISLANDS = {
	{ x = 0, y = 40, z = 0, r = 100 },
	{ x = 300, y = 60, z = 0, r = 30 },
}
local BAND = { 0.35, 0.75 }

local function source(seed: number): () -> number
	local rng = Rng.new(seed)
	return function()
		return rng:range(0, 1)
	end
end

local function islandOf(x: number, z: number): any
	for _, s in ISLANDS do
		if math.sqrt((x - s.x) ^ 2 + (z - s.z) ^ 2) <= s.r then
			return s
		end
	end
	return nil
end

tests["CloudSpots: every point is on an island, inside the band"] = function()
	local rand = source(7)
	for _ = 1, 300 do
		local x, z, y = CloudSpots.pick(ISLANDS, BAND, rand, {}, {}, 0)
		local s = islandOf(x, z)
		assert(s, "point off every island")
		local share = math.sqrt((x - s.x) ^ 2 + (z - s.z) ^ 2) / s.r
		assert(share >= BAND[1] - 1e-6 and share <= BAND[2] + 1e-6, "share " .. share)
		assert(y == s.y, "ground height from the wrong island")
	end
end

tests["CloudSpots: the same seed gives the same points"] = function()
	local a, b = source(42), source(42)
	for _ = 1, 20 do
		local x1, z1 = CloudSpots.pick(ISLANDS, BAND, a, {}, {}, 0)
		local x2, z2 = CloudSpots.pick(ISLANDS, BAND, b, {}, {}, 0)
		assert(x1 == x2 and z1 == z2, "not deterministic")
	end
end

tests["CloudSpots: points are random, not evenly spaced"] = function()
	local rand = source(3)
	local angles = {}
	for i = 1, 12 do
		local x, z = CloudSpots.pick({ ISLANDS[1] }, BAND, rand, {}, {}, 0)
		angles[i] = math.atan2(z, x)
	end
	local distinct = {}
	for _, a in angles do
		distinct[math.floor(a * 100)] = true
	end
	local n = 0
	for _ in distinct do
		n += 1
	end
	assert(n >= 11, "too many repeated angles: " .. n)
end

tests["CloudSpots: keeps the gap from other clouds when there is room"] = function()
	local rand = source(11)
	local taken = {}
	for _ = 1, 10 do
		local x, z = CloudSpots.pick({ ISLANDS[1] }, BAND, rand, taken, {}, 20)
		for _, p in taken do
			assert(math.sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2) >= 20, "too close to another cloud")
		end
		table.insert(taken, { x = x, z = z })
	end
end

tests["CloudSpots: stays out of spawn and portal zones"] = function()
	local rand = source(5)
	-- a zone covering half the island's band
	local avoid = { { x = 60, z = 0, r = 50 } }
	for _ = 1, 200 do
		local x, z = CloudSpots.pick({ ISLANDS[1] }, BAND, rand, {}, avoid, 0)
		assert((x - 60) ^ 2 + z ^ 2 >= 50 * 50, "cloud inside an avoid zone")
	end
end

tests["CloudSpots: always answers, even when crowded"] = function()
	local rand = source(9)
	local taken = {}
	for i = 1, 60 do
		taken[i] = { x = (i % 10) * 10 - 50, z = math.floor(i / 10) * 10 - 30 }
	end
	local x, z = CloudSpots.pick({ ISLANDS[1] }, BAND, rand, taken, {}, 500)
	assert(islandOf(x, z), "crowded pick left the island")
end

tests["CloudSpots: bigger islands are picked more often"] = function()
	local big, small = 0, 0
	for i = 0, 999 do
		if CloudSpots.pickIsland(ISLANDS, i / 1000) == 1 then
			big += 1
		else
			small += 1
		end
	end
	assert(big > small * 5, "area weighting off: " .. big .. " vs " .. small)
	assert(CloudSpots.pickIsland(ISLANDS, 1) == 2, "roll 1 out of range")
end

tests["CloudSpots: lifetime stays in its range"] = function()
	assert(CloudSpots.lifetime({ 70, 150 }, 0) == 70)
	assert(CloudSpots.lifetime({ 70, 150 }, 1) == 150)
	assert(CloudSpots.lifetime({ 70, 150 }, 2) == 150, "roll above 1 not clamped")
end

tests["CloudSpots: a world's cloud count follows its land, between base and max"] = function()
	local small = { { x = 0, y = 0, z = 0, r = 30 } }
	assert(CloudSpots.target(small, 5, 9000, 18) == 5, "a small world keeps its base")
	local big = { { x = 0, y = 0, z = 0, r = 400 } }
	assert(CloudSpots.target(big, 5, 9000, 18) == 18, "a huge world is capped")
	local mid = { { x = 0, y = 0, z = 0, r = 150 } } -- about 70,700 square studs
	assert(CloudSpots.target(mid, 5, 9000, 18) == 8, "mid " .. CloudSpots.target(mid, 5, 9000, 18))
	assert(CloudSpots.target(small, 25, 9000, 18) == 25, "a base above the cap still wins")
end

tests["CloudSpots: split keeps the total and the type ratios"] = function()
	local out = CloudSpots.split({ Sunny = 3, Rainy = 2, Windy = 2 }, 14)
	assert(out.Sunny + out.Rainy + out.Windy == 14, "total")
	assert(out.Sunny == 6 and out.Rainy == 4 and out.Windy == 4, "ratio")
	local tiny = CloudSpots.split({ A = 10, B = 1 }, 2)
	assert(tiny.A == 1 and tiny.B == 1, "every type gets one")
	local same1 = CloudSpots.split({ A = 1, B = 1, C = 1 }, 4)
	local same2 = CloudSpots.split({ C = 1, A = 1, B = 1 }, 4)
	assert(same1.A == same2.A and same1.B == same2.B and same1.C == same2.C, "not deterministic")
	assert(next(CloudSpots.split({}, 5)) == nil, "no types, no clouds")
end

tests["CloudSpots: spread opens a band inward and keeps its outer reach"] = function()
	local b = CloudSpots.spread({ 0.95, 1.2 }, 0.1)
	assert(b[1] == 0.1 and b[2] == 1.2)
	local c = CloudSpots.spread({ 0.05, 0.5 }, 0.1)
	assert(c[1] == 0.05 and c[2] == 0.5, "a band already closer in stays")
end

tests["CloudSpots: spread clouds reach the middle of a big island"] = function()
	local rand = source(11)
	local inner = 0
	for _ = 1, 400 do
		local x, z = CloudSpots.pick({ ISLANDS[1] }, CloudSpots.spread({ 0.75, 1.0 }, 0.1), rand, {}, {}, 0)
		if math.sqrt(x * x + z * z) < 50 then
			inner += 1
		end
	end
	assert(inner > 40, "only " .. inner .. " of 400 in the inner half")
end

-- 2026-12-14 playtest ("still so few clouds"): a full home island fills to
-- its cap, and a mid-sized Sky World (main island plus small isles, about
-- 50,000 square studs) holds about 20.
tests["CloudSpots: playtest counts fill homes and Sky Worlds"] = function()
	local roam = CatchConfig.Roaming
	local home = Island.landSpots(IslandConfig :: any, 0, 0, 0, 0, 1)
	local n = CloudSpots.target(home, 5, roam.areaPerCloud, roam.maxPerHome)
	assert(n == roam.maxPerHome and n >= 24, "home holds " .. n)
	local world = {
		{ x = 0, y = 0, z = 0, r = 110 },
		{ x = 200, y = 0, z = 0, r = 45 },
		{ x = -200, y = 0, z = 0, r = 45 },
	}
	local w = CloudSpots.target(world, 5, roam.areaPerCloud, roam.maxPerWorld)
	assert(w >= 18 and w <= roam.maxPerWorld, "Sky World holds " .. w)
	assert(roam.animateRange >= 2 * 38, "far-cloud cutoff is inside catch view")
end

tests["CloudSpots: the starter cloud varies its spot, in front of the pad and close"] = function()
	local cfg = CatchConfig.Starter
	local rand = source(7)
	local seen = {}
	local last = nil
	for _ = 1, 200 do
		local f, r, h = CloudSpots.starter(cfg, rand, last)
		local d = math.sqrt(f * f + r * r)
		assert(d >= cfg.distance[1] - 1e-6 and d <= cfg.distance[2] + 1e-6, "distance " .. d)
		assert(h >= cfg.height[1] and h <= cfg.height[2], "height " .. h)
		assert(f > 0, "always in front of the pad")
		assert(math.deg(math.abs(math.atan2(r, f))) <= cfg.arc + 1e-6, "inside the arc")
		if last then
			local moved = math.sqrt((f - last[1]) ^ 2 + (r - last[2]) ^ 2)
			assert(moved >= cfg.moveAtLeast, "a move lands somewhere new: " .. moved)
		end
		seen[string.format("%d,%d", math.floor(f / 3), math.floor(r / 3))] = true
		last = { f, r }
	end
	local spots = 0
	for _ in seen do
		spots += 1
	end
	assert(spots >= 15, "the starter shows up in many places, saw " .. spots)
	-- the first catch stays easy: close and low enough for a new player
	assert(cfg.distance[2] <= 24 and cfg.height[2] <= 9, "starter stays easy to reach")
	assert(cfg.stay[1] >= 30, "stays long enough to catch")
end

return tests

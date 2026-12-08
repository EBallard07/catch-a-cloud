-- Gate tests for D27 S2 (PLAN.md section 22): random cloud spots.
local CloudSpots = require("../src/shared/CloudSpots")
local Rng = require("../src/shared/Rng")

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

return tests

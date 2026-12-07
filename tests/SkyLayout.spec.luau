-- Gate tests for D22 (PLAN.md section 17): the seeded layouts for island
-- decoration, the cloud sea and the far islands.
local SkyLayout = require("../src/shared/SkyLayout")

local function opts()
	local paths = {}
	for i = 0, 7 do
		local a = i * math.pi / 4
		table.insert(paths, { x = math.cos(a) * 84, z = math.sin(a) * 84 })
	end
	return {
		radius = 66,
		innerClear = 12,
		zones = { { x = 0, z = 30, r = 8 }, { x = 6.5, z = 51.4, r = 5 } },
		paths = paths,
		pathClear = 5,
		kinds = {
			{ kind = "bush", count = 16, spacing = 6 },
			{ kind = "rock", count = 10, spacing = 5 },
			{ kind = "flowers", count = 26, spacing = 3 },
		},
	}
end

local tests = {}

tests["SkyLayout: same seed gives the same island"] = function()
	local a = SkyLayout.scatter(22, opts())
	local b = SkyLayout.scatter(22, opts())
	assert(#a == #b and #a > 0, "counts differ or empty")
	for i = 1, #a do
		assert(a[i].x == b[i].x and a[i].z == b[i].z and a[i].kind == b[i].kind, "item " .. i .. " differs")
	end
	local c = SkyLayout.scatter(23, opts())
	assert(c[1].x ~= a[1].x, "a different seed gave the same layout")
end

tests["SkyLayout: decor stays on the island and off the spawn, tree and paths"] = function()
	local o = opts()
	local items = SkyLayout.scatter(22, o)
	assert(#items >= 45, "too few items placed: " .. #items)
	for _, item in items do
		local r = math.sqrt(item.x ^ 2 + item.z ^ 2)
		assert(r >= o.innerClear and r <= o.radius, "off the island at r=" .. r)
		for _, zone in o.zones do
			assert(
				math.sqrt((item.x - zone.x) ^ 2 + (item.z - zone.z) ^ 2) >= zone.r,
				"inside a keep-out zone"
			)
		end
		for _, path in o.paths do
			local d = SkyLayout.distanceToSegment(item.x, item.z, 0, 0, path.x, path.z)
			assert(d >= o.pathClear, "on a path, " .. d .. " studs from it")
		end
	end
end

tests["SkyLayout: decor keeps its spacing"] = function()
	local items = SkyLayout.scatter(22, opts())
	local spacing = { bush = 6, rock = 5, flowers = 3 }
	for i = 1, #items do
		for j = i + 1, #items do
			local a, b = items[i], items[j]
			local need = (spacing[a.kind] + spacing[b.kind]) / 2
			local d = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
			assert(d >= need - 1e-9, a.kind .. " and " .. b.kind .. " overlap")
		end
	end
end

tests["SkyLayout: distance to a segment"] = function()
	assert(math.abs(SkyLayout.distanceToSegment(5, 3, 0, 0, 10, 0) - 3) < 1e-9, "middle")
	assert(math.abs(SkyLayout.distanceToSegment(-4, 3, 0, 0, 10, 0) - 5) < 1e-9, "before the start")
	assert(math.abs(SkyLayout.distanceToSegment(1, 1, 2, 2, 2, 2) - math.sqrt(2)) < 1e-9, "zero length")
end

tests["SkyLayout: a ring stays in its band and goes all the way round"] = function()
	local items = SkyLayout.ring(7, 24, 140, 400, -4, 12)
	assert(#items == 24, "wrong count")
	local quadrants = { 0, 0, 0, 0 }
	for _, item in items do
		local r = math.sqrt(item.x ^ 2 + item.z ^ 2)
		assert(r >= 140 - 1e-6 and r <= 400 + 1e-6, "radius out of band: " .. r)
		assert(item.y >= -4 and item.y <= 12, "height out of band")
		local q = (if item.x >= 0 then 1 else 2) + (if item.z >= 0 then 0 else 2)
		quadrants[q] += 1
	end
	for q, n in quadrants do
		assert(n >= 4, "quadrant " .. q .. " has only " .. n)
	end
end

return tests

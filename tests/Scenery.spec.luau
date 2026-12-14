-- Scenery on the islands (Emile, 2026-12-14: "The islands shouldn't be bare
-- and empty"): where props stand, their stand-in shapes and the home's land.
local Scenery = require("../src/shared/Scenery")
local SceneryShapes = require("../src/shared/SceneryShapes")
local SceneryConfig = require("../src/shared/Config/SceneryConfig")
local IslandConfig = require("../src/shared/Config/IslandConfig")
local Island = require("../src/shared/Island")
local Rng = require("../src/shared/Rng")
local Worlds = require("../src/shared/Worlds")
local WorldConfig = require("../src/shared/Config/WorldConfig")

local tests = {}

local function source(seed: number): () -> number
	local rng = Rng.new(seed)
	return function()
		return rng:range(0, 1)
	end
end

local function homeParams(): (any, any)
	local land = Island.landSpots(IslandConfig :: any, 0, 50, 0, 1, 0)
	local keep = { { x = 0, z = 0, r = SceneryConfig.Home.keepCentre } }
	local lanes = {}
	for _, angle in { 0, 60, -60, 120, -120, 180 } do
		local a = math.rad(angle)
		table.insert(lanes, {
			x = 0,
			z = 0,
			dx = math.cos(a),
			dz = math.sin(a),
			from = 64,
			to = IslandConfig.FullRadius - 1,
			half = SceneryConfig.Home.laneHalfWidth,
		})
	end
	local params = {
		land = land,
		keepOut = keep,
		lanes = lanes,
		themes = SceneryConfig.Themes,
		gap = SceneryConfig.Gap,
		clusters = SceneryConfig.Home.clusters,
		props = SceneryConfig.Home.props,
		clusterRadius = SceneryConfig.ClusterRadius,
		edge = SceneryConfig.Edge,
		scale = SceneryConfig.Scale,
		tries = SceneryConfig.Tries,
	}
	return params, land
end

tests["Scenery: a home's land is its core plus every lobe"] = function()
	local land = Island.landSpots(IslandConfig :: any, 10, 50, 20, 1, 0)
	assert(#land == 1 + #IslandConfig.Lobes, "count")
	assert(land[1].x == 10 and land[1].z == 20 and land[1].r == IslandConfig.FullRadius, "core")
	for i, lobe in IslandConfig.Lobes do
		local s = land[i + 1]
		local d = math.sqrt((s.x - 10) ^ 2 + (s.z - 20) ^ 2)
		assert(math.abs(d - lobe.d) < 1e-6 and s.r == lobe.radius and s.y == 50, "lobe " .. i)
	end
	-- a lobe at angle 90 lies to the right of the outward line (-oz, ox)
	local right =
		Island.landSpots({ FullRadius = 10, Lobes = { { angle = 90, d = 5, radius = 2 } } }, 0, 0, 0, 1, 0)
	assert(math.abs(right[2].x) < 1e-6 and math.abs(right[2].z - 5) < 1e-6, "right side")
end

tests["Scenery: every prop is on the land, clear of the centre, lanes and each other"] = function()
	local params, land = homeParams()
	local props = Scenery.scatter(params, source(3))
	assert(#props >= SceneryConfig.Home.props * 0.6, "only " .. #props .. " props placed")
	for i, p in props do
		assert(Scenery.onLand(land, SceneryConfig.Edge, p.x, p.z), "prop off the land")
		assert(not Scenery.inCircles(params.keepOut, p.x, p.z), "prop in the kept centre")
		assert(not Scenery.inLanes(params.lanes, p.x, p.z), "prop on a walk to a gate")
		assert(SceneryShapes.Kinds[p.kind], "no shape for " .. p.kind)
		assert(p.scale >= SceneryConfig.Scale[1] and p.scale <= SceneryConfig.Scale[2], "scale")
		for j = i + 1, #props do
			local q = props[j]
			local need = math.max(SceneryConfig.Gap[p.kind], SceneryConfig.Gap[q.kind])
			assert((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2 >= need * need - 1e-6, "props crowd")
		end
	end
end

tests["Scenery: props spread over the core ring and every lobe"] = function()
	local params, land = homeParams()
	local props = Scenery.scatter(params, source(9))
	for i = 2, #land do
		local lobe = land[i]
		local n = 0
		for _, p in props do
			if (p.x - lobe.x) ^ 2 + (p.z - lobe.z) ^ 2 <= lobe.r * lobe.r then
				n += 1
			end
		end
		assert(n >= 3, "lobe " .. (i - 1) .. " has only " .. n .. " props")
	end
end

tests["Scenery: the same seed builds the same island"] = function()
	local params = homeParams()
	local a = Scenery.scatter(params, source(5))
	local b = Scenery.scatter(params, source(5))
	assert(#a == #b, "count differs")
	for i = 1, #a do
		assert(a[i].kind == b[i].kind and a[i].x == b[i].x and a[i].z == b[i].z, "prop " .. i .. " differs")
	end
end

tests["Scenery: lamp posts line both sides of each lane, on the land"] = function()
	local params, land = homeParams()
	local posts = Scenery.lanePosts(
		params.lanes,
		SceneryConfig.Home.lampEvery,
		land,
		SceneryConfig.Edge,
		params.keepOut
	)
	assert(#posts >= #params.lanes * 2, "too few posts: " .. #posts)
	for _, p in posts do
		assert(p.kind == "LampPost")
		assert(Scenery.onLand(land, SceneryConfig.Edge, p.x, p.z), "post off the land")
	end
	local withPosts = table.clone(params)
	withPosts.taken = posts
	for _, p in Scenery.scatter(withPosts, source(4)) do
		for _, q in posts do
			assert(
				(p.x - q.x) ^ 2 + (p.z - q.z) ^ 2 >= SceneryConfig.Gap.LampPost ^ 2 - 1e-6,
				"prop on a lamp post"
			)
		end
	end
end

tests["Scenery: weighted picks follow the weights and are stable"] = function()
	local w = { A = 3, B = 1 }
	assert(Scenery.pickWeighted(w, 0) == "A")
	assert(Scenery.pickWeighted(w, 0.74) == "A")
	assert(Scenery.pickWeighted(w, 0.76) == "B")
	assert(Scenery.pickWeighted(w, 1) == "B", "roll 1 out of range")
end

tests["Scenery: every themed kind has a shape, a gap and fits the part budget"] = function()
	local worst = 0
	for name, theme in SceneryConfig.Themes do
		for kind in theme do
			local shape = SceneryShapes.Kinds[kind]
			assert(shape, name .. ": no shape for " .. kind)
			assert(SceneryConfig.Gap[kind], name .. ": no gap for " .. kind)
			worst = math.max(worst, #shape)
			for _, piece in shape do
				assert(SceneryShapes.COLORS[piece.color], kind .. ": unknown colour " .. piece.color)
			end
		end
	end
	assert(worst <= 6, "a prop uses " .. worst .. " parts")
	assert(
		SceneryConfig.Home.props * 4 <= SceneryConfig.Home.maxParts + 60,
		"home budget too tight for its props"
	)
end

tests["Scenery: the Plaza's districts get props, clear of every zone"] = function()
	local plaza = (WorldConfig :: any).Plaza
	local sc = SceneryConfig.Plaza
	local land = { { x = 0, z = 0, r = plaza.radius } }
	local lanes = {}
	for _, lobe in plaza.lobes do
		local x, z = Worlds.zoneCentre(lobe)
		table.insert(land, { x = x, z = z, r = lobe.r })
		local a = math.rad(lobe.angle)
		table.insert(lanes, {
			x = 0,
			z = 0,
			dx = math.cos(a),
			dz = math.sin(a),
			from = 0,
			to = lobe.dist + lobe.r,
			half = sc.laneHalfWidth,
		})
	end
	local keepOut = { { x = 0, z = 0, r = sc.coreClear } }
	for _, zone in plaza.zones do
		local x, z = Worlds.zoneCentre(zone)
		table.insert(keepOut, { x = x, z = z, r = zone.r + (zone.span or 0) / 2 + sc.zoneMargin })
	end
	local params = {
		land = land,
		keepOut = keepOut,
		lanes = lanes,
		themes = SceneryConfig.Themes,
		gap = SceneryConfig.Gap,
		clusters = sc.clusters,
		props = sc.props,
		clusterRadius = SceneryConfig.ClusterRadius,
		edge = SceneryConfig.Edge,
		scale = SceneryConfig.Scale,
		tries = SceneryConfig.Tries,
	}
	local props = Scenery.scatter(params, source(4242))
	assert(#props >= sc.props * 0.6, "only " .. #props .. " plaza props")
	for _, p in props do
		assert(not Scenery.inCircles(keepOut, p.x, p.z), "prop in a zone")
	end
end

return tests

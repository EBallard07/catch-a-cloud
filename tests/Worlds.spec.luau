-- Gate tests for D25 slice A1 (PLAN.md section 20): Sky Worlds, portals, the
-- new cloud types and the save changes that hold them.
local Worlds = require("../src/shared/Worlds")
local WorldConfig = require("../src/shared/Config/WorldConfig")
local IslandConfig = require("../src/shared/Config/IslandConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local DataSchema = require("../src/shared/DataSchema")

local cfg = WorldConfig :: any
local tests = {}

local function rich(currency: number): any
	local data = DataSchema.template()
	data.currency = currency
	return data
end

tests["Worlds: the hub is always open, others start shut"] = function()
	local data = DataSchema.template()
	assert(Worlds.isOpen(cfg, data, "Meadow"), "hub open")
	assert(not Worlds.isOpen(cfg, data, "CandySky"), "Candy Sky shut")
	assert(not Worlds.isOpen(cfg, data, "Nowhere"), "unknown shut")
	assert(not Worlds.isOpen(cfg, data, nil), "nil shut")
end

tests["D40: a world opens free once its three goals are done"] = function()
	local data = rich(0)
	local ok, why = Worlds.unlock(cfg, data, "CandySky", CloudTypes :: any)
	assert(not ok and why == "goals" and next(data.worlds) == nil, "opened with no goals done")
	local progress = Worlds.progress(cfg, data, "CandySky", CloudTypes :: any)
	assert(#progress == 3, "three goals")
	data.stats.catches.Sunny = 15
	data.island.level = 2
	for i = 1, 5 do
		data.book["Kind" .. i] = 1
	end
	ok, why = Worlds.unlock(cfg, data, "CandySky", CloudTypes :: any)
	assert(ok and why == nil and Worlds.isOpen(cfg, data, "CandySky"), "didn't open: " .. tostring(why))
	assert(data.currency == 0, "opening a world cost something")
	local again, reason = Worlds.unlock(cfg, data, "CandySky", CloudTypes :: any)
	assert(not again and reason == "already_open")
	local ok2, why2 = Worlds.unlock(cfg, data, "Meadow", CloudTypes :: any)
	assert(not ok2 and why2 == "already_open", "hub can't be opened")
	local ok3, why3 = Worlds.unlock(cfg, data, { "CandySky" }, CloudTypes :: any)
	assert(not ok3 and why3 == "unknown", "bad id")
end

tests["D40: world catches count only that world's clouds"] = function()
	local data = rich(0)
	local candy
	for id, def in CloudTypes :: any do
		if def.world == "CandySky" then
			candy = id
			break
		end
	end
	data.stats.catches.Sunny = 999
	data.stats.catches[candy] = 7
	local g = Worlds.progress(cfg, data, "StarryNight", CloudTypes :: any)[1]
	assert(g.kind == "worldCatches" and g.have == 7, "counted " .. tostring(g.have))
end

tests["Worlds: portals go out from the hub and home from a world"] = function()
	assert(Worlds.portalTarget(cfg, "CandySky", "Meadow") == "CandySky", "out")
	assert(Worlds.portalTarget(cfg, "Home", "CandySky") == "Meadow", "home")
	local a, why = Worlds.portalTarget(cfg, "StarryNight", "CandySky")
	assert(a == nil and why == "wrong_side", "no hopping between worlds")
	local b, why2 = Worlds.portalTarget(cfg, "Home", "Meadow")
	assert(b == nil and why2 == "wrong_side", "no home portal at home")
	local c, why3 = Worlds.portalTarget(cfg, "Meadow", "Meadow")
	assert(c == nil and why3 == "unknown", "no portal to the hub by name")
	assert(Worlds.portalTarget(cfg, 42, "Meadow") == nil, "junk")
end

tests["Worlds: clean keeps only known paid worlds set to true"] = function()
	local clean = Worlds.clean(cfg, { CandySky = true, Meadow = true, Gone = true, StarryNight = 1 })
	assert(clean.CandySky == true, "kept")
	assert(clean.Meadow == nil and clean.Gone == nil and clean.StarryNight == nil, "dropped")
	assert(next(Worlds.clean(cfg, "junk")) == nil, "junk becomes empty")
	local list = Worlds.openList(cfg, { worlds = { StarryNight = true } })
	assert(#list == 2 and list[1] == "Meadow" and list[2] == "StarryNight", "open list in order")
end

tests["Worlds: every cloud type has a placed world and a garden weather"] = function()
	for id, def in CloudTypes do
		assert(cfg.Worlds[def.world], id .. " lives in an unknown world")
		assert(DataSchema.WEATHER[id] == def.weather, id .. " weather differs in DataSchema")
		assert(def.weather == "Sunny" or def.weather == "Rainy" or def.weather == "Windy", id .. " weather")
		assert(table.find(DataSchema.CLOUD_TYPES, id), id .. " missing from CLOUD_TYPES")
	end
	-- three types in every world, one per weather (Emile, 2026-12-16)
	local wanted = 3 * #cfg.Order
	assert(
		#DataSchema.CLOUD_TYPES == wanted,
		string.format("%d cloud types, wants %d", #DataSchema.CLOUD_TYPES, wanted)
	)
	local candy = Worlds.cloudTypesIn(CloudTypes :: any, "CandySky")
	assert(
		table.concat(candy, ",") == "Bubblegum,CottonCandy,SherbetSwirl",
		"Candy Sky clouds " .. table.concat(candy, ",")
	)
	for _, id in cfg.Order do
		local weathers = {}
		for _, t in Worlds.cloudTypesIn(CloudTypes :: any, id) do
			weathers[CloudTypes[t].weather] = true
		end
		assert(weathers.Sunny and weathers.Rainy and weathers.Windy, id .. " has every weather")
	end
	local meadow = Worlds.cloudTypesIn(CloudTypes :: any, "Meadow")
	assert(table.concat(meadow, ",") == "Rainy,Sunny,Windy", "Meadow spawn order unchanged")
end

tests["D40: every Sky World opens by three goals, never for Sunbeams"] = function()
	for i, id in cfg.Order do
		local def = cfg.Worlds[id]
		assert(def and def.order == i, id .. " order")
		if id == cfg.Hub then
			assert(def.price == 0 and def.goals == nil, "hub is free")
		else
			assert(def.price == nil, id .. " still has a Sunbeam price")
			assert(type(def.goals) == "table" and #def.goals == 3, id .. " needs three goals")
		end
	end
end

tests["Worlds: old saves gain an empty worlds set; broken ones are rejected"] = function()
	local raw = DataSchema.template()
	raw.worlds = nil
	raw.stats.catches = { Sunny = 2, Rainy = 0, Windy = 1 }
	local data = assert(DataSchema.load(raw))
	assert(type(data.worlds) == "table" and next(data.worlds) == nil, "empty worlds")
	assert(data.stats.catches.CottonCandy == 0 and data.stats.catches.Sunny == 2, "new counters, old kept")
	local bad = DataSchema.template()
	bad.worlds = { CandySky = "yes" }
	local none, why = DataSchema.load(bad)
	assert(none == nil and why == "bad_worlds", "bad value rejected")
	local bad2 = DataSchema.template()
	bad2.worlds = "CandySky"
	local none2, why2 = DataSchema.load(bad2)
	assert(none2 == nil and why2 == "bad_worlds", "bad type rejected")
end

tests["Worlds: a save holding Sky World clouds loads"] = function()
	local raw = DataSchema.template()
	DataSchema.addCloud(raw, "StarPuff", 1, 200, "Golden")
	DataSchema.addCloud(raw, "Bubblegum", 2, 200)
	local data = assert(DataSchema.load(raw))
	assert(DataSchema.cloudCount(data) == 2, "both kept")
end

tests["Worlds: Sky World clouds earn their own world's pen rate (D31)"] = function()
	local data = DataSchema.template()
	DataSchema.addCloud(data, "CottonCandy", 0, 200)
	local view = DataSchema.view(data)
	assert(view.clouds.CottonCandy == 1, "view counts every type")
	assert(view.cloudStacks["CottonCandy:Normal:Common"] == 1, "free stack listed")
end

tests["Worlds: D36 a leaving owner's island clears only who stands on it"] = function()
	-- homes as they really stand: on the HomeRing, round a 500-stud plaza
	local R = cfg.HomeRing
	local home = { x = R, z = 0, r = 18 }
	local plaza = { x = 0, z = 0, r = 250 }
	local m = cfg.HomeEvacuateMargin
	assert(Worlds.standsOnHome(R, 0, home, m, plaza), "middle of the island")
	assert(Worlds.standsOnHome(R + 18 + m - 1, 0, home, m, plaza), "far edge of the land and gates")
	assert(not Worlds.standsOnHome(R + 18 + m + 1, 0, home, m, plaza), "past the land and gates")
	assert(not Worlds.standsOnHome(60, 0, home, m, plaza), "on the plaza")
	local a = math.rad(45) -- the next home slot of eight
	assert(not Worlds.standsOnHome(R * math.cos(a), R * math.sin(a), home, m, plaza), "another home")
end

tests["Worlds: D36 hiding settings are sane"] = function()
	assert(type(cfg.HideFreeHomes) == "boolean", "HideFreeHomes")
	assert(cfg.HomeFadeTime > 0 and cfg.HomeFadeTime <= 3, "fade within 3 s")
	assert(cfg.HomeEvacuateMargin >= 40, "covers level 10 land")
end

tests["Worlds: D36 homes stand out of sight of each other, the plaza and every world"] = function()
	local between, fromPlaza, fromWorld = Worlds.homeGaps(cfg, cfg.HomeRing, cfg.HomeReach, 8)
	local r = cfg.StreamingRadius
	assert(between > r, "home to home " .. between)
	assert(fromPlaza > r, "home to plaza " .. fromPlaza)
	assert(fromWorld > r, "home to a world " .. fromWorld)
end

tests["Worlds: D36 a home keeps its direction on the ring"] = function()
	local x, z = Worlds.homeSite(84, 0, 1050)
	assert(math.abs(x - 1050) < 1e-6 and math.abs(z) < 1e-6, "pushed out along +X")
	x, z = Worlds.homeSite(-59.4, 59.4, 1050)
	assert(math.abs(math.sqrt(x * x + z * z) - 1050) < 1e-6 and x < 0 and z > 0, "diagonal kept")
	x, z = Worlds.homeSite(84, 0, 0)
	assert(x == 84 and z == 0, "ring 0 keeps the placed spot")
end

tests["Worlds: D40 portal islands stand past the full island, spread apart"] = function()
	local hp = cfg.HomePortals
	local seen = {}
	-- the island's rim bumps reach about 12 studs past FullRadius - 4
	assert(hp.ring - hp.islandRadius >= IslandConfig.FullRadius + 12, "gate isles sit on the island's rim")
	for i, slot in hp.slots do
		local f, rgt = Worlds.portalOffset(slot.angle, hp.ring)
		assert(math.abs(math.sqrt(f * f + rgt * rgt) - hp.ring) < 1e-6, "on the ring")
		for j, other in hp.slots do
			if j > i then
				local f2, r2 = Worlds.portalOffset(other.angle, hp.ring)
				local d = math.sqrt((f - f2) ^ 2 + (rgt - r2) ^ 2)
				assert(d >= 90, slot.portal .. " and " .. other.portal .. " are bunched together")
			end
		end
		assert(not seen[slot.portal], "one gate each")
		seen[slot.portal] = true
		assert(slot.portal == "Plaza" or cfg.Worlds[slot.portal], slot.portal)
	end
	for _, id in cfg.Order do
		if id ~= cfg.Hub then
			assert(seen[id], "a portal to " .. id)
		end
	end
	assert(hp.ring + hp.islandRadius <= cfg.HomeReach, "ring inside the home reach")
end

tests["Worlds: portals stop flooding the screen (glow on catch)"] = function()
	local look = cfg.PortalLook
	assert(look.ArchMaterial ~= "Neon", "arches no longer Neon")
	local m, t = Worlds.portalPart(look, "Arc", "Neon", 0)
	assert(m == look.ArchMaterial and t == nil, "a Neon arch loses its glow")
	m, t = Worlds.portalPart(look, "Pad", "SmoothPlastic", 0)
	assert(m == nil and t == nil, "a plain part is left alone")
	m, t = Worlds.portalPart(look, "Gate", "Neon", 0.55)
	assert(m == nil and t == look.GateTransparency, "the Gate keeps Neon, softer")
	m, t = Worlds.portalPart(look, "Gate", "Neon", 0.9)
	assert(m == nil and t == nil, "a fainter Gate stays as it is")
	assert(Worlds.portalSparkle(look, 0.7) == look.SparkleLightEmission, "sparkles capped")
	assert(Worlds.portalSparkle(look, 0.1) == 0.1, "dim sparkles kept")
end

tests["Worlds: a second Bloom or other post effect is an extra copy"] = function()
	local classes = { "BloomEffect", "ColorCorrectionEffect", "Atmosphere" }
	local names = {
		"Sky",
		"BloomEffect",
		"ColorCorrectionEffect",
		"BloomEffect",
		"Atmosphere",
		"ColorCorrectionEffect",
		"Sky",
	}
	local extra = Worlds.extraEffects(names, classes)
	assert(#extra == 2 and extra[1] == 4 and extra[2] == 6, "two extras: " .. table.concat(extra, ","))
	assert(#Worlds.extraEffects({ "BloomEffect", "Sky" }, classes) == 0, "one of each is fine")
end

tests["Worlds: D36 the grown plaza's zones fit and keep apart"] = function()
	local plaza = cfg.Plaza
	local problems = Worlds.plazaProblems(plaza)
	assert(#problems == 0, table.concat(problems, "; "))
	assert(Worlds.plazaReach(plaza) <= cfg.HubReach, "plaza inside the hub reach")
	assert(Worlds.plazaReach(plaza) < cfg.PlazaFallReach, "a fall off the edge lands back on the plaza")
	assert(#plaza.stalls == 5, "five stalls (four shops and the D54 Sky Boutique)")
	local x, z = Worlds.zoneCentre({ angle = 90, dist = 10 })
	assert(math.abs(x) < 1e-9 and math.abs(z - 10) < 1e-9, "angle 90 is +Z")
	local bad = Worlds.plazaProblems({
		radius = 100,
		inner = 70,
		zones = {
			{ id = "A", angle = 0, dist = 75, r = 10 },
			{ id = "B", angle = 5, dist = 95, r = 10 },
		},
	})
	assert(#bad == 3, "inside, off the edge and overlapping: " .. table.concat(bad, "; "))
end

tests["D41: no My Island gates, and a teleport home cooldown"] = function()
	for _, slot in cfg.HomePortals.slots do
		assert(slot.portal ~= "MyIsland", "a My Island gate is still on the ring")
	end
	assert(cfg.PlazaHomeGate == nil, "the plaza still has a My Island gate")
	assert(cfg.HideWorldHomePortals == true, "Sky World Home portals still show")
	assert(cfg.HomeTeleportCooldown >= cfg.TravelCooldown, "teleport home is faster than a trip")
end

tests["Worlds: the bigger home's lobes sit between the gates and clear of them"] = function()
	local hp = cfg.HomePortals
	-- island angles count from the side away from the spawn, gates from the
	-- spawn side, so a lobe at island angle a is at gate angle a + 180
	for _, lobe in IslandConfig.Lobes do
		local a = math.rad(lobe.angle)
		local lf, lr = -math.cos(a) * lobe.d, -math.sin(a) * lobe.d
		assert(lobe.d + lobe.radius + 4 <= cfg.HomeReach, "a lobe reaches past the home's reach")
		for _, slot in hp.slots do
			local f, r = Worlds.portalOffset(slot.angle, hp.ring)
			local gap = math.sqrt((f - lf) ^ 2 + (r - lr) ^ 2) - lobe.radius - hp.islandRadius
			assert(gap >= 30, ("the %s gate is %.0f studs from a lobe"):format(slot.portal, gap))
			-- the bridge runs straight out from the core: it must not cross a lobe
			local along = (lf * f + lr * r) / hp.ring
			local off = math.abs(lf * r - lr * f) / hp.ring
			assert(along < 0 or off > lobe.radius + hp.bridgeWidth, slot.portal .. " bridge crosses a lobe")
		end
	end
	local f1, r1 = Worlds.portalOffset(hp.slots[1].angle, hp.ring)
	local f2, r2 = Worlds.portalOffset(hp.slots[2].angle, hp.ring)
	assert(math.sqrt((f1 - f2) ^ 2 + (r1 - r2) ^ 2) >= 250, "gates are not spread out")
	assert(IslandConfig.FullRadius * 2 >= 300, "the home core shrank")
end

return tests

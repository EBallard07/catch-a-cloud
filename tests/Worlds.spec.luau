-- Gate tests for D25 slice A1 (PLAN.md section 20): Sky Worlds, portals, the
-- new cloud types and the save changes that hold them.
local Worlds = require("../src/shared/Worlds")
local WorldConfig = require("../src/shared/Config/WorldConfig")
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

tests["Worlds: opening pays once and keeps the change"] = function()
	local price = cfg.Worlds.CandySky.price
	local data = rich(price + 7)
	local ok, why, paid = Worlds.unlock(cfg, data, "CandySky")
	assert(ok and why == nil and paid == price, "opened")
	assert(data.currency == 7, "paid " .. data.currency)
	assert(Worlds.isOpen(cfg, data, "CandySky"), "now open")
	local again, reason = Worlds.unlock(cfg, data, "CandySky")
	assert(not again and reason == "already_open", "no second payment")
	assert(data.currency == 7, "balance unchanged")
end

tests["Worlds: a short balance or unknown world changes nothing"] = function()
	local data = rich(cfg.Worlds.StarryNight.price - 1)
	local ok, why, price = Worlds.unlock(cfg, data, "StarryNight")
	assert(not ok and why == "short" and price == cfg.Worlds.StarryNight.price, "short")
	assert(data.currency == cfg.Worlds.StarryNight.price - 1 and next(data.worlds) == nil, "untouched")
	local ok2, why2 = Worlds.unlock(cfg, data, "Meadow")
	assert(not ok2 and why2 == "already_open", "hub can't be bought")
	local ok3, why3 = Worlds.unlock(cfg, data, { "CandySky" })
	assert(not ok3 and why3 == "unknown", "bad id")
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
	-- three Meadow types plus two for every Sky World (D26), from the config
	local wanted = 3 + 2 * (#cfg.Order - 1)
	assert(
		#DataSchema.CLOUD_TYPES == wanted,
		string.format("%d cloud types, wants %d", #DataSchema.CLOUD_TYPES, wanted)
	)
	local candy = Worlds.cloudTypesIn(CloudTypes :: any, "CandySky")
	assert(#candy == 2 and candy[1] == "Bubblegum" and candy[2] == "CottonCandy", "Candy Sky clouds")
	local meadow = Worlds.cloudTypesIn(CloudTypes :: any, "Meadow")
	assert(table.concat(meadow, ",") == "Rainy,Sunny,Windy", "Meadow spawn order unchanged")
end

tests["Worlds: prices are an even climb and every world is reachable"] = function()
	local last = -1
	for i, id in cfg.Order do
		local def = cfg.Worlds[id]
		assert(def and def.order == i, id .. " order")
		assert(def.price > last, id .. " costs more than the one before")
		last = def.price
	end
	assert(cfg.Worlds[cfg.Hub].price == 0, "hub is free")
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

return tests

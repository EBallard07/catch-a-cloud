--!strict
-- Island buildings (D37): every building on the ladder has its effect set up,
-- and the numbers stay in sane ranges.
local BuildingConfig = require("../src/shared/Config/BuildingConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local IslandConfig = require("../src/shared/Config/IslandConfig")
local PenConfig = require("../src/shared/Config/PenConfig")

local tests = {}

tests["Buildings: every building on the ladder has its effect"] = function()
	local cfg = BuildingConfig :: any
	local inPens = { PenBarn = true, CloudBridge = true, UpperTier = true }
	for _, b in IslandConfig.Buildings do
		assert(cfg[b.id] ~= nil or inPens[b.id], b.id .. " has an effect config")
	end
	assert(PenConfig.HoldSteps and PenConfig.VariantBoost, "the pen buildings are in PenConfig")
end

tests["Buildings: Nursery, Telescope and Weather Vane numbers"] = function()
	local n = BuildingConfig.Nursery
	assert(n.everySeconds >= 60 and n.staysSeconds > 0, "the Nursery waits between clouds")
	for _, t in n.types do
		local def = (CloudTypes :: any)[t]
		assert(def and def.enabled ~= false, t .. " is a cloud type")
		assert(def.world == nil or def.world == "Meadow", t .. " lives in the Meadow")
	end
	assert(n.distance + 3 <= IslandConfig.TopRadius, "the Nursery cloud is over the home top")
	assert(BuildingConfig.Telescope.leadSeconds > 0 and BuildingConfig.Telescope.leadSeconds <= 60)
	local v = BuildingConfig.WeatherVane
	assert(v.warnSeconds > 0 and v.rewardMult > 1 and v.rewardMult <= 1.5, "the Vane is a small edge")
end

tests["Buildings: the Fluff Pond fills, caps and carries over"] = function()
	local Buildings = require("../src/shared/Buildings")
	local cfg = BuildingConfig.FluffPond
	assert(Buildings.pondStock(cfg, 0, 1000) == 0, "a pond that never started is empty")
	assert(Buildings.pondStock(cfg, 1000, 1000 + cfg.everySeconds * 3 + 10) == 3)
	assert(Buildings.pondStock(cfg, 1000, 1000 + cfg.everySeconds * 999) == cfg.max, "capped")
	local got, since = Buildings.pondCollect(cfg, 1000, 1000 + cfg.everySeconds * 2 + 7)
	assert(got == 2 and since == 1000 + cfg.everySeconds * 2, "the part-made fluff carries over")
	local t = 1000 + cfg.everySeconds * 999
	got, since = Buildings.pondCollect(cfg, 1000, t)
	assert(got == cfg.max and since == t, "a full pond restarts now")
	got, since = Buildings.pondCollect(cfg, 1000, 1001)
	assert(got == 0 and since == 1000, "nothing to take changes nothing")
end

tests["Buildings: the Palace chest comes once a day"] = function()
	local Buildings = require("../src/shared/Buildings")
	local cfg = BuildingConfig.SkyPalace
	local s, f = Buildings.palaceChest(cfg, 0, 20000, 0)
	assert(s == cfg.chestSunbeams and f == cfg.chestFluff, "the floor with no pens")
	s = Buildings.palaceChest(cfg, 0, 20000, 100)
	assert(s == 100 * 60 * cfg.chestPenMinutes, "minutes of pen income")
	assert(Buildings.palaceChest(cfg, 20000, 20000, 100) == nil, "once a day")
	assert(Buildings.palaceChest(cfg, 0, 20000, 0 / 0) == cfg.chestSunbeams, "a bad rate is the floor")
end

tests["Buildings: the Workshop's give-back keeps one of the three"] = function()
	local Fuse = require("../src/shared/Fuse")
	local DataSchema = require("../src/shared/DataSchema")
	local RarityConfig = require("../src/shared/Config/RarityConfig")
	local d: any = DataSchema.template()
	for i = 1, 3 do
		DataSchema.addCloud(d, "Sunny", 1000 + i, 200, nil, "Common")
	end
	local stack = "Sunny:Normal:Common"
	local made = Fuse.fuse(RarityConfig :: any, d, stack, 2000, nil, true)
	assert(made, "the fuse works")
	assert(#Fuse.free(d, stack) == 1, "one Common came back")
	assert(BuildingConfig.Workshop.refundChance > 0 and BuildingConfig.Workshop.refundChance < 0.5)
end

tests["Buildings: old saves get the buildings record"] = function()
	local DataSchema = require("../src/shared/DataSchema")
	local d: any = DataSchema.template()
	assert(DataSchema.validate(d), "a new save is valid")
	d.buildings.pondSince = -1
	assert(not DataSchema.validate(d), "a bad pond clock is refused")
end

return tests

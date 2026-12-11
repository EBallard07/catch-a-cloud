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

return tests

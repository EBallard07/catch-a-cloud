local DataSchema = require("../src/shared/DataSchema")
local Garden = require("../src/shared/Garden")
local PlantTypes = require("../src/shared/Config/PlantTypes")

local tests = {}
local FREE = 3
local MAX = 1_000_000_000

local function fresh(): any
	local data = DataSchema.template()
	return data
end

local function withClouds(types: { string }): any
	local data = fresh()
	for _, t in types do
		DataSchema.addCloud(data, t, 0, 200)
	end
	return data
end

tests["Garden: starter seeds are free for the first harvests"] = function()
	local data = withClouds({ "Sunny" })
	data.currency = 100
	local ok, err = Garden.plant(data, 1, "SunMelon", PlantTypes, FREE)
	assert(ok, tostring(err))
	assert(data.currency == 100, "charged for a free seed")
end

tests["Garden: starter seed costs its price once past the free harvests"] = function()
	local data = fresh()
	data.stats.harvests = FREE
	data.currency = 100
	assert(Garden.plant(data, 1, "SunMelon", PlantTypes, FREE))
	assert(data.currency == 100 - PlantTypes.SunMelon.price, "wrong charge")
end

tests["Garden: a broke player with nothing planted still gets a starter seed"] = function()
	local data = fresh()
	data.stats.harvests = 10
	data.currency = 0
	assert(Garden.plant(data, 1, "SunMelon", PlantTypes, FREE), "player got stuck")
	-- but only while nothing is growing
	local ok, err = Garden.plant(data, 2, "SunMelon", PlantTypes, FREE)
	assert(not ok and err == "cant_afford", "second free seed: " .. tostring(err))
end

tests["Garden: non-starter plants are never free"] = function()
	local data = fresh()
	data.currency = 0
	local ok, err = Garden.plant(data, 1, "BreezeBerry", PlantTypes, FREE)
	assert(not ok and err == "cant_afford", tostring(err))
	assert(data.plots[1].seed == nil, "refused plant changed the plot")
end

tests["Garden: planting refuses locked, busy, unknown and bad input"] = function()
	local data = fresh()
	data.currency = 100
	assert(select(2, Garden.plant(data, 4, "SunMelon", PlantTypes, FREE)) == "locked", "locked plot")
	assert(Garden.plant(data, 1, "SunMelon", PlantTypes, FREE))
	assert(select(2, Garden.plant(data, 1, "SunMelon", PlantTypes, FREE)) == "plot_busy", "busy plot")
	assert(select(2, Garden.plant(data, 2, "Nope", PlantTypes, FREE)) == "bad_plant", "unknown plant")
	assert(select(2, Garden.plant(data, 1.5, "SunMelon", PlantTypes, FREE)) == "bad_plot", "fractional index")
	assert(select(2, Garden.plant(data, 99, "SunMelon", PlantTypes, FREE)) == "bad_plot", "out of range")
	assert(select(2, Garden.plant(data, "1", "SunMelon", PlantTypes, FREE)) == "bad_plot", "string index")
end

tests["Garden: planting puts a free matching cloud on the plot"] = function()
	local data = withClouds({ "Rainy", "Sunny" })
	assert(Garden.plant(data, 1, "SunMelon", PlantTypes, FREE))
	assert(
		data.plots[1].cloudUid == "2",
		"expected the Sunny cloud, got " .. tostring(data.plots[1].cloudUid)
	)
end

tests["Garden: a cloud sits on one plot at most"] = function()
	local data = withClouds({ "Sunny" })
	assert(Garden.plant(data, 1, "SunMelon", PlantTypes, FREE))
	assert(Garden.plant(data, 2, "SunMelon", PlantTypes, FREE))
	assert(data.plots[2].cloudUid == nil, "same cloud on two plots")
	assert(select(2, Garden.assign(data, 2, true, PlantTypes)) == "no_free_cloud", "assigned a used cloud")
end

tests["Garden: assign and remove a cloud"] = function()
	local data = fresh()
	data.currency = 100
	assert(Garden.plant(data, 1, "SunMelon", PlantTypes, FREE))
	assert(select(2, Garden.assign(data, 1, true, PlantTypes)) == "no_free_cloud", "no cloud yet")
	DataSchema.addCloud(data, "Sunny", 0, 200)
	assert(Garden.assign(data, 1, true, PlantTypes))
	assert(select(2, Garden.assign(data, 1, true, PlantTypes)) == "has_cloud", "double assign")
	assert(Garden.assign(data, 1, false, PlantTypes))
	assert(data.plots[1].cloudUid == nil, "cloud not removed")
	assert(select(2, Garden.assign(data, 1, "yes", PlantTypes)) == "bad_input", "bad input")
end

tests["Garden: grows only with a matching cloud, capped at 1"] = function()
	local data = withClouds({ "Sunny", "Rainy" })
	assert(Garden.plant(data, 1, "SunMelon", PlantTypes, FREE)) -- gets Sunny
	data.currency = 100
	assert(Garden.plant(data, 2, "BreezeBerry", PlantTypes, FREE)) -- no Windy cloud
	local half = PlantTypes.SunMelon.growSeconds / 2
	assert(Garden.grow(data, half, PlantTypes, 1), "nothing grew")
	assert(math.abs(data.plots[1].growth - 0.5) < 1e-9, "wrong growth " .. data.plots[1].growth)
	assert(data.plots[2].growth == 0, "grew without its weather")
	Garden.grow(data, 10_000, PlantTypes, 1)
	assert(data.plots[1].growth == 1, "growth not capped")
	assert(not Garden.grow(data, 0 / 0, PlantTypes, 1), "NaN seconds grew")
end

tests["Garden: speed multiplies growth"] = function()
	local data = withClouds({ "Sunny" })
	assert(Garden.plant(data, 1, "SunMelon", PlantTypes, FREE))
	Garden.grow(data, PlantTypes.SunMelon.growSeconds / 4, PlantTypes, 2)
	assert(math.abs(data.plots[1].growth - 0.5) < 1e-9, "speed ignored")
end

tests["Garden: harvest pays once when ready and keeps the cloud"] = function()
	local data = withClouds({ "Sunny" })
	assert(Garden.plant(data, 1, "SunMelon", PlantTypes, FREE))
	assert(select(2, Garden.harvest(data, 1, PlantTypes, MAX)) == "not_ready", "harvested early")
	Garden.grow(data, 10_000, PlantTypes, 1)
	local paid = Garden.harvest(data, 1, PlantTypes, MAX)
	assert(paid == PlantTypes.SunMelon.reward and data.currency == paid, "wrong payout")
	assert(data.stats.harvests == 1, "harvest not counted")
	assert(data.plots[1].seed == nil and data.plots[1].cloudUid == "1", "plot not cleared or cloud lost")
	assert(select(2, Garden.harvest(data, 1, PlantTypes, MAX)) == "no_seed", "double harvest")
end

tests["Garden: replanting another weather swaps the cloud"] = function()
	local data = withClouds({ "Sunny", "Rainy" })
	data.currency = 100
	assert(Garden.plant(data, 1, "SunMelon", PlantTypes, FREE))
	Garden.grow(data, 10_000, PlantTypes, 1)
	assert(Garden.harvest(data, 1, PlantTypes, MAX))
	assert(Garden.plant(data, 1, "RainLily", PlantTypes, FREE))
	assert(data.plots[1].cloudUid == "2", "cloud not swapped to Rainy")
end

tests["Garden: actions keep the save valid"] = function()
	local data = withClouds({ "Sunny", "Windy" })
	data.currency = 100
	Garden.plant(data, 1, "SunMelon", PlantTypes, FREE)
	Garden.plant(data, 2, "BreezeBerry", PlantTypes, FREE)
	Garden.grow(data, 10_000, PlantTypes, 1)
	Garden.harvest(data, 1, PlantTypes, MAX)
	local ok, err = DataSchema.validate(data)
	assert(ok, tostring(err))
	local loaded = DataSchema.load(data)
	assert(loaded and loaded.plots[2].cloudUid == "2", "assignment lost on reload")
end

tests["Garden: free cloud counts skip clouds on plots"] = function()
	local data = withClouds({ "Sunny", "Sunny", "Rainy" })
	Garden.plant(data, 1, "SunMelon", PlantTypes, FREE)
	local counts = Garden.freeCloudCounts(data)
	assert(counts.Sunny == 1 and counts.Rainy == 1 and counts.Windy == 0, "wrong counts")
end

return tests

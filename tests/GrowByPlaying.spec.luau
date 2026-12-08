-- Gate tests for D27 S4b (PLAN.md section 22): growing by playing and the guided intro.
local Garden = require("../src/shared/Garden")
local Intro = require("../src/shared/Intro")
local DataSchema = require("../src/shared/DataSchema")
local PlantTypes = require("../src/shared/Config/PlantTypes")
local GardenConfig = require("../src/shared/Config/GardenConfig")

local tests = {}

local function starterId(): string
	for id, plant in PlantTypes do
		if plant.starter then
			return id
		end
	end
	error("no starter plant")
end

local function withPlant(id: string): any
	local data = DataSchema.template()
	data.plots[1].seed = id
	data.plots[1].growth = 0
	return data
end

tests["Grow by playing: a catch grows every planted plot, more for matching weather"] = function()
	local id = starterId()
	local weather = PlantTypes[id].weather
	local data = withPlant(id)
	data.plots[2].seed = id
	data.plots[2].growth = 0.95
	local grew = Garden.boost(data, weather, PlantTypes, 0.25, 0.4)
	assert(#grew == 2, "plots grown " .. #grew)
	assert(math.abs(data.plots[1].growth - 0.4) < 1e-9, "match boost")
	assert(data.plots[2].growth == 1, "growth not capped at 1")
	local other = withPlant(id)
	Garden.boost(other, "NotAWeather", PlantTypes, 0.25, 0.4)
	assert(math.abs(other.plots[1].growth - 0.25) < 1e-9, "plain boost")
	-- empty and ripe plots are left alone
	assert(#Garden.boost(data, weather, PlantTypes, 0.25, 0.4) == 1, "ripe plot boosted again")
end

tests["Grow by playing: about four catches ripen a plant"] = function()
	local data = withPlant(starterId())
	local catches = 0
	while data.plots[1].growth < 1 and catches < 20 do
		Garden.boost(data, nil, PlantTypes, GardenConfig.CatchBoost, GardenConfig.CatchBoostMatch)
		catches += 1
	end
	assert(catches <= 4, "too many catches to ripen: " .. catches)
end

tests["Grow by playing: watering grows a growing plant, never a ripe or empty one"] = function()
	local data = withPlant(starterId())
	assert(Garden.water(data, 1, PlantTypes, 0.08))
	assert(math.abs(data.plots[1].growth - 0.08) < 1e-9)
	assert(not Garden.water(data, 2, PlantTypes, 0.08), "watered an empty plot")
	assert(not Garden.water(data, "x", PlantTypes, 0.08), "bad index accepted")
	data.plots[1].growth = 1
	local ok, why = Garden.water(data, 1, PlantTypes, 0.08)
	assert(not ok and why == "ready")
end

tests["Grow by playing: the first starter plant grows in 20 seconds with no cloud"] = function()
	local data = withPlant(starterId())
	assert(data.plots[1].cloudUid == nil)
	Garden.grow(data, 10, PlantTypes, 1, 20)
	assert(math.abs(data.plots[1].growth - 0.5) < 1e-9, "first plant growth " .. data.plots[1].growth)
	Garden.grow(data, 10, PlantTypes, 1, 20)
	assert(data.plots[1].growth == 1)
	-- after the first harvest, plants need a cloud again
	local later = withPlant(starterId())
	later.stats.harvests = 1
	Garden.grow(later, 10, PlantTypes, 1, 20)
	assert(later.plots[1].growth == 0, "grew without a cloud after the first harvest")
end

tests["Grow by playing: a Giant harvest pays triple"] = function()
	local id = starterId()
	local data = withPlant(id)
	data.plots[1].growth = 1
	local paid = Garden.harvest(data, 1, PlantTypes, 1e9, true, 3)
	assert(paid == PlantTypes[id].reward * 3, "giant paid " .. tostring(paid))
	local plain = withPlant(id)
	plain.plots[1].growth = 1
	assert(Garden.harvest(plain, 1, PlantTypes, 1e9) == PlantTypes[id].reward)
end

tests["Intro: steps go one at a time and pay once"] = function()
	local state = { step = 1, progress = 0 }
	assert(Intro.current(state).id == "catch")
	local paid, step = Intro.record(state, "plant", 1)
	assert(paid == 0 and step == nil, "wrong event counted")
	paid, step = Intro.record(state, "catch", 1)
	assert(paid == 10 and step and step.id == "catch")
	assert(Intro.current(state).id == "plant")
	Intro.record(state, "plant", 1)
	paid = Intro.record(state, "catch", 1)
	assert(paid == 0 and state.progress == 1, "grow step needs two catches")
	Intro.record(state, "catch", 5)
	assert(Intro.current(state).id == "harvest", "extra catches spilled over")
	Intro.record(state, "harvest", 1)
	assert(Intro.current(state).id == "island")
	Intro.record(state, "island", 1)
	assert(Intro.isDone(state))
	assert(Intro.record(state, "catch", 1) == 0, "paid after done")
end

tests["Intro: picking the first plant early finishes the grow step and the harvest step"] = function()
	local state = { step = 3, progress = 1 }
	local paid, step = Intro.record(state, "harvest", 1)
	assert(paid == 10 + 15, "paid " .. paid)
	assert(step and step.id == "harvest", "last step " .. tostring(step and step.id))
	assert(Intro.current(state).id == "island")
end

tests["Intro: the whole intro pays enough to matter and stays short"] = function()
	local total = 0
	for _, step in Intro.STEPS do
		total += step.reward
		assert(#step.text <= 30, "step text too long: " .. step.id)
	end
	assert(total >= 40 and #Intro.STEPS <= 6)
end

tests["Intro save: new players start at step 1; old players and broken saves skip it"] = function()
	local fresh = DataSchema.template()
	assert(fresh.intro.step == 1 and fresh.intro.progress == 0)
	assert(DataSchema.validate(fresh))

	local veteran = DataSchema.template()
	veteran.intro = nil :: any
	veteran.stats.catches.Sunny = 3
	local v = DataSchema.load(veteran)
	assert(v and Intro.isDone(v.intro), "a player with catches got the intro")

	local broken = DataSchema.template()
	broken.intro = { step = 99, progress = "x" } :: any
	local b, err = DataSchema.load(broken)
	assert(b, "rejected: " .. tostring(err))
	assert(Intro.isDone(b.intro), "broken intro not ended")

	local mid = DataSchema.template()
	mid.intro = { step = 3, progress = 7 }
	local m = DataSchema.load(mid)
	assert(m and m.intro.step == 3 and m.intro.progress == 1, "progress not clamped below the goal")
	assert(DataSchema.view(fresh).intro ~= nil, "view lacks intro")
end

tests["Intro: a step already done another way is skipped and paid, never asked again"] = function()
	local state = { step = 1, progress = 0 }
	local islandDone = function(s)
		return s.id == "island"
	end
	local paid, last = Intro.skipDone(state, islandDone)
	assert(paid == 0 and last == nil and state.step == 1, "skipped a step not yet done")
	state.step = #Intro.STEPS -- the island step
	paid, last = Intro.skipDone(state, islandDone)
	assert(last and last.id == "island" and paid == last.reward)
	assert(Intro.isDone(state), "intro did not finish")
	paid = Intro.skipDone(state, islandDone)
	assert(paid == 0, "paid twice")
end

return tests

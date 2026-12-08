--!strict
-- Gate tests for the guided opening (D27 S4b, reworked for pens in D31 S3).
local Intro = require("../src/shared/Intro")
local DataSchema = require("../src/shared/DataSchema")

local tests = {}

tests["Intro: steps go one at a time and pay once"] = function()
	local state = { step = 1, progress = 0 }
	assert(Intro.current(state).id == "catch")
	local paid, step = Intro.record(state, "pen", 1)
	assert(paid == 0 and step == nil, "wrong event counted")
	paid, step = Intro.record(state, "catch", 1)
	assert(paid == 10 and step and step.id == "catch")
	assert(Intro.current(state).id == "pen")
	Intro.record(state, "pen", 1)
	paid = Intro.record(state, "catch", 1)
	assert(paid == 0 and state.progress == 1, "the more step needs two catches")
	Intro.record(state, "catch", 5)
	assert(Intro.current(state).id == "collect", "extra catches spilled over")
	Intro.record(state, "collect", 1)
	assert(Intro.current(state).id == "island")
	Intro.record(state, "island", 1)
	assert(Intro.isDone(state))
	assert(Intro.record(state, "catch", 1) == 0, "paid after done")
end

tests["Intro: collecting early finishes the more step and the collect step"] = function()
	local state = { step = 3, progress = 1 }
	local paid, step = Intro.record(state, "collect", 1)
	assert(paid == 10 + 15, "paid " .. paid)
	assert(step and step.id == "collect", "last step " .. tostring(step and step.id))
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

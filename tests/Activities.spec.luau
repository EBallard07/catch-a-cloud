-- Gate tests for D24 Cloud Storm and Sun Drop maths (PLAN.md section 19).
local Activities = require("../src/shared/Activities")
local ActivityConfig = require("../src/shared/Config/ActivityConfig")

local storm = ActivityConfig.Storm :: any

local tests = {}

tests["Storm: the goal grows with players and stops at the cap"] = function()
	assert(Activities.stormGoal(storm, 1) == storm.GoalBase + storm.GoalPerPlayer, "one player")
	assert(Activities.stormGoal(storm, 0) == Activities.stormGoal(storm, 1), "empty server")
	assert(Activities.stormGoal(storm, 3) > Activities.stormGoal(storm, 2), "does not grow")
	assert(Activities.stormGoal(storm, 100) == storm.GoalMax, "cap ignored")
end

tests["Storm: waits stay inside the jitter band"] = function()
	local low = storm.EverySeconds * (1 - storm.Jitter)
	local high = storm.EverySeconds * (1 + storm.Jitter)
	for _, roll in { 0, 0.5, 0.999, -3, 7 } do
		local wait = Activities.stormWait(storm, roll)
		assert(wait >= low and wait <= high, "wait out of band: " .. wait)
	end
end

tests["Drops: points stay on the island"] = function()
	for a = 0, 1, 0.25 do
		for b = 0, 1, 0.25 do
			local x, z = Activities.dropPoint(10, -20, 50, a, b)
			assert(math.sqrt((x - 10) ^ 2 + (z + 20) ^ 2) <= 50 + 1e-6, "point off the island")
		end
	end
	local x, z = Activities.dropPoint(0, 0, -5, 0.7, 0.3)
	assert(x == 0 and z == 0, "negative radius left the centre")
end

tests["Drops: only a nearby player may collect"] = function()
	assert(Activities.inReach(0, 0, 0, 3, 4, 0, 5), "5 studs refused")
	assert(not Activities.inReach(0, 0, 0, 30, 0, 0, 10), "far player paid")
end

return tests

-- Gate tests for D24 Cloud Storm and Sun Drop maths (PLAN.md section 19).
local Activities = require("../src/shared/Activities")
local ActivityConfig = require("../src/shared/Config/ActivityConfig")

local storm = ActivityConfig.Storm :: any

local tests = {}

tests["Storm: the Storm King's HP is 3 per player, 6 to 40 (D28e)"] = function()
	assert(Activities.stormHP(storm, 1) == 6, "a solo player still needs 6 hits")
	assert(Activities.stormHP(storm, 0) == 6, "empty server")
	assert(Activities.stormHP(storm, 4) == 12, "3 per player")
	assert(Activities.stormHP(storm, 100) == 40, "cap ignored")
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

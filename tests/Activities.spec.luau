-- Gate tests for D24 Cloud Storm and Sun Drop maths (PLAN.md section 19).
local Activities = require("../src/shared/Activities")
local ActivityConfig = require("../src/shared/Config/ActivityConfig")

local storm = ActivityConfig.Storm :: any

local tests = {}

tests["Storm: the Storm King's HP is 5 per player, 8 to 40 (W2)"] = function()
	assert(Activities.stormHP(storm, 1) == 8, "a solo player still needs 8 hits")
	assert(Activities.stormHP(storm, 0) == 8, "empty server")
	assert(Activities.stormHP(storm, 4) == 20, "5 per player")
	assert(Activities.stormHP(storm, 100) == 40, "cap ignored")
end

tests["Storm: the win reward grows with hits, capped, with a top hitter bonus (W2)"] = function()
	assert(Activities.stormReward(storm, 0, 5) == 0, "no hits, no pay")
	assert(Activities.stormReward(storm, 2, 5) == 90 + 20, "base + 10 a hit")
	assert(Activities.stormReward(storm, 50, 99) == 90 + 100, "per-hit part capped")
	assert(Activities.stormReward(storm, 5, 5) == math.floor((90 + 50) * 1.5), "top hitter +50%")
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

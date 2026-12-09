--!strict
-- Island maps (D32, PLAN.md section 27): the fit math and which map parts
-- are hidden or walked through.
local MapFit = require("../src/shared/MapFit")

local tests = {}

local function near(a: number?, b: number): boolean
	return a ~= nil and math.abs(a - b) < 1e-6
end

tests["MapFit: the long side matches the floor"] = function()
	assert(near(MapFit.scale(118, 106.2, 220), 220 / 118), "long side is X")
	assert(near(MapFit.scale(100, 200, 220), 1.1), "long side is Z")
	assert(MapFit.scale(0, 0, 220) == nil, "an empty map has no scale")
	assert(MapFit.scale(118, 106, 0) == nil, "no floor, no scale")
	assert(MapFit.scale(0 / 0, 1, 220) == nil, "NaN size refused")
end

tests["MapFit: the surface top lands on the floor top"] = function()
	assert(MapFit.raise(48.5, 52) == 3.5, "raise up")
	assert(MapFit.raise(55, 52) == -3, "lower down")
	assert(MapFit.raise(52, 52) == 0, "already level")
end

tests["MapFit: markers and portal art hide, paths and water pass"] = function()
	assert(MapFit.role("Spawn") == "hide" and MapFit.role("Gate.010") == "hide", "markers hide")
	assert(
		MapFit.role("Return plinth") == "hide" and MapFit.role("Return sign.002") == "hide",
		"portal art hides"
	)
	assert(MapFit.role("Cloud fringe.105") == "pass", "fringe passes")
	assert(MapFit.role("Visitor trail corner.003") == "pass", "trail corners pass")
	assert(MapFit.role("Lagoon shallows") == "pass", "water passes")
	assert(MapFit.role("Cocoa hut.001") == "keep", "a hut keeps its collision")
	assert(MapFit.role("StarryNight surface") == "keep", "the surface keeps its collision")
	assert(MapFit.role("Gateway") == "keep", "only the exact Gate marker hides")
	assert(MapFit.baseName("Moon crest.031") == "Moon crest", "suffix stripped")
	assert(MapFit.surfaceName("CandySky") == "CandySky surface", "surface name")
end

tests["MapFit: the map's gate turns to face the live portal"] = function()
	local function turn(x: number, z: number, t: number): (number, number)
		return x * math.cos(t) + z * math.sin(t), -x * math.sin(t) + z * math.cos(t)
	end
	for _, case in { { 14, 35, -87.5, 28.4 }, { 0, 10, 10, 0 }, { 5, -5, -3, 9 } } do
		local t = MapFit.yaw(case[1], case[2], case[3], case[4])
		local x, z = turn(case[1], case[2], t)
		local same = math.atan2(x, z) - math.atan2(case[3], case[4])
		same = (same + math.pi) % (2 * math.pi) - math.pi
		assert(math.abs(same) < 1e-9, "gate points at the portal")
	end
	assert(MapFit.yaw(0, 0, 5, 5) == 0 and MapFit.yaw(5, 5, 0, 0) == 0, "no direction, no turn")
end

tests["MapFit: low pieces are walked through, tall ones are not"] = function()
	assert(MapFit.isLow(53.5, 52), "frosting 1.5 above the floor")
	assert(MapFit.isLow(50, 52), "a piece below the floor")
	assert(not MapFit.isLow(54.5, 52), "exactly LOW above is tall")
	assert(not MapFit.isLow(70, 52), "a hut")
end

tests["MapFit: critters are lifted only a jump's height"] = function()
	assert(MapFit.canLift(1.5) and MapFit.canLift(6), "a small step")
	assert(not MapFit.canLift(13) and not MapFit.canLift(36), "a mound or a cliff is too high")
	assert(not MapFit.canLift(0) and not MapFit.canLift(-2), "nothing to lift")
end

return tests

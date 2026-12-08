-- Gate tests for D27 S2b (PLAN.md section 22): UI kit maths.
local UiMath = require("../src/shared/UiMath")

local tests = {}

tests["UiMath: tap targets are never below 44 points"] = function()
	assert(UiMath.tapSize(27) == 44, "27 not raised")
	assert(UiMath.tapSize(60) == 60, "60 changed")
end

tests["UiMath: a count-up ends exactly on the target and never overshoots"] = function()
	local steps = UiMath.countSteps(5, 125, 12)
	assert(#steps == 12, "step count")
	assert(steps[12] == 125, "last step " .. steps[12])
	local last = 5
	for _, v in steps do
		assert(v >= last and v <= 125, "not monotonic or overshoot")
		last = v
	end
	local down = UiMath.countSteps(100, 40, 5)
	assert(down[5] == 40 and down[1] < 100, "counting down")
	assert(#UiMath.countSteps(1, 2, 0) == 1, "zero steps clamped to one")
end

tests["UiMath: menu buttons fan upward without overlapping"] = function()
	local offsets = UiMath.fanOffsets(4, 64, 10)
	assert(#offsets == 4)
	for i = 2, 4 do
		assert(offsets[i - 1].y - offsets[i].y >= 64, "buttons overlap")
	end
	assert(offsets[1].y < 0, "fan goes up")
end

tests["UiMath: name tags fade with distance"] = function()
	assert(UiMath.tagFade(10, 120, 160) == 1)
	assert(UiMath.tagFade(200, 120, 160) == 0)
	assert(math.abs(UiMath.tagFade(140, 120, 160) - 0.5) < 1e-9)
end

return tests

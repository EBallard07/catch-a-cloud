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

tests["UiMath: panels shrink to fit a short phone, never grow, never vanish"] = function()
	assert(UiMath.fitScale(330, 300, 700, 600) == 1, "a panel that fits stays full size")
	local f = UiMath.fitScale(400, 600, 1000, 300)
	assert(math.abs(f - 0.5) < 1e-9, "height decides: 300 / 600")
	assert(math.abs(UiMath.fitScale(800, 100, 400, 1000) - 0.5) < 1e-9, "width decides too")
	assert(UiMath.fitScale(400, 2000, 1000, 300) == UiMath.FIT_FLOOR, "never below the floor")
	assert(UiMath.fitScale(0, 100, 400, 300) == 1, "no size, no change")
	assert(UiMath.fitScale(0 / 0, 100, 400, 300) == 1, "NaN refused")
end

tests["UiMath: the world card sits between the toast and the hint"] = function()
	local y, s = UiMath.fitBetween(250, 431, 122, 74)
	assert(math.abs(y - (122 + 235 / 2)) < 1e-9, "centred in the space left")
	assert(math.abs(s - 235 / 250) < 1e-9, "scaled to the space")
	local y2, s2 = UiMath.fitBetween(250, 600, 122, 74)
	assert(s2 == 1 and y2 > 250, "a tall screen keeps full size, below the toast")
end

tests["UiMath: prices stay short on phone buttons"] = function()
	assert(UiMath.shortPrice(600) == "600", "small as is")
	assert(UiMath.shortPrice(25000) == "25,000", "commas under 100K")
	assert(UiMath.shortPrice(150000) == "150K", "thousands")
	assert(UiMath.shortPrice(2000000) == "2M", "millions")
	assert(UiMath.shortPrice(1200000) == "1.2M", "one decimal")
	assert(UiMath.shortPrice(2500000) == "2.5M", "level 9")
end

return tests

local Rng = require("../src/shared/Rng")

local tests = {}

tests["Rng: same seed gives the same sequence"] = function()
	local a, b = Rng.new(12345), Rng.new(12345)
	for _ = 1, 100 do
		assert(a:next() == b:next(), "sequences diverged")
	end
end

tests["Rng: values stay in [0, 1)"] = function()
	local r = Rng.new(99)
	for _ = 1, 5000 do
		local v = r:next()
		assert(v >= 0 and v < 1, "out of range: " .. v)
	end
end

tests["Rng: different seeds differ"] = function()
	assert(Rng.new(1):next() ~= Rng.new(2):next(), "seeds 1 and 2 matched")
end

tests["Rng: roughly uniform"] = function()
	local r = Rng.new(2024)
	local sum = 0
	for _ = 1, 10000 do
		sum += r:next()
	end
	local mean = sum / 10000
	assert(math.abs(mean - 0.5) < 0.02, "mean " .. mean)
end

return tests

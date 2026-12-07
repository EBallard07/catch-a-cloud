local RateLimiter = require("../src/shared/RateLimiter")

local tests = {}

tests["RateLimiter: allows a burst then refuses"] = function()
	local limiter = RateLimiter.new(1, 3)
	for i = 1, 3 do
		assert(limiter:allow("p", 0), "call " .. i .. " refused")
	end
	assert(not limiter:allow("p", 0), "4th call in the same instant allowed")
end

tests["RateLimiter: refills over time up to the burst"] = function()
	local limiter = RateLimiter.new(2, 2)
	assert(limiter:allow("p", 0) and limiter:allow("p", 0), "burst refused")
	assert(not limiter:allow("p", 0.1), "refilled too fast")
	assert(limiter:allow("p", 0.6), "did not refill after 0.6 s at 2/s")
	assert(limiter:allow("p", 100) and limiter:allow("p", 100), "long wait should refill to burst")
	assert(not limiter:allow("p", 100), "refilled past the burst")
end

tests["RateLimiter: keys are independent"] = function()
	local limiter = RateLimiter.new(1, 1)
	assert(limiter:allow("a", 0), "a refused")
	assert(limiter:allow("b", 0), "b refused because of a")
	assert(not limiter:allow("a", 0), "a allowed twice")
end

tests["RateLimiter: a clock going backwards adds no tokens"] = function()
	local limiter = RateLimiter.new(1, 1)
	assert(limiter:allow("p", 100), "first call refused")
	assert(not limiter:allow("p", 50), "backwards clock refilled the bucket")
	assert(not limiter:allow("p", 100.5), "refilled from the earlier time")
	assert(limiter:allow("p", 101), "did not refill after a real second")
end

tests["RateLimiter: forget resets a key"] = function()
	local limiter = RateLimiter.new(1, 1)
	assert(limiter:allow("p", 0), "first call refused")
	limiter:forget("p")
	assert(limiter:allow("p", 0), "forget did not reset")
end

return tests

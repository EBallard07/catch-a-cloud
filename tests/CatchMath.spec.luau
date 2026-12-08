local CatchMath = require("../src/shared/CatchMath")

local tests = {}

local RULES = { duration = 2.5, sampleInterval = 0.1, hitRadius = 0.12, maxSpeed = 6, passFraction = 0.6 }

local function perfectSamples(p): { any }
	local s = {}
	local t = 0
	while t <= RULES.duration do
		local x, y = CatchMath.trackTarget(p, t)
		table.insert(s, { t = t, x = x, y = y })
		t += RULES.sampleInterval
	end
	return s
end

tests["Track: perfect tracking passes"] = function()
	local p = CatchMath.trackParams(123, 1)
	local ok, fraction = CatchMath.scoreTrack(p, RULES, perfectSamples(p))
	assert(ok and fraction == 1, "expected pass with 1.0, got " .. fraction)
end

tests["Track: standing still at centre fails"] = function()
	local p = CatchMath.trackParams(123, 1)
	local s = perfectSamples(p)
	for _, sample in s do
		sample.x, sample.y = 0.5, 0.5
	end
	local ok = CatchMath.scoreTrack(p, RULES, s)
	assert(not ok, "idle reticle should not pass")
end

tests["Track: rejects too few samples"] = function()
	local p = CatchMath.trackParams(5, 1)
	local s = perfectSamples(p)
	local short = { s[1], s[2], s[3] }
	local ok, _, reason = CatchMath.scoreTrack(p, RULES, short)
	assert(not ok and reason == "too_few")
end

tests["Track: rejects teleporting reticle"] = function()
	local p = CatchMath.trackParams(5, 1)
	local s = perfectSamples(p)
	s[5] = { t = s[4].t + 0.001, x = 0, y = 0 }
	s[6] = { t = s[4].t + 0.002, x = 1, y = 1 }
	local ok, _, reason = CatchMath.scoreTrack(p, RULES, s)
	assert(not ok and (reason == "too_fast" or reason == "not_monotonic"), "reason " .. tostring(reason))
end

tests["Track: rejects NaN and wrong types"] = function()
	local p = CatchMath.trackParams(5, 1)
	local s = perfectSamples(p)
	s[3] = { t = 0 / 0, x = 0.5, y = 0.5 }
	local ok, _, reason = CatchMath.scoreTrack(p, RULES, s)
	assert(not ok and reason == "bad_sample")
	local ok2, _, reason2 = CatchMath.scoreTrack(p, RULES, "nope" :: any)
	assert(not ok2 and reason2 == "bad_type")
end

tests["Track: rejects stopping early"] = function()
	local p = CatchMath.trackParams(5, 1)
	local s = perfectSamples(p)
	local trimmed = {}
	for i = 1, 20 do
		trimmed[i] = s[i]
	end
	local ok, _, reason = CatchMath.scoreTrack(p, RULES, trimmed)
	assert(not ok and reason == "ended_early", "reason " .. tostring(reason))
end

tests["Track: target stays inside the field"] = function()
	for seed = 1, 30 do
		local p = CatchMath.trackParams(seed, 1.7)
		for t = 0, 3, 0.05 do
			local x, y = CatchMath.trackTarget(p, t)
			assert(x > 0.1 and x < 0.9 and y > 0.1 and y < 0.9, "target left the field")
		end
	end
end

return tests

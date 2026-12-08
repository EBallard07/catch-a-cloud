-- Gate tests for D27 S3 (PLAN.md section 22): cloud names.
local CloudNames = require("../src/shared/CloudNames")

local tests = {}

tests["CloudNames: the same seed always gives the same name"] = function()
	assert(CloudNames.firstName(12345) == CloudNames.firstName(12345))
	assert(CloudNames.full(7, "Moon Cloud") == CloudNames.firstName(7) .. " the Moon Cloud")
end

tests["CloudNames: different seeds spread over the list"] = function()
	local seen = {}
	for seed = 1, 400 do
		seen[CloudNames.firstName(seed * 7919)] = true
	end
	local n = 0
	for _ in seen do
		n += 1
	end
	assert(n == #CloudNames.NAMES, "names used: " .. n)
end

tests["CloudNames: bad seeds still give a name"] = function()
	assert(CloudNames.firstName(nil) == CloudNames.NAMES[1])
	assert(CloudNames.firstName(0 / 0) == CloudNames.NAMES[1])
	assert(type(CloudNames.firstName(-3.7)) == "string")
end

tests["CloudNames: names are short and unique"] = function()
	local seen = {}
	for _, name in CloudNames.NAMES do
		assert(#name <= 8, "too long for a phone toast: " .. name)
		assert(not seen[name], "duplicate " .. name)
		seen[name] = true
	end
end

return tests

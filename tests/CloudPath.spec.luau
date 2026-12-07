local CloudPath = require("../src/shared/CloudPath")

local tests = {}

tests["CloudPath: deterministic for a seed"] = function()
	local a = CloudPath.params(777, 10, 1)
	local b = CloudPath.params(777, 10, 1)
	local ax, ay, az = CloudPath.position(a, 0, 50, 0, 12.3)
	local bx, by, bz = CloudPath.position(b, 0, 50, 0, 12.3)
	assert(ax == bx and ay == by and az == bz, "positions differ")
end

tests["CloudPath: never wanders past its reach"] = function()
	for seed = 1, 50 do
		local p = CloudPath.params(seed, 12, 1.5)
		local reach = CloudPath.maxReach(p)
		for t = 0, 600, 3.7 do
			local x, y, z = CloudPath.offset(p, t)
			local d = math.sqrt(x * x + y * y + z * z)
			assert(d <= reach + 1e-6, "seed " .. seed .. " exceeded reach")
			assert(math.abs(x) <= 12 + 1e-6 and math.abs(z) <= 12 + 1e-6, "outside drift radius")
		end
	end
end

tests["CloudPath: moves slowly enough to catch"] = function()
	-- max horizontal speed is driftRadius * angular speed; keep under 4 studs/s
	local p = CloudPath.params(42, 10, 1)
	local x0, _, z0 = CloudPath.offset(p, 10)
	local x1, _, z1 = CloudPath.offset(p, 11)
	local speed = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
	assert(speed < 4, "too fast: " .. speed)
end

return tests

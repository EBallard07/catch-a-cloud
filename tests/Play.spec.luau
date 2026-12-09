--!strict
-- Island play maths (D30, PLAN.md section 25).
local Play = require("../src/shared/Play")

local tests = {}
local G = 196.2

local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-6)
end

tests["Play: an aimed jump lands on its target"] = function()
	local up = Play.upFor(20, G)
	local vx, vz, t = Play.aim(0, 0, 0, 12, 8, -6, up, G)
	assert(vx and vz and t, "a reachable target gets an aim")
	-- fly the jump: at time t it must be at the target
	local x, y, z = vx * t, up * t - G * t * t / 2, vz * t
	assert(near(x, 12, 1e-4) and near(y, 8, 1e-4) and near(z, -6, 1e-4), "lands on the target")
	assert(up - G * t < 0, "lands on the way down, so the child drops onto the top")
end

tests["Play: a target too high gets no aim"] = function()
	local up = Play.upFor(5, G)
	assert(Play.aim(0, 0, 0, 3, 9, 0, up, G) == nil, "cannot reach 9 studs with a 5 stud jump")
	assert(Play.upFor(-3, G) == 0, "no negative rise")
end

tests["Play: the star trail goes in order and never punishes a wrong step"] = function()
	local p, e = Play.starStep(0, 1, 3)
	assert(p == 1 and e == "advance", "first pad lights")
	p, e = Play.starStep(1, 3, 3)
	assert(p == 1 and e == "wrong", "skipping ahead keeps progress")
	p, e = Play.starStep(1, 1, 3)
	assert(p == 1 and e == "repeat", "touching a lit pad again changes nothing")
	p, e = Play.starStep(1, 2, 3)
	assert(p == 2 and e == "advance", "second pad lights")
	p, e = Play.starStep(2, 3, 3)
	assert(p == 3 and e == "finish", "third pad finishes")
	p, e = Play.starStep(3, 1, 3)
	assert(p == 3 and e == "busy", "no new trail while the bunny hops")
end

tests["Play: the bubble ride starts and ends at the dock and stays on its loop"] = function()
	local ride: Play.Ride = {
		cx = 10,
		cy = 50,
		cz = -20,
		radius = 22,
		height = 12,
		seconds = 16,
		rise = 1.5,
		startAngle = 0,
	}
	local x0, y0, z0, done0 = Play.ridePoint(ride, 0)
	assert(near(x0, 32) and near(y0, 50) and near(z0, -20) and not done0, "starts at the dock")
	local x1, y1, z1, done1 = Play.ridePoint(ride, 16)
	assert(near(x1, 32, 1e-4) and near(y1, 50, 1e-4) and near(z1, -20, 1e-4) and done1, "ends at the dock")
	for t = 0, 16, 0.5 do
		local x, y, z = Play.ridePoint(ride, t)
		local r = math.sqrt((x - 10) ^ 2 + (z + 20) ^ 2)
		assert(near(r, 22, 1e-4), "stays on the loop at t=" .. t)
		assert(y >= 50 - 1e-6 and y <= 50 + 12.5 + 1e-6, "height in range at t=" .. t)
	end
	local _, ymid = Play.ridePoint(ride, 8)
	assert(ymid > 60, "high in the middle")
	assert(select(4, Play.ridePoint(ride, 30)), "past the loop is done")
end

tests["Play: the nearest pad is picked"] = function()
	local pads = { { 0, 0 }, { 10, 0 }, { 0, 10 } }
	assert(Play.nearest(pads, 8, 1) == 2, "nearest is the second")
	assert(Play.nearest({}, 0, 0) == nil, "no pads, no answer")
end

return tests

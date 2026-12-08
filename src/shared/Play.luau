--!strict
-- Island play (D30, PLAN.md section 25): the maths behind the Candy Sky jelly
-- cubes, the Starry Night star trail and the Bubble Bay ride. Pure numbers, no
-- Roblox types, so every rule is tested in Lune (tests/Play.spec).

local Play = {}

-- The horizontal speed that carries a jump launched straight up at `up`
-- studs/s from (fx, fy, fz) down onto (tx, ty, tz), and the flight time.
-- nil when `up` cannot reach the target's height.
function Play.aim(
	fx: number,
	fy: number,
	fz: number,
	tx: number,
	ty: number,
	tz: number,
	up: number,
	gravity: number
): (number?, number?, number?)
	local disc = up * up - 2 * gravity * (ty - fy)
	if disc < 0 or gravity <= 0 then
		return nil, nil, nil
	end
	local t = (up + math.sqrt(disc)) / gravity -- the later root: landing on the way down
	if t <= 0 then
		return nil, nil, nil
	end
	return (tx - fx) / t, (tz - fz) / t, t
end

-- The launch speed that peaks `rise` studs above the start.
function Play.upFor(rise: number, gravity: number): number
	return math.sqrt(2 * gravity * math.max(0, rise))
end

export type StarEvent = "advance" | "finish" | "repeat" | "wrong" | "busy"

-- One touch on star pad `step` (1..total) with `progress` pads lit so far.
-- Returns the new progress and what happened. A wrong step keeps progress, so
-- the child is never sent back to the start.
function Play.starStep(progress: number, step: number, total: number): (number, StarEvent)
	if progress >= total then
		return progress, "busy" -- the bunny is still hopping
	elseif step == progress + 1 then
		return step, if step == total then "finish" else "advance"
	elseif step <= progress then
		return progress, "repeat"
	end
	return progress, "wrong"
end

export type Ride = {
	cx: number,
	cy: number,
	cz: number,
	radius: number,
	height: number, -- studs above the dock at full height
	seconds: number, -- one loop
	rise: number, -- seconds to float up at the start (and down at the end)
	startAngle: number, -- radians: where the dock sits on the loop
}

-- Where the bubble is `t` seconds into a ride, and whether the loop is over.
-- It starts and ends at the dock (on the loop at startAngle), floating up at
-- the start and settling down at the end, with a gentle bob between.
function Play.ridePoint(ride: Ride, t: number): (number, number, number, boolean)
	local tt = math.clamp(t, 0, ride.seconds)
	local angle = ride.startAngle + 2 * math.pi * tt / ride.seconds
	local up = math.min(1, tt / ride.rise, (ride.seconds - tt) / ride.rise)
	local lift = ride.height * (1 - (1 - up) * (1 - up)) -- ease out
	local bob = math.sin(tt * 3) * 0.5 * up
	return ride.cx + math.cos(angle) * ride.radius,
		ride.cy + lift + bob,
		ride.cz + math.sin(angle) * ride.radius,
		t >= ride.seconds
end

-- The index of the point nearest (x, z) in a list of { x, z }, or nil.
function Play.nearest(points: { { number } }, x: number, z: number): number?
	local best, bestD = nil, math.huge
	for i, p in points do
		local d = (p[1] - x) ^ 2 + (p[2] - z) ^ 2
		if d < bestD then
			best, bestD = i, d
		end
	end
	return best
end

return Play

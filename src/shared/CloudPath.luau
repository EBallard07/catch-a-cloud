--!strict
-- Deterministic cloud drift. Given a cloud's seed, home point and speed, returns
-- its position at any server time. The server uses this to validate catch range;
-- clients use it to animate clouds smoothly without per-frame replication.
-- Pure Luau: positions are plain numbers, not Vector3.

local Rng = if script then require(script.Parent.Rng) else require("./Rng")

local CloudPath = {}

export type PathParams = {
	ax: number,
	ay: number,
	az: number,
	wx: number,
	wy: number,
	wz: number,
	px: number,
	py: number,
	pz: number,
}

-- Builds motion parameters from a seed. `driftRadius` is the max horizontal
-- distance from home, `speed` scales how quickly the cloud wanders.
function CloudPath.params(seed: number, driftRadius: number, speed: number): PathParams
	local rng = Rng.new(seed)
	local tau = math.pi * 2
	return {
		ax = driftRadius * rng:range(0.6, 1.0),
		az = driftRadius * rng:range(0.6, 1.0),
		ay = rng:range(0.8, 2.0),
		wx = speed * rng:range(0.08, 0.14),
		wz = speed * rng:range(0.08, 0.14),
		wy = rng:range(0.5, 0.9),
		px = rng:range(0, tau),
		pz = rng:range(0, tau),
		py = rng:range(0, tau),
	}
end

-- Position offset from home at time `t` (seconds since the cloud spawned).
function CloudPath.offset(p: PathParams, t: number): (number, number, number)
	return p.ax * math.sin(p.wx * t + p.px),
		p.ay * math.sin(p.wy * t + p.py),
		p.az * math.sin(p.wz * t + p.pz)
end

-- Absolute position at time `t`.
function CloudPath.position(
	p: PathParams,
	homeX: number,
	homeY: number,
	homeZ: number,
	t: number
): (number, number, number)
	local ox, oy, oz = CloudPath.offset(p, t)
	return homeX + ox, homeY + oy, homeZ + oz
end

-- Upper bound on how far a cloud can be from home, used for sanity checks.
function CloudPath.maxReach(p: PathParams): number
	return math.sqrt(p.ax * p.ax + p.ay * p.ay + p.az * p.az)
end

return CloudPath

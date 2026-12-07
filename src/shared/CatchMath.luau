--!strict
-- Pure scoring rules for both catch styles (decision D15: prototype A and B).
-- The server is the only authority that applies these to grant a catch; the
-- client uses the same functions to draw the minigame.

local Rng = if script then require(script.Parent.Rng) else require("./Rng")

local CatchMath = {}

------------------------------------------------------------------------
-- Style A: timing ring. A ring shrinks from scale 1 to 0 every `period`
-- seconds. The player taps when it overlaps the target band.
------------------------------------------------------------------------

function CatchMath.ringScale(elapsed: number, period: number): number
	if elapsed < 0 then
		return 1
	end
	local phase = (elapsed % period) / period
	return 1 - phase
end

-- Returns true if a tap at `elapsed` lands inside the band centred on
-- `target` with total width `window` (both in ring-scale units).
-- `graceSeconds` widens the band to forgive small timing or network error.
function CatchMath.isRingHit(
	elapsed: number,
	period: number,
	target: number,
	window: number,
	graceSeconds: number
): boolean
	if elapsed < 0 then
		return false
	end
	local scale = CatchMath.ringScale(elapsed, period)
	-- convert grace time into ring-scale units (ring moves 1/period per second)
	local grace = graceSeconds / period
	return math.abs(scale - target) <= window / 2 + grace
end

------------------------------------------------------------------------
-- Style B: drag to track. A target dot wobbles inside a unit square; the
-- player keeps their reticle on it. Coordinates are normalised 0..1.
------------------------------------------------------------------------

export type TrackParams = {
	ax: number,
	ay: number,
	wx: number,
	wy: number,
	px: number,
	py: number,
}

function CatchMath.trackParams(seed: number, difficulty: number): TrackParams
	local rng = Rng.new(seed + 7919)
	local tau = math.pi * 2
	return {
		ax = rng:range(0.22, 0.32),
		ay = rng:range(0.22, 0.32),
		wx = difficulty * rng:range(0.9, 1.4),
		wy = difficulty * rng:range(1.1, 1.7),
		px = rng:range(0, tau),
		py = rng:range(0, tau),
	}
end

function CatchMath.trackTarget(p: TrackParams, elapsed: number): (number, number)
	return 0.5 + p.ax * math.sin(p.wx * elapsed + p.px), 0.5 + p.ay * math.sin(p.wy * elapsed + p.py)
end

export type Sample = { t: number, x: number, y: number }

export type TrackRules = {
	duration: number, -- seconds the player must track
	sampleInterval: number, -- expected seconds between samples
	hitRadius: number, -- normalised distance counted as "on target"
	maxSpeed: number, -- max reticle speed, normalised units per second
	passFraction: number, -- share of samples that must be on target
}

-- Validates and scores a list of samples. Returns (passed, fraction, reason).
-- Rejects malformed or implausible input instead of trusting it.
function CatchMath.scoreTrack(p: TrackParams, rules: TrackRules, samples: { any }): (boolean, number, string?)
	if type(samples) ~= "table" then
		return false, 0, "bad_type"
	end
	local expected = rules.duration / rules.sampleInterval
	local count = #samples
	if count < expected * 0.6 then
		return false, 0, "too_few"
	end
	if count > expected * 1.5 + 2 then
		return false, 0, "too_many"
	end

	local hits = 0
	local lastT, lastX, lastY = -math.huge, 0, 0
	for i = 1, count do
		local s = samples[i]
		if type(s) ~= "table" then
			return false, 0, "bad_sample"
		end
		local t, x, y = s.t, s.x, s.y
		if type(t) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
			return false, 0, "bad_sample"
		end
		-- reject NaN / infinity
		if t ~= t or x ~= x or y ~= y or math.abs(t) == math.huge then
			return false, 0, "bad_sample"
		end
		if t < 0 or t > rules.duration + 0.5 then
			return false, 0, "out_of_window"
		end
		if x < -0.05 or x > 1.05 or y < -0.05 or y > 1.05 then
			return false, 0, "out_of_bounds"
		end
		if t <= lastT then
			return false, 0, "not_monotonic"
		end
		if i > 1 then
			local dt = t - lastT
			local dist = math.sqrt((x - lastX) ^ 2 + (y - lastY) ^ 2)
			if dist / math.max(dt, 1e-3) > rules.maxSpeed then
				return false, 0, "too_fast"
			end
		end
		local tx, ty = CatchMath.trackTarget(p, t)
		if math.sqrt((x - tx) ^ 2 + (y - ty) ^ 2) <= rules.hitRadius then
			hits += 1
		end
		lastT, lastX, lastY = t, x, y
	end
	-- the last sample must reach near the end of the tracking window
	if lastT < rules.duration * 0.85 then
		return false, 0, "ended_early"
	end
	local fraction = hits / count
	return fraction >= rules.passFraction, fraction, nil
end

return CatchMath

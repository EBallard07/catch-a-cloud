--!strict
-- Cloud Storm and Sun Drop maths (D24, PLAN.md section 19). Pure Luau with no
-- Roblox types: positions are plain numbers, so Lune can test everything.

local Activities = {}

export type StormConfig = {
	EverySeconds: number,
	Jitter: number,
	HPPerPlayer: number,
	HPMin: number,
	HPMax: number,
}

-- The Storm King's HP: HPPerPlayer per player, clamped to HPMin..HPMax (D28e).
function Activities.stormHP(cfg: any, players: number): number
	local n = math.max(1, math.floor(players))
	return math.clamp(cfg.HPPerPlayer * n, cfg.HPMin, cfg.HPMax)
end

-- W2 (2026-12-17): Sunbeams for one player when the King is driven off, before
-- the Weather Vane. `hits` is this player's hits, `top` the most anyone hit.
function Activities.stormReward(cfg: any, hits: number, top: number): number
	if hits <= 0 then
		return 0
	end
	local base = cfg.Reward + math.min(cfg.RewardHitCap, cfg.RewardPerHit * hits)
	if hits >= top then
		base *= 1 + cfg.TopHitterBonus
	end
	return math.floor(base)
end

-- Seconds until the next storm. `roll` is a random number in [0, 1).
function Activities.stormWait(cfg: StormConfig, roll: number): number
	local r = math.clamp(roll, 0, 1)
	return cfg.EverySeconds * (1 - cfg.Jitter + 2 * cfg.Jitter * r)
end

-- A random point on a disc of `radius` around (cx, cz), spread evenly (the
-- square root keeps points from bunching in the middle). Rolls are in [0, 1).
function Activities.dropPoint(
	cx: number,
	cz: number,
	radius: number,
	rollA: number,
	rollB: number
): (number, number)
	local r = math.max(0, radius) * math.sqrt(math.clamp(rollA, 0, 1))
	local angle = math.clamp(rollB, 0, 1) * math.pi * 2
	return cx + math.cos(angle) * r, cz + math.sin(angle) * r
end

-- May a player at (px, py, pz) collect a drop at (dx, dy, dz)?
function Activities.inReach(
	px: number,
	py: number,
	pz: number,
	dx: number,
	dy: number,
	dz: number,
	range: number
): boolean
	local x, y, z = px - dx, py - dy, pz - dz
	return x * x + y * y + z * z <= range * range
end

return Activities

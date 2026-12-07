--!strict
-- Seeded layouts for the D22 look (PLAN.md section 17): where island decoration
-- goes, and where the cloud sea and far islands sit. Pure Luau with plain
-- numbers, so it runs in Studio (the DecorateIsland tool, AmbienceController)
-- and under Lune tests. The same seed always gives the same layout.

local Rng = if script then require(script.Parent.Rng) else require("./Rng")

local SkyLayout = {}

export type Zone = { x: number, z: number, r: number } -- keep-out circle
export type Point = { x: number, z: number }
export type Kind = {
	kind: string,
	count: number,
	spacing: number, -- studs kept clear around each item of this kind
	minR: number?, -- distance from the island centre, defaults to opts.innerClear
	maxR: number?, -- defaults to opts.radius
}
export type ScatterOptions = {
	radius: number, -- usable island radius
	innerClear: number, -- nothing closer to the centre than this
	zones: { Zone }, -- keep out (spawn, trees, a pond)
	paths: { Point }, -- path ends; each path runs straight from the centre
	pathClear: number, -- studs kept clear on each side of a path
	kinds: { Kind },
}
export type Item = { kind: string, x: number, z: number, scale: number, turn: number, variant: number }
export type RingItem = { x: number, y: number, z: number, angle: number, scale: number, variant: number }

local TRIES = 60

-- Distance from (px, pz) to the segment (ax, az)-(bx, bz).
function SkyLayout.distanceToSegment(
	px: number,
	pz: number,
	ax: number,
	az: number,
	bx: number,
	bz: number
): number
	local dx, dz = bx - ax, bz - az
	local lengthSq = dx * dx + dz * dz
	local t = if lengthSq > 0 then math.clamp(((px - ax) * dx + (pz - az) * dz) / lengthSq, 0, 1) else 0
	local cx, cz = ax + dx * t, az + dz * t
	return math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2)
end

-- Is this spot allowed, ignoring other placed items?
function SkyLayout.isClear(opts: ScatterOptions, x: number, z: number, keep: number): boolean
	local r = math.sqrt(x * x + z * z)
	if r < opts.innerClear or r > opts.radius - keep then
		return false
	end
	for _, zone in opts.zones do
		if math.sqrt((x - zone.x) ^ 2 + (z - zone.z) ^ 2) < zone.r + keep then
			return false
		end
	end
	for _, path in opts.paths do
		if SkyLayout.distanceToSegment(x, z, 0, 0, path.x, path.z) < opts.pathClear + keep then
			return false
		end
	end
	return true
end

-- Places each kind in turn by trying random spots until one fits. Kinds listed
-- first get the pick of the island. An item that finds no spot is left out.
function SkyLayout.scatter(seed: number, opts: ScatterOptions): { Item }
	local rng = Rng.new(seed)
	local placed: { Item } = {}
	local spacingOf: { number } = {}
	for _, kind in opts.kinds do
		local minR = kind.minR or opts.innerClear
		local maxR = kind.maxR or opts.radius
		local keep = kind.spacing / 2
		for _ = 1, kind.count do
			for _ = 1, TRIES do
				local angle = rng:range(0, 2 * math.pi)
				-- square root keeps spots even across the disc, not bunched at the centre
				local r = math.sqrt(rng:range(minR * minR, maxR * maxR))
				local x, z = math.cos(angle) * r, math.sin(angle) * r
				local ok = SkyLayout.isClear(opts, x, z, keep)
				if ok then
					for i, other in placed do
						local need = keep + spacingOf[i] / 2
						if (x - other.x) ^ 2 + (z - other.z) ^ 2 < need * need then
							ok = false
							break
						end
					end
				end
				if ok then
					table.insert(placed, {
						kind = kind.kind,
						x = x,
						z = z,
						scale = rng:range(0.75, 1.3),
						turn = rng:range(0, 2 * math.pi),
						variant = math.floor(rng:range(1, 4.999)),
					})
					table.insert(spacingOf, kind.spacing)
					break
				end
			end
		end
	end
	return placed
end

-- Spreads count items evenly around a ring (with a little jitter), each at a
-- random distance in [minR, maxR] and height in [minY, maxY].
function SkyLayout.ring(
	seed: number,
	count: number,
	minR: number,
	maxR: number,
	minY: number,
	maxY: number
): { RingItem }
	local rng = Rng.new(seed)
	local items: { RingItem } = {}
	local step = 2 * math.pi / count
	for i = 1, count do
		local angle = (i - 1) * step + rng:range(-0.35, 0.35) * step
		local r = rng:range(minR, maxR)
		table.insert(items, {
			x = math.cos(angle) * r,
			y = rng:range(minY, maxY),
			z = math.sin(angle) * r,
			angle = angle,
			scale = rng:range(0.7, 1.3),
			variant = math.floor(rng:range(1, 4.999)),
		})
	end
	return items
end

return SkyLayout

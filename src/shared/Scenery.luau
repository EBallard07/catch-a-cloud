--!strict
-- Where scenery props stand (Emile, 2026-12-14: "The islands shouldn't be bare
-- and empty"). Pure Luau: the caller passes the land, what to keep clear and
-- the random source, so Lune can test it and every server builds the same
-- island from the same seed.
--
-- Props grow in clusters, each with a theme (a grove, a meadow, a rock garden,
-- cloud tufts), so the land reads as places rather than noise. Every prop is
-- on the land, outside every keep-out circle and lane, and at least its kind's
-- gap from every other prop.

local Scenery = {}

export type Circle = { x: number, z: number, r: number }
export type Lane = { x: number, z: number, dx: number, dz: number, from: number, to: number, half: number }
export type Prop = { kind: string, x: number, z: number, yaw: number, scale: number }

export type Params = {
	land: { Circle },
	keepOut: { Circle },
	lanes: { Lane },
	themes: { [string]: { [string]: number } },
	gap: { [string]: number },
	clusters: number,
	props: number,
	clusterRadius: number,
	edge: number,
	scale: { number },
	tries: number,
	taken: { Prop }?, -- props already placed (lamp posts), kept clear of
}

local function sortedKeys(t: { [string]: any }): { string }
	local keys = {}
	for k in t do
		table.insert(keys, k)
	end
	table.sort(keys)
	return keys
end

-- A weighted pick from `weights` (sorted by key, so every server agrees).
function Scenery.pickWeighted(weights: { [string]: number }, roll: number): string
	local keys = sortedKeys(weights)
	local total = 0
	for _, k in keys do
		total += math.max(weights[k], 0)
	end
	local target = math.clamp(roll, 0, 0.999999) * total
	local acc = 0
	for _, k in keys do
		acc += math.max(weights[k], 0)
		if target < acc then
			return k
		end
	end
	return keys[#keys]
end

-- Is (x, z) on the land, `edge` share in from each circle's rim?
function Scenery.onLand(land: { Circle }, edge: number, x: number, z: number): boolean
	for _, c in land do
		local r = c.r * edge
		if (c.x - x) ^ 2 + (c.z - z) ^ 2 <= r * r then
			return true
		end
	end
	return false
end

function Scenery.inCircles(circles: { Circle }, x: number, z: number): boolean
	for _, c in circles do
		if (c.x - x) ^ 2 + (c.z - z) ^ 2 < c.r * c.r then
			return true
		end
	end
	return false
end

-- Is (x, z) within a lane: `half` studs either side of the line from the
-- lane's start along (dx, dz), between `from` and `to` studs out?
function Scenery.inLanes(lanes: { Lane }, x: number, z: number): boolean
	for _, l in lanes do
		local px, pz = x - l.x, z - l.z
		local along = px * l.dx + pz * l.dz
		if along >= l.from - l.half and along <= l.to + l.half then
			local side = math.abs(px * -l.dz + pz * l.dx)
			if side < l.half then
				return true
			end
		end
	end
	return false
end

local function clearOf(
	props: { Prop },
	gap: { [string]: number },
	kind: string,
	x: number,
	z: number
): boolean
	local mine = gap[kind] or 4
	for _, p in props do
		local need = math.max(mine, gap[p.kind] or 4)
		if (p.x - x) ^ 2 + (p.z - z) ^ 2 < need * need then
			return false
		end
	end
	return true
end

local function free(params: Params, x: number, z: number): boolean
	return Scenery.onLand(params.land, params.edge, x, z)
		and not Scenery.inCircles(params.keepOut, x, z)
		and not Scenery.inLanes(params.lanes, x, z)
end

-- A random point on the land (bigger circles more often), or nil.
local function landPoint(params: Params, rand: () -> number): (number?, number?)
	local total = 0
	for _, c in params.land do
		total += c.r * c.r
	end
	for _ = 1, params.tries do
		local target = rand() * total
		local acc = 0
		local pick = params.land[#params.land]
		for _, c in params.land do
			acc += c.r * c.r
			if target < acc then
				pick = c
				break
			end
		end
		local a = rand() * math.pi * 2
		local d = math.sqrt(rand()) * pick.r * params.edge
		local x, z = pick.x + math.cos(a) * d, pick.z + math.sin(a) * d
		if free(params, x, z) then
			return x, z
		end
	end
	return nil, nil
end

-- The props for one island. Cluster centres are spread first (each at least
-- a cluster radius from the others when there is room), then props are dealt
-- to the clusters in turn.
function Scenery.scatter(params: Params, rand: () -> number): { Prop }
	local themes = sortedKeys(params.themes)
	local clusters = {}
	for i = 1, params.clusters do
		local bx, bz, bestGap = nil, nil, -1
		for _ = 1, 8 do
			local x, z = landPoint(params, rand)
			if x and z then
				local gap = math.huge
				for _, c in clusters do
					gap = math.min(gap, math.sqrt((c.x - x) ^ 2 + (c.z - z) ^ 2))
				end
				if gap > bestGap then
					bx, bz, bestGap = x, z, gap
				end
				if gap >= params.clusterRadius * 2 then
					break
				end
			end
		end
		if bx and bz then
			table.insert(clusters, { x = bx, z = bz, theme = themes[((i - 1) % #themes) + 1] })
		end
	end
	local placed: { Prop } = {}
	local all: { Prop } = table.clone(params.taken or {})
	if #clusters == 0 then
		return placed
	end
	for i = 1, params.props do
		local c = clusters[((i - 1) % #clusters) + 1]
		local kind = Scenery.pickWeighted(params.themes[c.theme], rand())
		for _ = 1, params.tries do
			local a = rand() * math.pi * 2
			local d = math.sqrt(rand()) * params.clusterRadius
			local x, z = c.x + math.cos(a) * d, c.z + math.sin(a) * d
			if free(params, x, z) and clearOf(all, params.gap, kind, x, z) then
				local lo, hi = params.scale[1], params.scale[2]
				local prop =
					{ kind = kind, x = x, z = z, yaw = rand() * 360, scale = lo + (hi - lo) * rand() }
				table.insert(placed, prop)
				table.insert(all, prop)
				break
			end
		end
	end
	return placed
end

-- Lamp posts down both sides of each lane, every `every` studs, `half` - 1.5
-- studs from its middle line, skipping any spot off the land or in a keep-out.
-- `scale`: the posts' size (1 if left out).
function Scenery.lanePosts(
	lanes: { Lane },
	every: number,
	land: { Circle },
	edge: number,
	keepOut: { Circle },
	scale: number?
): { Prop }
	local posts: { Prop } = {}
	for _, l in lanes do
		local off = l.half - 1.5
		local d = l.from + every / 2
		while d <= l.to do
			for _, side in { -1, 1 } do
				local x = l.x + l.dx * d + -l.dz * off * side
				local z = l.z + l.dz * d + l.dx * off * side
				if Scenery.onLand(land, edge, x, z) and not Scenery.inCircles(keepOut, x, z) then
					table.insert(posts, { kind = "LampPost", x = x, z = z, yaw = 0, scale = scale or 1 })
				end
			end
			d += every
		end
	end
	return posts
end

return Scenery

--!strict
-- Rules for Sky Worlds (D25, PLAN.md section 20): which worlds a save has
-- opened, what opening one costs, and which portal trips are allowed; and
-- the D26 layout maths (ring slots, gaps, cloud spots, bounce speed). Pure
-- Luau with no Roblox globals so Lune can test every path; WorldService and
-- the portal UI share it.

local Worlds = {}

export type Config = {
	Hub: string,
	Order: { string },
	Worlds: { [string]: { id: string, price: number?, order: number, goals: { any }? } },
}

-- Is `worldId` a world in the config?
function Worlds.exists(cfg: Config, worldId: any): boolean
	return type(worldId) == "string" and cfg.Worlds[worldId] ~= nil
end

-- Can this save go to `worldId`? The hub and free worlds are always open.
function Worlds.isOpen(cfg: Config, data: any, worldId: any): boolean
	if not Worlds.exists(cfg, worldId) then
		return false
	end
	local def = cfg.Worlds[worldId]
	if worldId == cfg.Hub or (def.goals == nil and (def.price or 0) <= 0) then
		return true
	end
	return type(data.worlds) == "table" and data.worlds[worldId] == true
end

-- Every open world id, in config order (for the client view).
function Worlds.openList(cfg: Config, data: any): { string }
	local list = {}
	for _, id in cfg.Order do
		if Worlds.isOpen(cfg, data, id) then
			table.insert(list, id)
		end
	end
	return list
end

-- D40: how far a save is on each of a world's goals. `cloudTypes` maps a cloud
-- type to its def (for `world`). Returns a list of { kind, n, have, world? }
-- in config order; empty for a world with no goals.
function Worlds.progress(cfg: Config, data: any, worldId: any, cloudTypes: { [string]: any }): { any }
	local out = {}
	local def = Worlds.exists(cfg, worldId) and cfg.Worlds[worldId]
	if not def or not def.goals then
		return out
	end
	local stats = type(data.stats) == "table" and type(data.stats.catches) == "table" and data.stats.catches
		or {}
	local function count(t: any): number
		local n = 0
		for _, v in (type(t) == "table" and t or {}) do
			if v then
				n += 1
			end
		end
		return n
	end
	for _, goal in def.goals do
		local have = 0
		if goal.kind == "catches" or goal.kind == "worldCatches" then
			for cloudType, c in stats do
				local ct = cloudTypes[cloudType]
				if type(c) == "number" and (goal.kind == "catches" or (ct and ct.world == goal.world)) then
					have += c
				end
			end
		elseif goal.kind == "level" then
			have = type(data.island) == "table" and tonumber(data.island.level) or 1
		elseif goal.kind == "book" then
			have = count(data.book)
		elseif goal.kind == "critters" then
			have = count(data.critters)
		elseif goal.kind == "obby" then
			have = if type(data.plaza) == "table" and data.plaza.obby == true then 1 else 0
		end
		table.insert(out, { kind = goal.kind, n = goal.n, have = math.min(have, goal.n), world = goal.world })
	end
	return out
end

-- D40: opens a Sky World once every goal is done. Nothing is paid. Returns
-- ok, reason ("unknown", "already_open", "goals").
function Worlds.unlock(
	cfg: Config,
	data: any,
	worldId: any,
	cloudTypes: { [string]: any }
): (boolean, string?)
	if not Worlds.exists(cfg, worldId) then
		return false, "unknown"
	end
	if Worlds.isOpen(cfg, data, worldId) then
		return false, "already_open"
	end
	for _, g in Worlds.progress(cfg, data, worldId, cloudTypes) do
		if g.have < g.n then
			return false, "goals"
		end
	end
	data.worlds[worldId] = true
	return true, nil
end

-- Keeps only known, paid world ids set to true; anything else is dropped
-- (a world removed from the config, or broken data). Mutates and returns.
function Worlds.clean(cfg: Config, worlds: any): { [string]: boolean }
	local clean = {}
	if type(worlds) == "table" then
		for id, value in worlds do
			if value == true and Worlds.exists(cfg, id) and id ~= cfg.Hub then
				clean[id] = true
			end
		end
	end
	return clean
end

-- Where a portal leads. A portal named after a world goes there from the hub;
-- the "Home" portal in a world goes back to the hub. Returns the destination,
-- or nil and why: "unknown" or "wrong_side" (the player isn't where the
-- portal stands).
function Worlds.portalTarget(cfg: Config, portal: any, current: any): (string?, string?)
	if portal == "Home" then
		if current == cfg.Hub or not Worlds.exists(cfg, current) then
			return nil, "wrong_side"
		end
		return cfg.Hub, nil
	end
	if not Worlds.exists(cfg, portal) or portal == cfg.Hub then
		return nil, "unknown"
	end
	if current ~= cfg.Hub then
		return nil, "wrong_side"
	end
	return portal, nil
end

-- Layout (D26, PLAN.md section 21) ---------------------------------------

export type Layout = {
	Ring: number,
	Slots: number,
	SlotStart: number,
	GroundY: number,
	Reach: number,
	HubReach: number,
	StreamingRadius: number,
}

-- Degrees of ring slot `slot` (1 to Slots).
function Worlds.slotAngle(layout: Layout, slot: number): number
	return layout.SlotStart + (slot - 1) * (360 / layout.Slots)
end

-- Where a world's centre goes (x, z), from its slot. The hub is at the origin.
function Worlds.slotCenter(layout: Layout, slot: number): (number, number)
	local a = math.rad(Worlds.slotAngle(layout, slot))
	return math.cos(a) * layout.Ring, math.sin(a) * layout.Ring
end

-- The narrowest empty gap, in studs, between two worlds' reaches if every
-- slot were filled (neighbouring slots), and between the hub and any world.
-- Each must be wider than the streaming radius, so a player streams in only
-- the world they are in (Codex review).
function Worlds.gaps(layout: Layout): (number, number)
	local x1, z1 = Worlds.slotCenter(layout, 1)
	local x2, z2 = Worlds.slotCenter(layout, 2)
	local between = math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) - 2 * layout.Reach
	local fromHub = layout.Ring - layout.Reach - layout.HubReach
	return between, fromHub
end

export type Spot = { x: number, y: number, z: number, r: number }

-- The home point of roaming cloud number `index` (1-based) of a world whose
-- islands are `spots` (main island first). Clouds take the spots in turn, so
-- every small island gets clouds too, and each sits `share` of its spot's
-- radius out at `angle` radians. Returns x, z and the spot's ground height.
function Worlds.roamPoint(
	spots: { Spot },
	index: number,
	share: number,
	angle: number
): (number, number, number)
	local spot = spots[((index - 1) % #spots) + 1]
	local d = spot.r * share
	return spot.x + math.cos(angle) * d, spot.z + math.sin(angle) * d, spot.y
end

-- The upward speed that lifts a jumper `height` studs under `gravity`, with
-- the height capped at `maxHeight` (a bounce cloud never throws anyone far).
function Worlds.bounceSpeed(height: any, gravity: number, maxHeight: number): number
	local h = if type(height) == "number" and height == height then height else 0
	h = math.clamp(h, 0, maxHeight)
	return math.sqrt(2 * gravity * h)
end

-- Cloud type ids that live in `worldId`, sorted.
function Worlds.cloudTypesIn(
	cloudTypes: { [string]: { world: string, enabled: boolean } },
	worldId: string
): { string }
	local list = {}
	for id, def in cloudTypes do
		if def.world == worldId and def.enabled then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

-- D36: a home's place on the home ring (x, z), keeping the direction it was
-- placed in, pushed out to `ring` studs from the plaza centre.
function Worlds.homeSite(x: number, z: number, ring: number): (number, number)
	local d = math.sqrt(x * x + z * z)
	if ring <= 0 or d < 1e-6 then
		return x, z
	end
	return x / d * ring, z / d * ring
end

-- D36: where a portal island stands around a home, as (forward, right) studs
-- from the home centre; `angle` is degrees from the home's front.
function Worlds.portalOffset(angle: number, ring: number): (number, number)
	local a = math.rad(angle)
	return math.cos(a) * ring, math.sin(a) * ring
end

-- D36: the narrowest empty gaps, in studs, between two neighbouring homes,
-- between a home and the plaza, and between a home and any Sky World slot,
-- for homes at `count` even angles (the first at 0) on a ring of `homeRing`.
function Worlds.homeGaps(
	layout: Layout,
	homeRing: number,
	homeReach: number,
	count: number
): (number, number, number)
	local step = 2 * math.pi / count
	local between = 2 * homeRing * math.sin(step / 2) - 2 * homeReach
	local fromPlaza = homeRing - homeReach - layout.HubReach
	local fromWorld = math.huge
	for i = 0, count - 1 do
		local hx, hz = math.cos(i * step) * homeRing, math.sin(i * step) * homeRing
		for slot = 1, layout.Slots do
			local wx, wz = Worlds.slotCenter(layout, slot)
			local d = math.sqrt((wx - hx) ^ 2 + (wz - hz) ^ 2) - layout.Reach - homeReach
			fromWorld = math.min(fromWorld, d)
		end
	end
	return between, fromPlaza, fromWorld
end

-- D36: whether a flat point (x, z) counts as standing on a home island that is
-- going away: within its top radius plus `margin` (grown land), but not on the
-- plaza itself, since grown land fans away from the plaza.
function Worlds.standsOnHome(
	x: number,
	z: number,
	home: { x: number, z: number, r: number },
	margin: number,
	plaza: { x: number, z: number, r: number }
): boolean
	local hx, hz = x - home.x, z - home.z
	local px, pz = x - plaza.x, z - plaza.z
	if px * px + pz * pz <= plaza.r * plaza.r then
		return false
	end
	local reach = home.r + margin
	return hx * hx + hz * hz <= reach * reach
end

-- How one part of a portal should look under cfg.PortalLook: the Gate keeps
-- its Neon but is at least GateTransparency see-through; any other Neon part
-- becomes ArchMaterial. Returns the new material name (nil: keep it) and the
-- new transparency (nil: keep it).
function Worlds.portalPart(
	look: any,
	name: string,
	material: string,
	transparency: number
): (string?, number?)
	if name == "Gate" then
		if transparency < look.GateTransparency then
			return nil, look.GateTransparency
		end
		return nil, nil
	end
	if material == "Neon" then
		return look.ArchMaterial, nil
	end
	return nil, nil
end

-- The sparkles' LightEmission under cfg.PortalLook: never brighter than it.
function Worlds.portalSparkle(look: any, lightEmission: number): number
	return math.min(lightEmission, look.SparkleLightEmission)
end

-- Which of Lighting's post effects are extra copies: the place held two
-- Blooms (and two of each other effect), which doubled every glow. Takes the
-- children's class names in order and returns the indexes of every second or
-- later copy of a class in `classes`.
function Worlds.extraEffects(classNames: { string }, classes: { string }): { number }
	local seen, extra = {}, {}
	for i, className in classNames do
		if table.find(classes, className) then
			if seen[className] then
				table.insert(extra, i)
			end
			seen[className] = true
		end
	end
	return extra
end

-- D36 slice 3: where a plaza zone's centre sits, as (x, z) from the plaza centre.
function Worlds.zoneCentre(zone: { angle: number, dist: number }): (number, number)
	local a = math.rad(zone.angle)
	return math.cos(a) * zone.dist, math.sin(a) * zone.dist
end

-- D36 slice 3: what is wrong with a plaza layout, as readable lines (empty =
-- fine). A zone must lie on the grown ring, outside the old plaza, and two
-- zones whose arcs (their `span` in degrees, else their radius) meet must not
-- meet across the ring either (D42 added an outer ring of zones). D42 gates
-- on the edge must stand clear of every zone.
-- The plaza lobe called `id`, or nil.
function Worlds.lobe(plaza: any, id: any): any
	for _, lobe in plaza.lobes or {} do
		if lobe.id == id then
			return lobe
		end
	end
	return nil
end

-- Where a Sky World gate stands on the plaza: angle and distance from the
-- centre (the tip of its lobe, gateInset studs in). Nil if it has no lobe.
function Worlds.gateSpot(plaza: any, id: string): (number?, number?)
	local lobe = Worlds.lobe(plaza, (plaza.gates or {})[id])
	if not lobe then
		return nil, nil
	end
	return lobe.angle, lobe.dist + lobe.r - (plaza.gateInset or 16)
end

-- How far a zone reaches from its centre (an arc zone reaches along its arc).
local function zoneReach(zone: any): number
	if zone.span then
		return math.max(zone.r, zone.dist * math.rad(zone.span / 2))
	end
	return zone.r
end

-- The furthest any plaza ground reaches from the centre.
function Worlds.plazaReach(plaza: any): number
	local reach = plaza.radius
	for _, lobe in plaza.lobes or {} do
		reach = math.max(reach, lobe.dist + lobe.r)
	end
	return reach
end

function Worlds.plazaProblems(plaza: any): { string }
	local problems = {}
	local arcs = {}
	for _, lobe in plaza.lobes or {} do
		if lobe.dist - lobe.r > plaza.radius - 10 then
			table.insert(problems, lobe.id .. " doesn't join the core")
		end
	end
	local lobes = plaza.lobes or {}
	for i, a in lobes do
		for j = i + 1, #lobes do
			local b = lobes[j]
			local ax, az = Worlds.zoneCentre(a)
			local bx, bz = Worlds.zoneCentre(b)
			if math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2) < a.r + b.r + 20 then
				table.insert(problems, a.id .. " runs into " .. b.id)
			end
		end
	end
	for _, zone in plaza.zones do
		if zone.dist - zone.r < plaza.inner then
			table.insert(problems, zone.id .. " reaches into the old plaza")
		end
		if zone.lobe then
			local lobe = Worlds.lobe(plaza, zone.lobe)
			if not lobe then
				table.insert(problems, zone.id .. " names no lobe " .. tostring(zone.lobe))
			else
				local zx, zz = Worlds.zoneCentre(zone)
				local lx, lz = Worlds.zoneCentre(lobe)
				if math.sqrt((zx - lx) ^ 2 + (zz - lz) ^ 2) + zoneReach(zone) > lobe.r then
					table.insert(problems, zone.id .. " hangs off " .. lobe.id)
				end
			end
		elseif zone.dist + zone.r > plaza.radius then
			table.insert(problems, zone.id .. " hangs off the plaza")
		end
		local half = if zone.span then zone.span / 2 else math.deg(math.asin(math.min(1, zone.r / zone.dist)))
		table.insert(arcs, { zone = zone, from = zone.angle - half, to = zone.angle + half })
	end
	local function arcsMeet(a: any, b: any): boolean
		for _, shift in { -360, 0, 360 } do
			if a.from < b.to + shift and b.from + shift < a.to then
				return true
			end
		end
		return false
	end
	for i, a in arcs do
		for j = i + 1, #arcs do
			local b = arcs[j]
			local across = math.abs(a.zone.dist - b.zone.dist) <= a.zone.r + b.zone.r
			if across and arcsMeet(a, b) then
				table.insert(problems, a.zone.id .. " overlaps " .. b.zone.id)
			end
		end
	end
	for id in plaza.gates or {} do
		local angle, dist = Worlds.gateSpot(plaza, id)
		if not (angle and dist) then
			table.insert(problems, id .. " gate has no lobe")
			continue
		end
		local gx, gz = Worlds.zoneCentre({ angle = angle, dist = dist })
		for _, zone in plaza.zones do
			local zx, zz = Worlds.zoneCentre(zone)
			if math.sqrt((gx - zx) ^ 2 + (gz - zz) ^ 2) < zoneReach(zone) + 10 then
				table.insert(problems, id .. " gate stands in " .. zone.id)
			end
		end
		if (plaza.gateInset or 16) < 8 then
			table.insert(problems, id .. " gate hangs off its lobe")
		end
	end
	return problems
end

return Worlds

--!strict
-- Owns every cloud on the server. A cloud is a clone of its Studio-built model plus
-- attributes (seed, spawn time, home point). Its motion is deterministic
-- (CloudPath), so the server can compute where it is at any moment without
-- streaming positions, and clients animate it locally from the same data.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloudPath = require(Shared:WaitForChild("CloudPath"))
local CloudSpots = require(Shared:WaitForChild("CloudSpots"))
local BuildingConfig = require(Shared.Config:WaitForChild("BuildingConfig"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local CatchConfig = require(Shared.Config:WaitForChild("CatchConfig"))
local SizeConfig = require(Shared.Config:WaitForChild("SizeConfig"))
local Sizes = require(Shared:WaitForChild("Sizes"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))
local Variants = require(Shared:WaitForChild("Variants"))
local Worlds = require(Shared:WaitForChild("Worlds"))
local Island = require(Shared:WaitForChild("Island"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local Assets = require(script.Parent.Parent:WaitForChild("Assets"))
local EventControl = require(script.Parent.Parent:WaitForChild("EventControl"))

local CloudService = {}

export type CloudRecord = {
	id: string,
	cloudType: string,
	seed: number,
	spawnTime: number,
	home: Vector3,
	params: CloudPath.PathParams,
	model: Model,
	isStarter: boolean,
	world: string, -- the island it roams around (D25); catches need the player there too
	expiresAt: number, -- server time it drifts somewhere new (D27); starters move round their pad
	moving: boolean, -- a move is already scheduled (after a catch or its lifetime)
	isStorm: boolean?, -- a Storm King cloud (D28e): poofs for good, never moves elsewhere
	hidden: boolean?, -- a hidden home's starter cloud (D36): out of the world, can't be caught
	onlyFor: number?, -- D37 Nursery: only this player may catch it; poofs for good
	homeIndex: number?, -- roams over this home island (2026-12-14); gone while the home is hidden
	size: string, -- D52: Little to King, set when it appears; starters, storm and Nursery clouds are Little
	-- 2026-12-16: a starter's pad, the way it faces, its spot from the pad
	-- (forward, right) and its home (nil for the shared spawn)
	pad: { at: Vector3, forward: Vector3, spot: { number }, home: number? }?,
}

local clouds: { [string]: CloudRecord } = {}
local folder: Folder
local hiddenFolder: Folder -- D36: starter clouds of hidden home islands
local homeStarters: { [number]: CloudRecord } = {} -- by home index
local homesById: { [number]: WorldService.Home } = {} -- by home index
local nextId = 0 -- ids are never reused, so a moved cloud is a new record (D27)
local rng = Random.new()
local roam = CatchConfig.Roaming

local function spawnCloud(
	cloudType: string,
	home: Vector3,
	isStarter: boolean,
	world: string,
	modelPath: string?,
	size: string?
): CloudRecord?
	local def = CloudTypes[cloudType]
	local sizeId = Sizes.of(SizeConfig :: any, size)
	local sizeDef = Sizes.def(SizeConfig :: any, sizeId)
	-- each cloud type is a Studio-built model (D12); storm clouds may use their own (D29)
	local model = Assets.clone(modelPath or "Clouds/" .. cloudType)
	if not model then
		return nil
	end
	nextId += 1
	local id = tostring(nextId)
	local seed = rng:NextInteger(1, 2 ^ 30)
	-- the starter cloud barely moves so a first catch is near-guaranteed
	local driftRadius = if isStarter then 2 else def.driftRadius
	local params = CloudPath.params(seed, driftRadius, def.driftSpeed)
	local spawnTime = Workspace:GetServerTimeNow()

	if isStarter then
		model:ScaleTo(0.8)
	elseif sizeDef.scale ~= 1 then
		model:ScaleTo(model:GetScale() * sizeDef.scale) -- D52: bigger clouds look bigger
		home += Vector3.new(0, (sizeDef.scale - 1) * (SizeConfig :: any).LiftPerScale, 0)
	end
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- arrives whole on clients
	model.Name = "Cloud_" .. id
	model:SetAttribute("CloudId", id)
	model:SetAttribute("CloudType", cloudType)
	model:SetAttribute("Seed", seed)
	model:SetAttribute("SpawnTime", spawnTime)
	model:SetAttribute("Home", home)
	model:SetAttribute("DriftRadius", driftRadius)
	model:SetAttribute("DriftSpeed", def.driftSpeed)
	model:SetAttribute("IsStarter", isStarter)
	model:SetAttribute("World", world)
	model:SetAttribute("Size", sizeId) -- D52: clients draw the size label and glow from this
	local x, y, z = CloudPath.position(params, home.X, home.Y, home.Z, 0)
	model:PivotTo(CFrame.new(x, y, z))
	model.Parent = folder

	local record: CloudRecord = {
		id = id,
		cloudType = cloudType,
		seed = seed,
		spawnTime = spawnTime,
		home = home,
		params = params,
		model = model,
		isStarter = isStarter,
		world = world,
		expiresAt = if isStarter
			then math.huge
			else spawnTime + CloudSpots.lifetime(roam.lifetime, rng:NextNumber()),
		moving = false,
		size = sizeId,
	}
	clouds[id] = record
	return record
end

-- A random home point for a new roaming cloud of `cloudType` in `world` (D27),
-- clear of other clouds and of spawns and portals.
-- A home island's land as cloud spots: its core and each lobe (D38).
local function homeSpots(home: WorldService.Home): { CloudSpots.Spot }
	local out = -Vector3.new(home.front.X, 0, home.front.Z).Unit
	local c = home.center
	return Island.landSpots(IslandConfig :: any, c.X, c.Y, c.Z, out.X, out.Z)
end

-- `homeIndex`: the cloud roams over that home island instead of its world's
-- islands (2026-12-14), anywhere on its land but the spawn pad.
local function randomHome(
	cloudType: string,
	world: string,
	leaving: Vector3?,
	homeIndex: number?,
	size: string?
): Vector3?
	local home = homeIndex and homesById[homeIndex]
	local spots = if home then homeSpots(home) else WorldService.spotsOf(world)
	if #spots == 0 then
		return nil
	end
	local taken = {}
	for _, other in clouds do
		if other.world == world and other.homeIndex == homeIndex then
			table.insert(taken, { x = other.home.X, z = other.home.Z })
		end
	end
	local avoid = if home
		then { { x = home.spawn.X, z = home.spawn.Z, r = roam.avoidRadius } }
		else WorldService.arrivalZones(world, roam.avoidRadius)
	-- a moved cloud must land somewhere noticeably new
	if leaving then
		table.insert(avoid, { x = leaving.X, z = leaving.Z, r = roam.moveAtLeast })
	end
	-- Emile, 2026-12-14: "clouds should randomly spawn throughout each island"
	-- D52: a roaming cloud's size sets its band (bigger clouds further out)
	local sizeBand = size and Sizes.def(SizeConfig :: any, size).band
	local band = if home
		then roam.homeBand
		elseif sizeBand then sizeBand
		else CloudSpots.spread(CloudTypes[cloudType].spawnBand, roam.bandFloor)
	local x, z, y = CloudSpots.pick(spots, band, function()
		return rng:NextNumber()
	end, taken, avoid, roam.minGap)
	return Vector3.new(x, y + rng:NextNumber(9, 16), z)
end

-- D52: a size for a new roaming cloud in `world` (or over home `homeIndex`).
-- Sizes at their maxPerArea there (one King at a time) are skipped.
local function rollSize(world: string, homeIndex: number?): string
	local counts: { [string]: number } = {}
	for _, other in clouds do
		if
			other.world == world
			and other.homeIndex == homeIndex
			and not other.isStorm
			and not other.onlyFor
		then
			counts[other.size] = (counts[other.size] or 0) + 1
		end
	end
	return Sizes.roll(SizeConfig :: any, rng:NextNumber(), counts)
end

-- A new roaming cloud of `cloudType`: rolls its size, then a spot for that size.
local function spawnRoamer(
	cloudType: string,
	world: string,
	leaving: Vector3?,
	homeIndex: number?
): CloudRecord?
	local size = rollSize(world, homeIndex)
	local at = randomHome(cloudType, world, leaving, homeIndex, if homeIndex then nil else size)
	local record = at and spawnCloud(cloudType, at, false, world, nil, size)
	if record then
		record.homeIndex = homeIndex
	end
	return record
end

-- Poofs a roaming cloud after `delay` seconds and brings a new one of the same
-- type back somewhere random in the same world a few seconds later (D27).
-- Anyone mid-catch keeps the old record in their challenge, so their catch
-- still lands against the path they saw.
local spawnStarter: (Vector3, Vector3, number?, { number }?) -> CloudRecord?

local function moveLater(record: CloudRecord, delay: number)
	if record.moving then
		return
	end
	local pad = record.pad
	if record.isStarter then
		if not pad then
			return
		end
		-- 2026-12-16: a starter hops to a new spot in front of the same pad
		record.moving = true
		task.delay(delay, function()
			if clouds[record.id] ~= record then
				return
			end
			clouds[record.id] = nil
			record.model:Destroy()
			task.wait(CatchConfig.Starter.respawnDelay)
			spawnStarter(pad.at, pad.forward, pad.home, pad.spot)
		end)
		return
	end
	record.moving = true
	task.delay(delay, function()
		if clouds[record.id] ~= record then
			return
		end
		clouds[record.id] = nil
		record.model:Destroy() -- clients see it leave and play a puff
		if record.isStorm or record.onlyFor then
			return -- StormService brings storm clouds back itself; Nursery clouds are one-offs
		end
		task.wait(rng:NextNumber(roam.respawnDelay[1], roam.respawnDelay[2]))
		local homeIndex = record.homeIndex
		if homeIndex then
			local island = homesById[homeIndex]
			if not (island and WorldService.isShown(island)) then
				return -- its island was hidden meanwhile; showing it again brings a full set
			end
		end
		-- D52: the new cloud gets a fresh size
		spawnRoamer(record.cloudType, record.world, record.home, homeIndex)
	end)
end

-- Called after any player's successful catch of `record` (D27).
function CloudService.caught(record: CloudRecord)
	moveLater(record, roam.poofAfterCatch)
end

-- Moves roaming clouds whose time is up (D27). In Studio only, setting the
-- Workspace attribute `CloudMoveNow` moves every roaming cloud at once, for tests.
local function runLifetimes()
	local studio = RunService:IsStudio()
	while true do
		task.wait(if studio then 0.1 else 1)
		local t = Workspace:GetServerTimeNow()
		local force = studio and Workspace:GetAttribute("CloudMoveNow") == true
		if force then
			Workspace:SetAttribute("CloudMoveNow", nil)
		end
		for _, record in clouds do
			if not record.moving and (force or t >= record.expiresAt) then
				moveLater(record, 0)
			end
		end
	end
end

-- A storm cloud circling the Storm King (D28e) at `home` in `world`, gone by
-- server time `untilTime`. Returns nil if the cloud model is missing.
function CloudService.spawnStorm(
	cloudType: string,
	home: Vector3,
	world: string,
	untilTime: number
): CloudRecord?
	-- Codex's grumpy-cute StormCloud if it exists, else the cloud type's own model
	local look = if Assets.template("Clouds/StormCloud") then "Clouds/StormCloud" else nil
	local record = spawnCloud(cloudType, home, false, world, look)
	if record then
		record.isStorm = true
		record.expiresAt = untilTime
		record.model:SetAttribute("IsStorm", true)
		record.model:SetAttribute("Variant", nil)
	end
	return record
end

-- D37 Cloud Nursery: a cloud only `player` can catch, at `home` in the hub,
-- gone after `stays` seconds. Returns nil if the cloud model is missing.
function CloudService.spawnNursery(
	player: Player,
	cloudType: string,
	home: Vector3,
	stays: number
): CloudRecord?
	local record = spawnCloud(cloudType, home, false, WorldConfig.Hub)
	if record then
		record.onlyFor = player.UserId
		record.expiresAt = record.spawnTime + stays
		record.model:SetAttribute("OnlyFor", player.UserId)
	end
	return record
end

-- How many Nursery clouds `player` has out now.
function CloudService.nurseryCount(player: Player): number
	local n = 0
	for _, record in clouds do
		if record.onlyFor == player.UserId then
			n += 1
		end
	end
	return n
end

-- Removes every storm cloud now (the storm is over).
function CloudService.clearStorm()
	for id, record in clouds do
		if record.isStorm then
			clouds[id] = nil
			record.model:Destroy()
		end
	end
end

function CloudService.getCloud(id: string): CloudRecord?
	local record = clouds[id]
	if record and record.hidden then
		return nil -- its island isn't in the world (D36)
	end
	return record
end

-- Golden or Rainbow (D23), or nil. The model's attributes are the truth, so
-- clients see the same thing; only the server can set them.
function CloudService.variantOf(record: CloudRecord): string?
	local variant = record.model:GetAttribute("Variant")
	return if Variants.isVariant(VariantConfig :: any, variant) then variant :: string else nil
end

local function setVariant(record: CloudRecord, variant: string?, untilTime: number)
	record.model:SetAttribute("Variant", variant)
	record.model:SetAttribute("VariantUntil", if variant then untilTime else nil)
end

-- Developer command (2026-12-14): turns the plain roaming cloud in `world`
-- nearest to `near` into `variant` right now, for its usual time. Skips
-- starters, storm clouds, Nursery clouds and clouds already moving. Returns
-- the cloud's type, or nil when there is none to turn.
function CloudService.forceVariant(variant: string, world: string, near: Vector3?): string?
	local def = VariantConfig.Variants[variant]
	if not def then
		return nil
	end
	local best: CloudRecord? = nil
	local bestDistance = math.huge
	for _, record in clouds do
		if
			record.world == world
			and not record.isStarter
			and not record.isStorm
			and not record.onlyFor
			and not record.moving
			and CloudService.variantOf(record) == nil
		then
			local d = if near then (record.model:GetPivot().Position - near).Magnitude else 0
			if d < bestDistance then
				best, bestDistance = record, d
			end
		end
	end
	if not best then
		return nil
	end
	best.model:SetAttribute("VariantSoon", nil)
	setVariant(best, variant, Workspace:GetServerTimeNow() + def.lastsSeconds)
	return best.model:GetAttribute("CloudType") :: string?
end

-- Developer command (2026-12-14): every `variant` cloud turns plain now.
-- Returns how many changed.
function CloudService.clearVariant(variant: string): number
	local n = 0
	for _, record in clouds do
		if CloudService.variantOf(record) == variant then
			setVariant(record, nil, 0)
			n += 1
		end
	end
	return n
end

-- D37: set by IslandService's Telescope hook (record, variant, leadSeconds)
local announce: ((any, string, number) -> ())? = nil
function CloudService.onVariantSoon(fn: (any, string, number) -> ())
	announce = fn
end

-- Turns roaming clouds Golden or Rainbow now and then and back again (D23).
-- Starter clouds never change, so the first catch stays simple.
local function runVariants()
	local order = {}
	for _, id in VariantConfig.Order do
		if VariantConfig.Variants[id] then
			table.insert(order, id)
		end
	end
	local nextAt: { [string]: number } = {}
	local start = Workspace:GetServerTimeNow()
	for _, id in order do
		local def = VariantConfig.Variants[id]
		nextAt[id] = start + Variants.nextWait(def.everySeconds, VariantConfig.Jitter, rng:NextNumber())
	end
	while true do
		task.wait(1)
		local t = Workspace:GetServerTimeNow()
		local candidates = {}
		for _, record in clouds do
			local untilTime = record.model:GetAttribute("VariantUntil")
			local variant = CloudService.variantOf(record)
			if variant and (type(untilTime) ~= "number" or t >= untilTime) then
				setVariant(record, nil, 0)
				variant = nil
			end
			-- storm clouds (D28e) stay plain, like starters
			table.insert(
				candidates,
				{ id = record.id, isStarter = record.isStarter or record.isStorm == true, variant = variant }
			)
		end
		for _, id in order do
			local def = VariantConfig.Variants[id]
			if t >= nextAt[id] then
				nextAt[id] = t + Variants.nextWait(def.everySeconds, VariantConfig.Jitter, rng:NextNumber())
				-- a developer can pause each variant's schedule (2026-12-14)
				if EventControl.isAuto(id) and Variants.countActive(candidates, id) < def.maxAtOnce then
					local pick = Variants.pickCloud(candidates, rng:NextNumber())
					local record = pick and clouds[pick]
					if record and record.onlyFor then
						record = nil -- Nursery clouds stay plain
					end
					if record then
						-- D37 Lookout Telescope: owners in this world hear first; it turns
						-- after the lead time (still there and still plain)
						local lead = (BuildingConfig :: any).Telescope.leadSeconds
						if announce then
							announce(record, id, lead)
						end
						local turning = record
						local lasts = def.lastsSeconds
						record.model:SetAttribute("VariantSoon", id)
						task.delay(lead, function()
							if clouds[turning.id] == turning then
								turning.model:SetAttribute("VariantSoon", nil)
								if CloudService.variantOf(turning) == nil then
									setVariant(turning, id, Workspace:GetServerTimeNow() + lasts)
								end
							end
						end)
						for _, c in candidates do
							if c.id == pick then
								c.variant = id
							end
						end
					end
				end
			end
		end
	end
end

-- Where the cloud is at a given server time.
function CloudService.positionAt(record: CloudRecord, serverTime: number): Vector3
	local t = serverTime - record.spawnTime
	local x, y, z = CloudPath.position(record.params, record.home.X, record.home.Y, record.home.Z, t)
	return Vector3.new(x, y, z)
end

function CloudService.init()
	folder = Instance.new("Folder")
	folder.Name = "Clouds"
	folder.Parent = Workspace
	hiddenFolder = Instance.new("Folder")
	hiddenFolder.Name = "HiddenStarterClouds"
	hiddenFolder.Parent = ServerStorage
end

-- A home's starter cloud comes and goes with its island (D36).
local function setStarterShown(record: CloudRecord, shown: boolean)
	record.hidden = not shown
	record.model.Parent = if shown then folder else hiddenFolder
end

-- A starter cloud at a random spot in front of the pad at `at` facing
-- `forward` (2026-12-16, Emile: the sunny cloud "spawns in the same place
-- every single time"). `home`: the home island it belongs to, shown and
-- hidden with it. `leaving`: the spot it moved from, so it lands somewhere new.
function spawnStarter(at: Vector3, forward: Vector3, home: number?, leaving: { number }?): CloudRecord?
	local f, r, h = CloudSpots.starter(CatchConfig.Starter, function()
		return rng:NextNumber()
	end, leaving)
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local spot = at + forward * f + right * r + Vector3.new(0, h, 0)
	local record = spawnCloud("Sunny", spot, true, WorldConfig.Hub)
	if not record then
		return nil
	end
	record.pad = { at = at, forward = forward, spot = { f, r }, home = home }
	record.expiresAt = record.spawnTime + CloudSpots.lifetime(CatchConfig.Starter.stay, rng:NextNumber())
	if home then
		homeStarters[home] = record
		local island = homesById[home]
		setStarterShown(record, island ~= nil and WorldService.isShown(island))
	end
	return record
end

-- Roaming clouds over one world's islands (D27): each type keeps its own
-- distance band (easy types close, hard types further out), but every cloud
-- gets a random island, angle and distance, so no two servers look alike and
-- spots can't be learned. The count per type is unchanged.
-- 2026-12-14 (Emile: "there are barely any clouds spawning"): a world holds
-- clouds in proportion to its land (Roaming.areaPerCloud, capped by
-- maxPerWorld), split between its types by their spawnCount.
local function roamingCounts(world: string, spots: { CloudSpots.Spot }, cap: number): { [string]: number }
	local weights = {}
	local base = 0
	for _, id in Worlds.cloudTypesIn(CloudTypes :: any, world) do
		weights[id] = CloudTypes[id].spawnCount
		base += CloudTypes[id].spawnCount
	end
	return CloudSpots.split(weights, CloudSpots.target(spots, base, roam.areaPerCloud, cap))
end

local function spawnRoaming(world: string)
	for id, count in roamingCounts(world, WorldService.spotsOf(world), roam.maxPerWorld) do
		for _ = 1, count do
			spawnRoamer(id, world)
		end
	end
end

-- Roaming clouds over a home island while it is shown (2026-12-14): Meadow
-- types, anywhere on its land, open to everyone there like any other
-- roaming cloud. They leave with the island and come back with it.
local function setHomeClouds(home: WorldService.Home, shown: boolean)
	for id, record in clouds do
		if record.homeIndex == home.index then
			clouds[id] = nil
			record.model:Destroy()
		end
	end
	if not shown then
		return
	end
	local hub = WorldConfig.Hub
	for id, count in roamingCounts(hub, homeSpots(home), roam.maxPerHome) do
		for _ = 1, count do
			spawnRoamer(id, hub, nil, home.index)
		end
	end
end

function CloudService.start()
	local hub = WorldConfig.Hub

	-- one easy starter cloud in front of spawn (first catch within ~10 s),
	-- and one in front of each home island's spawn pad, facing the shared island
	local o = CatchConfig.StarterCloudOffset
	spawnStarter(WorldService.SpawnPosition, Vector3.new(o.x, 0, o.z).Unit, nil, nil)
	for _, home in WorldService.getHomes() do
		homesById[home.index] = home
		spawnStarter(home.spawn, Vector3.new(home.front.X, 0, home.front.Z).Unit, home.index, nil)
	end
	WorldService.onHomeVisibility(function(home, shown)
		local record = homeStarters[home.index]
		if record then
			setStarterShown(record, shown)
		end
		setHomeClouds(home, shown)
	end)
	for _, home in WorldService.getHomes() do
		if WorldService.isShown(home) then
			setHomeClouds(home, true)
		end
	end

	-- the hub's roaming clouds, then each placed Sky World's own (D25)
	for _, world in WorldConfig.Order do
		spawnRoaming(world)
	end
	-- D42: extra clouds for the plaza's wide Catch Field (they roam the hub)
	for cloudType, count in (WorldConfig :: any).Plaza.fieldClouds or {} do
		if CloudTypes[cloudType] then
			for _ = 1, count do
				spawnRoamer(cloudType, hub)
			end
		end
	end

	task.spawn(runVariants)
	task.spawn(runLifetimes)
end

return CloudService

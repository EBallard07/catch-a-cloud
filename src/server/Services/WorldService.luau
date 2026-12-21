--!strict
-- Finds the hand-placed world (D18): the shared island and the personal home
-- islands in Workspace/World, built and edited in Studio (D9, D12). Hands one
-- home island to each player while they are in the server. Nothing here
-- places art; moving an island in Edit mode moves it in the game.
-- Falling off an island sends the player home without dying (D21).
-- Sky Worlds (D25): more islands in Workspace/World/Worlds, reached through
-- portals and opened with Sunbeams. The server keeps which world each player
-- is in; only a checked portal trip changes it, and catches and falls use it.
-- D36: a home island is in the world only while its owner is in the server.
-- An unowned home waits in ServerStorage, so nobody sees "free islands"; a
-- leaving owner's island fades out after visitors are sent to the plaza.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local FallCheck = require(Shared:WaitForChild("FallCheck"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Worlds = require(Shared:WaitForChild("Worlds"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))
local PenConfig = require(Shared.Config:WaitForChild("PenConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local Assets = require(script.Parent.Parent:WaitForChild("Assets"))
local HomePortals = require(script.Parent.Parent:WaitForChild("HomePortals"))
local PlazaBuilder = require(script.Parent.Parent:WaitForChild("PlazaBuilder"))
local IslandBuilder = require(script.Parent.Parent:WaitForChild("IslandBuilder"))
local IslandPaint = require(script.Parent.Parent:WaitForChild("IslandPaint"))
local WorldMaps = require(script.Parent.Parent:WaitForChild("WorldMaps"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local WorldService = {}

export type Home = {
	index: number,
	center: Vector3, -- top surface centre
	front: Vector3, -- unit vector from the home toward the shared island
	spawn: Vector3,
	model: Model,
	radius: number, -- half the top's width; grown land reaches further (D27 S5)
	plots: { BasePart },
	sign: TextLabel?,
}

export type SkyWorld = {
	id: string,
	center: Vector3, -- top surface centre
	radius: number,
	spawn: Vector3, -- where a trip or a fall puts the player
	model: Model,
	spots: { Worlds.Spot }, -- the main island, then each small island (D26), for roaming clouds
}

local cfg = WorldConfig :: any
local HUB: string = WorldConfig.Hub

local homes: { Home } = {}
local skyWorlds: { [string]: SkyWorld } = {}
local gates: { [string]: BasePart } = {} -- hub portals by world id, and "Home:<world>" in each world
local current: { [Player]: string } = {}
local lastTrip: { [Player]: number } = {}
local lastHome: { [Player]: number } = {} -- D41: last Teleport home
local tripListeners: { (Player) -> () } = {}
local travelling: { [Player]: number } = {} -- os.clock until which falls are ignored
local owners: { [Player]: Home } = {}
local homesFolder: Instance? = nil -- Workspace/World/Homes, where shown homes live
local hiddenHomes: Folder? = nil -- ServerStorage/HiddenHomes, unowned homes (D36)
local visibilityListeners: { (Home, boolean) -> () } = {}
local ringGates: { [Home]: { HomePortals.Gate } } = {} -- D36: each home's portal ring
local assignedListeners: { (Player, Home) -> () } = {}
local fellListeners: { (Player) -> () } = {}
local fallPlane: BasePart? = nil
local fallLimiter = RateLimiter.new(1, 1) -- one return home per second per player

-- read from the placed shared island in init (its pivot is its top part's centre)
WorldService.IslandCenter = Vector3.new(0, 50, 0)
WorldService.IslandRadius = 70
-- where the shared spawn puts players; replaced by the real spawn's position in init
WorldService.SpawnPosition = WorldService.IslandCenter + Vector3.new(0, 5, 30)

-- half a part's footprint along a world direction
local function halfExtent(part: BasePart, dir: Vector3): number
	local cf = part.CFrame
	local s = part.Size
	return (
		math.abs(cf.RightVector:Dot(dir)) * s.X
		+ math.abs(cf.UpVector:Dot(dir)) * s.Y
		+ math.abs(cf.LookVector:Dot(dir)) * s.Z
	) / 2
end

-- Reads one placed home island; nil (the check has already said why) if it
-- lacks a part the game needs.
local function readHome(index: number, model: Model): Home?
	local pad = model:FindFirstChild("SpawnPad")
	local plotsFolder = model:FindFirstChild("Plots")
	if not (model.PrimaryPart and pad and pad:IsA("BasePart") and plotsFolder) then
		return nil
	end
	local plots = {}
	for i = 1, DataSchema.PLOT_COUNT do
		local plot = plotsFolder:FindFirstChild("Plot_" .. i)
		if not (plot and plot:IsA("BasePart")) then
			return nil
		end
		plot:SetAttribute("PlotIndex", i)
		plots[i] = plot
	end
	local pivot = model:GetPivot()
	-- D7 Extra Pen: spots past the six hand-placed plots. A placed Plot_<n>
	-- wins; otherwise an invisible stand-in goes at its PenConfig spot (the pen
	-- draws its own pad, so nothing shows until that pen opens).
	for i = DataSchema.PLOT_COUNT + 1, PenConfig.MaxPens do
		local plot = plotsFolder:FindFirstChild("Plot_" .. i)
		local at = PenConfig.ExtraPlotSpots[i - DataSchema.PLOT_COUNT]
		if not (plot and plot:IsA("BasePart")) and at then
			local template = plots[DataSchema.PLOT_COUNT]
			local made = template:Clone()
			made:ClearAllChildren()
			made.Name = "Plot_" .. i
			made.CFrame = pivot * CFrame.new(at[1], at[2], at[3])
			made.Transparency = 1
			made.CanCollide = false
			made.CanQuery = false
			made.CanTouch = false
			made.Parent = plotsFolder
			plot = made
		end
		if plot and plot:IsA("BasePart") then
			plot:SetAttribute("PlotIndex", i)
			plots[i] = plot
		end
	end
	-- face the shared island from wherever the home was placed, so a moved or
	-- rotated home still works
	local toShared = WorldService.IslandCenter - pivot.Position
	local flat = Vector3.new(toShared.X, 0, toShared.Z)
	local front = if flat.Magnitude > 1e-3 then flat.Unit else pivot.LookVector
	model:SetAttribute("HomeIndex", index)
	model:SetAttribute("OwnerUserId", 0)
	-- streams in as one piece; the owner's own island never streams out (see assign)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local sign = model:FindFirstChild("OwnerLabel", true)
	return {
		index = index,
		center = pivot.Position,
		front = front,
		spawn = pad.Position,
		model = model,
		radius = halfExtent(model.PrimaryPart :: BasePart, Vector3.xAxis),
		plots = plots,
		sign = if sign and sign:IsA("TextLabel") then sign else nil,
	}
end

-- the fall reset from the place, or the old invisible plane if it is missing
-- (fall safety never depends on art)
local function fallReset(world: Instance): BasePart
	local part = world:FindFirstChild("FallReset")
	if part and part:IsA("BasePart") then
		return part
	end
	local plane = Instance.new("Part")
	plane.Name = "FallReset"
	plane.Anchored = true
	plane.Size = Vector3.new(2048, 1, 2048)
	plane.CFrame = CFrame.new(0, -40, 0)
	plane.Transparency = 1
	plane.CanCollide = false
	plane.Parent = world
	return plane
end

-- Tones a portal down to cfg.PortalLook: the arches stop glowing, the Gate
-- and its sparkles glow softly (they flooded the screen under Bloom).
local function softenPortal(model: Instance)
	local look = cfg.PortalLook
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local material, transparency = Worlds.portalPart(look, d.Name, d.Material.Name, d.Transparency)
			if material then
				d.Material = (Enum.Material :: any)[material]
			end
			if transparency then
				d.Transparency = transparency
			end
		elseif d:IsA("ParticleEmitter") then
			d.LightEmission = Worlds.portalSparkle(look, d.LightEmission)
		end
	end
end

-- Lighting's post effects once each: a second Bloom doubles every glow.
local POST_EFFECTS =
	{ "BloomEffect", "SunRaysEffect", "ColorCorrectionEffect", "Atmosphere", "DepthOfFieldEffect" }
local function dropExtraEffects()
	local children = Lighting:GetChildren()
	local names = {}
	for i, child in children do
		names[i] = child.ClassName
	end
	local dropped = {}
	for _, i in Worlds.extraEffects(names, POST_EFFECTS) do
		table.insert(dropped, children[i].ClassName)
		children[i]:Destroy()
	end
	if #dropped > 0 then
		warn(
			"[WorldService] Lighting had extra copies, removed for this server: "
				.. table.concat(dropped, ", ")
		)
	end
end

-- A portal's Gate part, tagged so clients can find the ones streamed in.
local function readGate(model: Instance?, portal: string, key: string)
	local gate = model and model:FindFirstChild("Gate")
	if not (gate and gate:IsA("BasePart")) then
		return
	end
	softenPortal(model :: Instance)
	gate:SetAttribute("Portal", portal)
	CollectionService:AddTag(gate, "Portal")
	gates[key] = gate
end

-- A world's islands for roaming clouds (D26): the main island first, then
-- each small island, a Model named Isle_<n> whose pivot is its top centre.
local function readSpots(model: Model, center: Vector3, radius: number): { Worlds.Spot }
	local spots: { Worlds.Spot } = { { x = center.X, y = center.Y, z = center.Z, r = radius } }
	local isles = {}
	for _, child in model:GetChildren() do
		local n = tonumber(string.match(child.Name, "^Isle_(%d+)$"))
		if n and child:IsA("Model") and child.PrimaryPart then
			table.insert(isles, { n = n, model = child })
		end
	end
	table.sort(isles, function(a, b)
		return a.n < b.n
	end)
	for _, isle in isles do
		local p = isle.model:GetPivot().Position
		local pp = isle.model.PrimaryPart :: BasePart
		table.insert(spots, { x = p.X, y = p.Y, z = p.Z, r = halfExtent(pp, Vector3.xAxis) })
	end
	return spots
end

-- D36: a portal ring round every home, copied from the plaza's own portal art.
-- D41 (Emile approved 2026-12-11): no "My Island" gates; the My Island panel's
-- Teleport home button replaces them.
local function buildPortalRings(world: Instance)
	local portals = world:FindFirstChild("Portals")
	local function template(id: string): Model?
		local m = portals and portals:FindFirstChild(id)
		return if m and m:IsA("Model") then m else nil
	end
	for _, home in homes do
		-- D38: bridges start at the full island's edge
		local edge = math.max(home.radius, IslandConfig.FullRadius)
		ringGates[home] = HomePortals.build(home.model, home.center, home.front, edge, template)
	end
end

-- D41: a Sky World's own "Home" portal is put away (kept in ServerStorage, so
-- nothing is lost); the Teleport home button takes players home instead.
local function storeWorldHomePortal(model: Instance, id: string)
	local portal = model:FindFirstChild("PortalHome")
	if not portal then
		return
	end
	if not WorldConfig.HideWorldHomePortals then
		readGate(portal, "Home", "Home:" .. id)
		return
	end
	local store = ServerStorage:FindFirstChild("HiddenPortals")
	if not store then
		store = Instance.new("Folder")
		store.Name = "HiddenPortals"
		store.Parent = ServerStorage
	end
	portal.Name = "PortalHome_" .. id
	portal.Parent = store
end

-- The Sky Worlds placed in World/Worlds and their portals (D25). A world
-- whose model is missing or broken is skipped; its portal stays shut.
local function readSkyWorlds(world: Instance)
	local folder = world:FindFirstChild("Worlds")
	for _, id in WorldConfig.Order do
		if id ~= HUB then
			local model = folder and folder:FindFirstChild(id)
			local spawn = model and model:FindFirstChild("Spawn")
			if model and model:IsA("Model") and model.PrimaryPart and spawn and spawn:IsA("BasePart") then
				model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
				local center = model:GetPivot().Position
				local radius = halfExtent(model.PrimaryPart, Vector3.xAxis)
				skyWorlds[id] = {
					id = id,
					center = center,
					radius = radius,
					spawn = spawn.Position + Vector3.new(0, 3, 0),
					model = model,
					spots = readSpots(model, center, radius),
				}
				storeWorldHomePortal(model, id)
				local portals = world:FindFirstChild("Portals")
				readGate(portals and portals:FindFirstChild(id), id, id)
			else
				warn("[WorldService] World/Worlds/" .. id .. " is missing or has no PrimaryPart or Spawn")
			end
		end
	end
end

function WorldService.init()
	for _, problem in Assets.check() do
		warn("[Assets] " .. problem)
	end

	local world = Workspace:FindFirstChild("World")
	if not world then
		warn("[WorldService] Workspace/World is missing; the world is not built")
		world = Instance.new("Folder")
		world.Name = "World"
		world.Parent = Workspace
	end
	local world_ = world :: Instance

	local shared = world_:FindFirstChild("Shared")
	if shared and shared:IsA("Model") and shared.PrimaryPart then
		WorldService.IslandCenter = shared:GetPivot().Position
		WorldService.IslandRadius = halfExtent(shared.PrimaryPart, Vector3.xAxis)
		local spawn = shared:FindFirstChild("Spawn")
		if spawn and spawn:IsA("BasePart") then
			WorldService.SpawnPosition = spawn.Position + Vector3.new(0, 2.5, 0)
		end
	end

	-- every home placed in World/Homes, in index order
	local folder = world_:FindFirstChild("Homes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Homes"
		folder.Parent = world_
	end
	homesFolder = folder
	local found: { { index: number, model: Model } } = {}
	for _, child in (folder :: Instance):GetChildren() do
		local index = tonumber(string.match(child.Name, "^Home_(%d+)$"))
		if index and child:IsA("Model") then
			table.insert(found, { index = index, model = child })
		end
	end
	table.sort(found, function(a, b)
		return a.index < b.index
	end)
	-- D36: each home stands alone on the far home ring, in the direction it was placed
	if cfg.HomeRing > 0 then
		local c = WorldService.IslandCenter
		for _, entry in found do
			if entry.model.PrimaryPart then
				local pivot = entry.model:GetPivot()
				local x, z = Worlds.homeSite(pivot.X - c.X, pivot.Z - c.Z, cfg.HomeRing)
				entry.model:PivotTo(pivot.Rotation + Vector3.new(c.X + x, pivot.Y, c.Z + z))
			end
		end
	end
	for _, entry in found do
		local home = readHome(entry.index, entry.model)
		if home then
			table.insert(homes, home)
		end
	end
	-- D36: every home starts hidden; assign() brings one back for each player
	if cfg.HideFreeHomes then
		local hidden = Instance.new("Folder")
		hidden.Name = "HiddenHomes"
		hidden.Parent = ServerStorage
		hiddenHomes = hidden
		for _, home in homes do
			home.model.Parent = hidden
		end
	end

	-- each world's Codex map over its stand-in ground (D32), before reading it
	local mapped = WorldMaps.apply(world_:FindFirstChild("Worlds"))
	if #mapped > 0 then
		print("[WorldService] island maps: " .. table.concat(mapped, ", "))
	end
	readSkyWorlds(world_)
	buildPortalRings(world_)
	-- D36 slice 3: the plaza grows into one big shared island round the old one
	if shared and shared:IsA("Model") and shared.PrimaryPart then
		local topPart = shared.PrimaryPart :: BasePart
		local top = topPart.Position.Y + halfExtent(topPart, Vector3.yAxis)
		if PlazaBuilder.build(world_, WorldService.IslandCenter, top, WorldService.IslandRadius) then
			-- roaming clouds and drops now use the whole grown plaza
			WorldService.IslandRadius = math.max(WorldService.IslandRadius, cfg.Plaza.radius)
		end
	end
	dropExtraEffects()

	-- falling no longer kills (D21): the plane, and a height check in start()
	-- for falls fast enough to skip Touched, send the player home
	local plane = fallReset(world_)
	fallPlane = plane
	plane.Touched:Connect(function(hit: BasePart)
		local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
		if player then
			WorldService.returnHome(player)
		end
	end)
end

-- The world the player is in now (the hub until a portal trip).
function WorldService.worldOf(player: Player): string
	return current[player] or HUB
end

-- A placed Sky World, or nil (also nil for the hub).
function WorldService.getSkyWorld(id: string): SkyWorld?
	return skyWorlds[id]
end

-- Centre and radius of a world's island (the shared island for the hub), or
-- nil if that world isn't placed.
function WorldService.islandOf(id: string): (Vector3?, number?)
	if id == HUB then
		return WorldService.IslandCenter, WorldService.IslandRadius
	end
	local sky = skyWorlds[id]
	if sky then
		return sky.center, sky.radius
	end
	return nil, nil
end

-- A world's islands for roaming clouds, main island first (D26). The hub has
-- one spot, the shared island; a world that isn't placed has none.
function WorldService.spotsOf(id: string): { Worlds.Spot }
	if id == HUB then
		local c = WorldService.IslandCenter
		local spots = { { x = c.X, y = c.Y, z = c.Z, r = WorldService.IslandRadius } }
		-- D42: the Catch Field is a second, open spot on the plaza
		local world = Workspace:FindFirstChild("World")
		local zones = world and world:FindFirstChild("PlazaZones")
		local field = zones and zones:FindFirstChild("FieldCentre", true)
		if field and field:IsA("BasePart") then
			local r = (field:GetAttribute("FieldRadius") :: number?) or 60
			table.insert(spots, { x = field.Position.X, y = c.Y, z = field.Position.Z, r = r })
		end
		return spots
	end
	local sky = skyWorlds[id]
	return if sky then sky.spots else {}
end

-- Places players arrive in a world (its spawn and its portal gates), as flat
-- circles: roaming clouds keep out of them (D27) so nobody lands in a crowd.
function WorldService.arrivalZones(id: string, radius: number): { { x: number, z: number, r: number } }
	local zones = {}
	local spawn = if id == HUB then WorldService.SpawnPosition else (skyWorlds[id] and skyWorlds[id].spawn)
	if spawn then
		table.insert(zones, { x = spawn.X, z = spawn.Z, r = radius })
	end
	for key, gate in gates do
		local isHere = if id == HUB then not string.find(key, ":", 1, true) else key == "Home:" .. id
		if isHere then
			table.insert(zones, { x = gate.Position.X, z = gate.Position.Z, r = radius })
		end
	end
	return zones
end

local function setWorld(player: Player, id: string)
	current[player] = id
	player:SetAttribute("World", id)
end

-- The player's home island, if they have one this session.
function WorldService.getHome(player: Player): Home?
	return owners[player]
end

function WorldService.getHomes(): { Home }
	return homes
end

-- Calls `listener(player, home)` each time a player is given a home island.
function WorldService.onHomeAssigned(listener: (Player, Home) -> ())
	table.insert(assignedListeners, listener)
end

-- Calls `listener(home, shown)` each time a home island is shown (its owner
-- joined) or hidden again (D36). Not called for homes hidden at startup.
function WorldService.onHomeVisibility(listener: (Home, boolean) -> ())
	table.insert(visibilityListeners, listener)
end

-- Whether a home island is in the world now (always true without D36 hiding).
function WorldService.isShown(home: Home): boolean
	return home.model.Parent == homesFolder
end

-- Calls `listener(player)` each time a fall sends a player home.
-- D41: called just before a player's own trip moves them (portal, visit,
-- plaza, teleport home), so a cloud borrowed a moment ago can stay behind.
function WorldService.onTrip(listener: (Player) -> ())
	table.insert(tripListeners, listener)
end

local function tripping(player: Player)
	for _, listener in tripListeners do
		local ok, err = pcall(listener, player)
		if not ok then
			warn("[WorldService] trip listener: " .. tostring(err))
		end
	end
end

function WorldService.onFell(listener: (Player) -> ())
	table.insert(fellListeners, listener)
end

-- Where a player stands after spawning or falling: their home pad facing the
-- shared island, or the shared spawn facing the island centre if they have no home.
local function homeCFrame(player: Player): CFrame
	-- in a Sky World, a fall lands on that world's spawn, facing its centre (D25)
	local sky = skyWorlds[WorldService.worldOf(player)]
	if sky then
		local flat = (sky.center - sky.spawn) * Vector3.new(1, 0, 1)
		return CFrame.lookAt(
			sky.spawn,
			sky.spawn + (if flat.Magnitude > 1e-3 then flat.Unit else -Vector3.zAxis)
		)
	end
	local home = owners[player]
	if home then
		local at = home.spawn + Vector3.new(0, 3, 0)
		return CFrame.lookAt(at, at + home.front)
	end
	local at = WorldService.SpawnPosition
	local flat = (WorldService.IslandCenter - at) * Vector3.new(1, 0, 1)
	return CFrame.lookAt(at, at + (if flat.Magnitude > 1e-3 then flat.Unit else -Vector3.zAxis))
end

-- D36: where a trip to the plaza (or a fall off it) lands: its spawn, facing the middle.
local function plazaCFrame(): CFrame
	local at = WorldService.SpawnPosition + Vector3.new(0, 3, 0)
	local flat = (WorldService.IslandCenter - at) * Vector3.new(1, 0, 1)
	return CFrame.lookAt(at, at + (if flat.Magnitude > 1e-3 then flat.Unit else -Vector3.zAxis))
end

-- Moves the character home and tells its client, which owns the character's
-- physics, to do the same (and to turn the camera; with `fell`, to fade too).
local function sendHome(player: Player, character: Model, fell: boolean)
	local root = character:WaitForChild("HumanoidRootPart", 5)
	if not (character.Parent and root and root:IsA("BasePart")) then
		return
	end
	local target = homeCFrame(player)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(target)
	local event = Remotes.get("SentHome") :: RemoteEvent
	event:FireClient(player, target, fell)
end

-- Sends a fallen player home without dying, at most once a second.
function WorldService.returnHome(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid and humanoid.Health > 0) then
		return
	end
	if (travelling[player] or 0) > os.clock() then
		return -- mid portal trip: the move itself may pass under the plane
	end
	if not fallLimiter:allow(player, os.clock()) then
		return
	end
	for _, listener in fellListeners do
		task.spawn(listener, player)
	end
	-- D36: a fall off the plaza lands back on the plaza, not on the far home
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and WorldService.worldOf(player) == HUB then
		local flat = (root.Position - WorldService.IslandCenter) * Vector3.new(1, 0, 1)
		if flat.Magnitude <= cfg.PlazaFallReach then
			local target = plazaCFrame()
			root.AssemblyLinearVelocity = Vector3.zero
			character:PivotTo(target)
			local event = Remotes.get("SentHome") :: RemoteEvent
			event:FireClient(player, target, true)
			return
		end
	end
	sendHome(player, character, true)
end

type TripResult = { ok: boolean, reason: string?, world: string?, price: number? }

-- D36: a gate of `portal` on the ring of a home that is in the world, within
-- reach of `position`, or nil.
local function ringGateNear(position: Vector3, portal: string): BasePart?
	for home, list in ringGates do
		if home.model.Parent == homesFolder then
			for _, g in list do
				if
					g.portal == portal
					and (position - g.gate.Position).Magnitude <= WorldConfig.PortalRange
				then
					return g.gate
				end
			end
		end
	end
	return nil
end

-- D36: the portal that is not a Sky World: "Plaza" stands on every home's ring.
-- (D41 removed the "MyIsland" gates; old clients asking for one are refused.)
local function specialTrip(player: Player, portal: string): TripResult
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) then
		return { ok = false, reason = "no_portal" }
	end
	if WorldService.worldOf(player) ~= HUB then
		return { ok = false, reason = "wrong_side" }
	end
	if portal ~= "Plaza" then
		return { ok = false, reason = "no_portal" }
	end
	local near = ringGateNear(root.Position, portal)
	if not near then
		return { ok = false, reason = "too_far" }
	end
	local ok, reason = WorldService.toPlaza(player, false)
	if ok then
		Telemetry.event(player, "WorldTrip_" .. portal)
	end
	return { ok = ok, reason = reason, world = portal }
end

-- A portal trip (D25). The player must be in the world where the portal
-- stands, close to its Gate, and the destination must be open.
local function onUsePortal(player: Player, portal: any): TripResult
	if type(portal) ~= "string" or #portal > 32 then
		return { ok = false, reason = "bad_portal" }
	end
	if portal == "Plaza" or portal == "MyIsland" then -- "MyIsland" is refused (D41)
		return specialTrip(player, portal)
	end
	local here = WorldService.worldOf(player)
	local destination, why = Worlds.portalTarget(cfg, portal, here)
	if not destination then
		return { ok = false, reason = why }
	end
	local gate = gates[if portal == "Home" then "Home:" .. here else portal]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) then
		return { ok = false, reason = "no_portal" }
	end
	-- D36: a Sky World portal on a home's ring counts like the plaza's own
	local ring = if portal ~= "Home" then ringGateNear(root.Position, portal) else nil
	if ring then
		gate = ring
	end
	if not gate then
		return { ok = false, reason = "no_portal" }
	end
	if (root.Position - gate.Position).Magnitude > WorldConfig.PortalRange then
		return { ok = false, reason = "too_far" }
	end
	if destination ~= HUB and not skyWorlds[destination] then
		return { ok = false, reason = "no_portal" }
	end
	local data = DataService.read(player)
	if not data then
		return { ok = false, reason = "not_ready" }
	end
	if not Worlds.isOpen(cfg, data, destination) then
		return { ok = false, reason = "locked", world = destination }
	end
	local t = os.clock()
	if t - (lastTrip[player] or -math.huge) < WorldConfig.TravelCooldown then
		return { ok = false, reason = "cooldown" }
	end
	lastTrip[player] = t
	travelling[player] = t + 3
	tripping(player)

	setWorld(player, destination)
	local target = homeCFrame(player)
	-- load the far island around the arrival point before moving there
	pcall(function()
		player:RequestStreamAroundAsync(target.Position, 5)
	end)
	if player.Character ~= character then
		-- respawned (or died) while the island loaded: a new character always
		-- starts at home in the hub, so the server's world must say so too
		setWorld(player, HUB)
		travelling[player] = nil
		return { ok = false, reason = "respawned" }
	end
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(target)
	local event = Remotes.get("SentHome") :: RemoteEvent
	event:FireClient(player, target, true) -- fade and cancel any open catch
	Telemetry.event(player, "WorldTrip_" .. destination)
	return { ok = true, world = destination }
end

-- Developer teleport (D28a): straight to any world's spawn, no portal or
-- unlock needed. DevService checks who may call it.
function WorldService.travelTo(player: Player, destination: string): (boolean, string?)
	if destination ~= HUB and not skyWorlds[destination] then
		return false, "no_world"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) then
		return false, "no_character"
	end
	travelling[player] = os.clock() + 3
	setWorld(player, destination)
	local target = homeCFrame(player)
	pcall(function()
		player:RequestStreamAroundAsync(target.Position, 5)
	end)
	if player.Character ~= character then
		setWorld(player, HUB)
		travelling[player] = nil
		return false, "respawned"
	end
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(target)
	local event = Remotes.get("SentHome") :: RemoteEvent
	event:FireClient(player, target, true)
	return true, nil
end

-- Takes a player to a home island's spawn pad, facing its middle (D27 S6
-- visits; also "go home"). Works from any world: the player lands in the hub.
-- Shares the portal trip cooldown, so visits can't be spammed.
function WorldService.visit(player: Player, home: Home): (boolean, string?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) then
		return false, "no_character"
	end
	local t = os.clock()
	if t - (lastTrip[player] or -math.huge) < WorldConfig.TravelCooldown then
		return false, "cooldown"
	end
	lastTrip[player] = t
	travelling[player] = t + 3
	tripping(player)
	setWorld(player, HUB)
	local at = home.spawn + Vector3.new(0, 3, 0)
	local target = CFrame.lookAt(at, Vector3.new(home.center.X, at.Y, home.center.Z))
	pcall(function()
		player:RequestStreamAroundAsync(target.Position, 5)
	end)
	if player.Character ~= character then
		travelling[player] = nil
		return false, "respawned"
	end
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(target)
	local event = Remotes.get("SentHome") :: RemoteEvent
	event:FireClient(player, target, true) -- fade and cancel any open catch
	return true, nil
end

-- D41: the Teleport home button. From anywhere, straight to your own spawn
-- pad, with its own cooldown on top of the trip cooldown. Towed clouds follow
-- (TowService keeps them by you), except one borrowed a moment ago (onTrip).
function WorldService.goHome(player: Player): (boolean, string?)
	local home = owners[player]
	if not home then
		return false, "no_home"
	end
	local t = os.clock()
	if t - (lastHome[player] or -math.huge) < WorldConfig.HomeTeleportCooldown then
		return false, "cooldown"
	end
	local ok, reason = WorldService.visit(player, home)
	if ok then
		lastHome[player] = t
	end
	return ok, reason
end

-- Takes a player to the plaza spawn, facing the plaza's middle (D36: the
-- Visit list's Plaza button, and visitors on an island that is going away).
-- `force` skips the trip cooldown (only for the server's own moves).
function WorldService.toPlaza(player: Player, force: boolean?): (boolean, string?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) then
		return false, "no_character"
	end
	local t = os.clock()
	if not force and t - (lastTrip[player] or -math.huge) < WorldConfig.TravelCooldown then
		return false, "cooldown"
	end
	lastTrip[player] = t
	travelling[player] = t + 3
	if not force then
		tripping(player)
	end
	setWorld(player, HUB)
	local target = plazaCFrame()
	pcall(function()
		player:RequestStreamAroundAsync(target.Position, 5)
	end)
	if player.Character ~= character then
		travelling[player] = nil
		return false, "respawned"
	end
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(target)
	local event = Remotes.get("SentHome") :: RemoteEvent
	event:FireClient(player, target, true) -- fade and cancel any open catch
	return true, nil
end

-- W4 (Emile approved 2026-12-17): the Travel button. Straight to an opened
-- Sky World's spawn from anywhere, so the long walk to its gate is optional.
-- Shut worlds still need their goals and the walk. Shares Teleport home's
-- cooldown (D41) and the trip cooldown.
local function onTravelToWorld(player: Player, worldId: any): TripResult
	if type(worldId) ~= "string" or #worldId > 32 or not skyWorlds[worldId] then
		return { ok = false, reason = "no_world" }
	end
	local data = DataService.read(player)
	if not data then
		return { ok = false, reason = "not_ready" }
	end
	if not Worlds.isOpen(cfg, data, worldId) then
		return { ok = false, reason = "locked", world = worldId }
	end
	if WorldService.worldOf(player) == worldId then
		return { ok = false, reason = "already_here", world = worldId }
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) then
		return { ok = false, reason = "no_character" }
	end
	local t = os.clock()
	if
		t - (lastHome[player] or -math.huge) < WorldConfig.HomeTeleportCooldown
		or t - (lastTrip[player] or -math.huge) < WorldConfig.TravelCooldown
	then
		return { ok = false, reason = "cooldown" }
	end
	lastHome[player] = t
	lastTrip[player] = t
	travelling[player] = t + 3
	tripping(player)
	setWorld(player, worldId)
	local target = homeCFrame(player)
	pcall(function()
		player:RequestStreamAroundAsync(target.Position, 5)
	end)
	if player.Character ~= character then
		setWorld(player, HUB)
		travelling[player] = nil
		return { ok = false, reason = "respawned" }
	end
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(target)
	local event = Remotes.get("SentHome") :: RemoteEvent
	event:FireClient(player, target, true) -- fade and cancel any open catch
	Telemetry.event(player, "WorldTravel_" .. worldId)
	return { ok = true, world = worldId }
end

-- Opens a Sky World once its goals are done (D40; D25 sold them for
-- Sunbeams), all in one save update. Nothing is paid.
local function onUnlockWorld(player: Player, worldId: any): TripResult
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	local opened, reason = false, nil
	local written = DataService.update(player, function(data)
		opened, reason = Worlds.unlock(cfg, data, worldId, CloudTypes :: any)
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if not opened then
		return { ok = false, reason = reason }
	end
	Telemetry.event(player, "WorldOpened_" .. tostring(worldId))
	return { ok = true, world = worldId }
end

-- D40: a world whose goals are all done opens by itself, with a celebration
-- on the player's screen (WorldFeed "opened").
local function openFinishedWorlds(player: Player)
	local data = DataService.read(player)
	if not data then
		return
	end
	for _, id in WorldConfig.Order do
		if not Worlds.isOpen(cfg, data, id) then
			local ready = true
			for _, g in Worlds.progress(cfg, data, id, CloudTypes :: any) do
				if g.have < g.n then
					ready = false
					break
				end
			end
			if ready then
				local opened = false
				DataService.update(player, function(d)
					opened = Worlds.unlock(cfg, d, id, CloudTypes :: any)
				end)
				if opened then
					Telemetry.event(player, "WorldOpened_" .. id)
					local feed = Remotes.get("WorldFeed") :: RemoteEvent
					feed:FireClient(player, "opened", id)
				end
			end
		end
	end
end

-- Puts a hidden home back in the world (D36).
local function show(home: Home)
	home.model:SetAttribute("Fading", nil)
	if home.model.Parent == homesFolder then
		return
	end
	home.model:SetAttribute("ShownAt", Workspace:GetServerTimeNow()) -- clients fade it in
	home.model.Parent = homesFolder
	for _, listener in visibilityListeners do
		task.spawn(listener, home, true)
	end
end

-- Hides an unowned home after its fade, unless someone got it meanwhile.
local function hideLater(home: Home)
	local hidden = hiddenHomes
	if not hidden then
		return -- D36 off: the home stays, labelled free
	end
	home.model:SetAttribute("Fading", true) -- clients fade it out (HomeFadeController)
	task.delay(cfg.HomeFadeTime, function()
		if home.model:GetAttribute("OwnerUserId") ~= 0 or home.model:GetAttribute("Fading") ~= true then
			return
		end
		home.model:SetAttribute("Fading", nil)
		home.model.Parent = hidden
		for _, listener in visibilityListeners do
			task.spawn(listener, home, false)
		end
	end)
end

-- Sends everyone standing on `home` (its owner is leaving) to the plaza first.
local function evacuate(home: Home, leaving: Player)
	local margin = cfg.HomeEvacuateMargin
	local island = { x = home.center.X, z = home.center.Z, r = home.radius }
	local c = WorldService.IslandCenter
	local plaza = { x = c.X, z = c.Z, r = WorldService.IslandRadius }
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if other ~= leaving and root and root:IsA("BasePart") then
			local p = root.Position
			if
				Worlds.standsOnHome(p.X, p.Z, island, margin, plaza)
				and WorldService.worldOf(other) == HUB
			then
				task.spawn(WorldService.toPlaza, other, true)
			end
		end
	end
end

local function assign(player: Player)
	for _, home in homes do
		if home.model:GetAttribute("OwnerUserId") == 0 then
			owners[player] = home
			show(home)
			home.model:SetAttribute("OwnerUserId", player.UserId)
			home.model.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
			home.model:AddPersistentPlayer(player)
			if home.sign then
				home.sign.Text = player.DisplayName .. "'s island"
			end
			for _, listener in assignedListeners do
				task.spawn(listener, player, home)
			end
			return
		end
	end
	warn("[WorldService] no free home island for " .. player.Name .. "; set Max Players to " .. #homes)
end

local function release(player: Player)
	local home = owners[player]
	if not home then
		return
	end
	owners[player] = nil
	-- visitors leave before the grown land under them goes (D36)
	evacuate(home, player)
	home.model:SetAttribute("OwnerUserId", 0)
	-- can throw "player isn't in datamodel" once the player is already gone
	-- (seen at Studio Stop); the rest of the clean-up must still run
	pcall(function()
		home.model:RemovePersistentPlayer(player)
	end)
	home.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	if home.sign then
		home.sign.Text = "Free island"
	end
	for _, plot in home.plots do
		local visual = plot:FindFirstChild("Visual")
		if visual then
			visual:Destroy()
		end
		plot:SetAttribute("Growing", nil)
		plot:SetAttribute("PlantName", nil)
	end
	-- and its own colours (D7 island theme)
	IslandPaint.apply(home.model, nil)
	-- a freed island goes back to its plain size (D27 S5 grown land and decor)
	for _, name in { "IslandGrowth", "IslandDecor", "IslandClouds", "Pens", "Kingdom" } do
		local extra = home.model:FindFirstChild(name)
		if extra then
			extra:Destroy()
		end
	end
	IslandBuilder.setFence(home.model, true)
	hideLater(home)
end

function WorldService.start()
	local function added(player: Player)
		assign(player)
		setWorld(player, HUB)
		player.CharacterAdded:Connect(function(character)
			setWorld(player, HUB) -- a new character always starts at home
			sendHome(player, character, false)
		end)
		if player.Character then
			task.spawn(sendHome, player, player.Character, false)
		end
	end
	Players.PlayerAdded:Connect(added)
	for _, player in Players:GetPlayers() do
		task.spawn(added, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		release(player)
		fallLimiter:forget(player)
		current[player] = nil
		lastTrip[player] = nil
		lastHome[player] = nil
		travelling[player] = nil
	end)

	-- Sky Worlds (D25): portal trips, unlocking, and saves cleaned of unknown worlds
	local usePortal = Remotes.get("UsePortal") :: RemoteFunction
	usePortal.OnServerInvoke = onUsePortal
	local unlockWorld = Remotes.get("UnlockWorld") :: RemoteFunction
	unlockWorld.OnServerInvoke = onUnlockWorld
	local travel = Remotes.get("TravelToWorld") :: RemoteFunction
	travel.OnServerInvoke = onTravelToWorld
	local function cleanWorlds(player: Player)
		DataService.update(player, function(data)
			data.worlds = Worlds.clean(cfg, data.worlds)
		end)
	end
	DataService.onLoaded(cleanWorlds)
	-- Studio only: setting Workspace.TestSunbeams to a number gives every
	-- loaded player that many Sunbeams once, to test world unlocks
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("TestSunbeams"):Connect(function()
			local amount = Workspace:GetAttribute("TestSunbeams")
			if type(amount) ~= "number" or amount <= 0 then
				return
			end
			Workspace:SetAttribute("TestSunbeams", nil)
			for _, player in Players:GetPlayers() do
				DataService.update(player, function(data)
					data.currency += math.floor(amount)
				end)
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		if DataService.isLoaded(player) then
			cleanWorlds(player) -- loaded before this service started
		end
	end

	-- D40: open worlds whose goals are done
	task.spawn(function()
		while true do
			task.wait(3)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(openFinishedWorlds, player)
				if not ok then
					warn("[WorldService] " .. tostring(err))
				end
			end
		end
	end)

	-- height check: catches a fall fast enough to pass the plane between frames
	local sinceCheck = 0
	RunService.Heartbeat:Connect(function(dt)
		sinceCheck += dt
		local plane = fallPlane
		if sinceCheck < 0.25 or not plane then
			return
		end
		sinceCheck = 0
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and FallCheck.isBelow(root.Position.Y, plane.Position.Y) then
				WorldService.returnHome(player)
			end
		end
	end)
end

return WorldService

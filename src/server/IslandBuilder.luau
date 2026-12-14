--!strict
-- Builds a home island's land (D27 S5, D38). D38 (Emile approved 2026-12-11):
-- every home is a full island from level 1, as big as a Sky World (FullRadius),
-- and levels open zones on it instead of adding land: decor rows the level
-- hasn't reached sit under cloud fog with an "Opens at level N" sign. Level 5
-- adds a pond and a waterfall, level 8 a second floating tier with a bridge,
-- level 10 a little Sky Palace. Seeded by the home's index, so an island looks
-- the same on every visit. Server only; everything sits in <home>/IslandGrowth.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DecorShapes = require(Shared:WaitForChild("DecorShapes"))
local Assets = require(script.Parent:WaitForChild("Assets"))
local Island = require(Shared:WaitForChild("Island"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local DecorConfig = require(Shared.Config:WaitForChild("DecorConfig"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local SceneryConfig = require(Shared.Config:WaitForChild("SceneryConfig"))
local Scenery = require(Shared:WaitForChild("Scenery"))
local Worlds = require(Shared:WaitForChild("Worlds"))
local SceneryBuilder = require(script.Parent:WaitForChild("SceneryBuilder"))

local IslandBuilder = {}

local GRASS = Color3.fromRGB(118, 214, 120)
local GRASS_LIGHT = Color3.fromRGB(150, 228, 140)
local ROCK = Color3.fromRGB(176, 150, 128)
local WATER = Color3.fromRGB(110, 200, 255)
local STONE = Color3.fromRGB(245, 240, 232)
local ROOF = Color3.fromRGB(255, 150, 200)
local WOOD = Color3.fromRGB(196, 150, 104)

local TOP_RADIUS = IslandConfig.TopRadius
local RING_STEP = IslandConfig.RingStep
local FULL_RADIUS = IslandConfig.FullRadius
local FOG = Color3.fromRGB(250, 250, 255)

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

-- A flat round piece of land whose top sits at `top`, with a rocky bottom.
local function blob(centre: Vector3, diameter: number, top: number, color: Color3, parent: Instance)
	local height = 3
	local land = part({
		Name = "Land",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, diameter, diameter),
		CFrame = CFrame.new(centre.X, top - height / 2, centre.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
	}, parent)
	-- D7 island themes repaint by role (IslandTheme); the lighter blobs take the edge colour
	land:SetAttribute("ThemeRole", if color == GRASS then "surface" else "edge")
	-- the rock's top stays inside the land slab: on the big D38 blobs the old
	-- offset (top - height - 0.22 d) pushed a ball up to 50 studs through the
	-- grass, as huge brown domes over the island
	local rockSize = diameter * 0.8
	local rock = part({
		Name = "Rock",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * rockSize,
		CFrame = CFrame.new(centre.X, top - height + 0.5 - rockSize / 2, centre.Z),
		Color = ROCK,
		CanCollide = false,
		CastShadow = false,
	}, parent)
	rock:SetAttribute("ThemeRole", "underside")
end

-- Where decor slot `n` sits on this island, on the ground (D27 S5). The
-- layout itself is pure maths in Island.slotOffset, so tests can check it.
function IslandBuilder.slotPosition(centre: Vector3, outward: Vector3, n: number): Vector3
	local right = Vector3.new(-outward.Z, 0, outward.X)
	local out, across = Island.slotOffset(IslandConfig :: any, n)
	return centre + outward * out + right * across
end

-- The home's little fence along its outward edge would block the walk onto
-- the land round it. With D38's full island it is always hidden (it comes back
-- when the home is freed).
function IslandBuilder.setFence(model: Model, shown: boolean)
	local fence = model:FindFirstChild("Fence")
	if not fence then
		return
	end
	for _, p in fence:GetDescendants() do
		if p:IsA("BasePart") then
			p.Transparency = if shown then 0 else 1
			p.CanCollide = shown
			p.CanQuery = shown
		end
	end
end

local function outwardOf(front: Vector3): Vector3
	return -Vector3.new(front.X, 0, front.Z).Unit
end

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- Builds one shape (DecorShapes) standing at `base`, its front facing `faceTo`.
local function buildShape(pieces: { DecorShapes.Piece }, base: CFrame, parent: Instance)
	for _, piece in pieces do
		local size = Vector3.new(piece.size[1], piece.size[2], piece.size[3])
		local cf = base * CFrame.new(piece.at[1], piece.at[2], piece.at[3])
		local shape = Enum.PartType.Block
		if piece.shape == "Ball" then
			shape = Enum.PartType.Ball
		elseif piece.shape == "Cylinder" then
			-- a Roblox cylinder lies along X; stand it up
			shape = Enum.PartType.Cylinder
			size = Vector3.new(piece.size[2], piece.size[1], piece.size[3])
			cf *= CFrame.Angles(0, 0, math.rad(90))
		elseif piece.shape == "Disc" then
			-- a cylinder whose round face looks to the front
			shape = Enum.PartType.Cylinder
			size = Vector3.new(piece.size[3], piece.size[2], piece.size[1])
			cf *= CFrame.Angles(0, math.rad(90), 0)
		end
		part({
			Name = piece.shape,
			Shape = shape,
			Size = size,
			CFrame = cf,
			Color = rgb((DecorShapes.COLORS :: any)[piece.color] or DecorShapes.COLORS.White),
			Material = if piece.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			Transparency = piece.transparency or 0,
			CastShadow = not piece.neon,
		}, parent)
	end
end

-- Rebuilds the decor on a home: each placed item, and a glowing ring on every
-- empty slot the level has opened. Each slot is a Model with Slot and
-- OwnerUserId attributes (and ItemId when filled), so the owner's client can
-- add its own prompts. Everything sits in <home>/IslandDecor.
function IslandBuilder.buildDecor(
	model: Model,
	centre: Vector3,
	front: Vector3,
	island: any,
	ownerUserId: number
)
	local old = model:FindFirstChild("IslandDecor")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "IslandDecor"
	local outward = outwardOf(front)
	local look = Vector3.new(centre.X, centre.Y, centre.Z)
	for n = 1, Island.slots(IslandConfig :: any, island.level) do
		local pos = IslandBuilder.slotPosition(centre, outward, n)
		local base = CFrame.lookAt(pos, Vector3.new(look.X, pos.Y, look.Z))
		local itemId = island.decor[tostring(n)]
		local shape = itemId and DecorShapes.Items[itemId]
		local slot = Instance.new("Model")
		slot.Name = "Slot_" .. n
		slot:SetAttribute("Slot", n)
		slot:SetAttribute("OwnerUserId", ownerUserId)
		if shape then
			slot:SetAttribute("ItemId", itemId)
			local item = (DecorConfig.Items :: any)[itemId]
			slot:SetAttribute("ItemName", if item then item.displayName else itemId)
			-- Codex's model (Templates/Decor/<id>, pivot at the bottom, D29), else the shape
			local art = if Assets.template("Decor/" .. itemId) then Assets.clone("Decor/" .. itemId) else nil
			if art then
				for _, d in art:GetDescendants() do
					if d:IsA("BasePart") then
						d.Anchored = true
					end
				end
				art:PivotTo(base)
				art.Name = "Art"
				art.Parent = slot
			else
				buildShape(shape, base, slot)
			end
		else
			buildShape(DecorShapes.Slot, base, slot)
			for _, p in slot:GetChildren() do
				if p:IsA("BasePart") then
					p.CanCollide = false
				end
			end
		end
		local art = slot:FindFirstChild("Art")
		local first = if art
				and art:IsA("Model")
				and art.PrimaryPart
			then art.PrimaryPart
			else slot:FindFirstChildWhichIsA("BasePart")
		if first then
			slot.PrimaryPart = first
		end
		slot.Parent = folder
	end
	folder.Parent = model
end

-- Builds the player's caught clouds floating round their island (D27 S5c):
-- small puffy clouds in their type's colour (Golden and Rainbow ones in their
-- variant colour), spread over the outward side. Static here; each client
-- bobs the models tagged "FloatingCloud". In <home>/IslandClouds.
function IslandBuilder.buildClouds(
	model: Model,
	centre: Vector3,
	front: Vector3,
	clouds: { { cloudType: string, variant: string } },
	level: number,
	seed: number
)
	local old = model:FindFirstChild("IslandClouds")
	if old then
		old:Destroy()
	end
	if #clouds == 0 then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "IslandClouds"
	local rng = Random.new(seed * 104729 + 7)
	local outward = outwardOf(front)
	local right = Vector3.new(-outward.Z, 0, outward.X)
	local reach = TOP_RADIUS + (math.max(level, 1) - 1) * RING_STEP + 6
	for i, c in clouds do
		local def = (CloudTypes :: any)[c.cloudType]
		local variant = (VariantConfig :: any).Variants and (VariantConfig :: any).Variants[c.variant]
		local colour: Color3 = (variant and c.variant ~= "Normal" and variant.color)
			or (def and def.color)
			or Color3.fromRGB(250, 250, 255)
		-- spread across the outward half circle, alternating sides
		local t = (i - 0.5) / #clouds
		local a = math.rad(-110 + t * 220) + rng:NextNumber(-0.08, 0.08)
		local dir = outward * math.cos(a) + right * math.sin(a)
		local pos = centre
			+ dir * (reach * rng:NextNumber(0.75, 1.05))
			+ Vector3.new(0, rng:NextNumber(7, 14), 0)
		local cloud = Instance.new("Model")
		cloud.Name = "Cloud_" .. i
		local size = rng:NextNumber(2.2, 3)
		local core = part({
			Name = "Puff",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * size,
			CFrame = CFrame.new(pos),
			Color = colour,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}, cloud)
		for _, side in { -1, 1 } do
			part({
				Name = "Puff",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * size * 0.75,
				CFrame = CFrame.new(pos + right * side * size * 0.55 + Vector3.new(0, -size * 0.12, 0)),
				Color = colour,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			}, cloud)
		end
		if c.variant ~= "Normal" then
			cloud:SetAttribute("Sparkle", true)
		end
		cloud.PrimaryPart = core
		cloud:SetAttribute("Phase", rng:NextNumber(0, math.pi * 2))
		CollectionService:AddTag(cloud, "FloatingCloud")
		cloud.Parent = folder
	end
	folder.Parent = model
end

-- Rebuilds the growth for `level` on a home model. `centre` is the top
-- surface centre, `front` the unit vector toward the shared island, `seed` the
-- home index. Returns the number of parts built.
-- The lowest island level whose decor slots reach slot `n`.
local function levelForSlot(n: number): number
	for level = 1, IslandConfig.MaxLevel do
		if Island.slots(IslandConfig :: any, level) >= n then
			return level
		end
	end
	return IslandConfig.MaxLevel
end

-- A soft cloud bank over a zone the island level hasn't opened yet (D38).
local function fogPuff(pos: Vector3, parent: Instance)
	for i, offset in { Vector3.new(0, 1.6, 0), Vector3.new(2.6, 1, 0.8), Vector3.new(-2.4, 1.1, -0.6) } do
		part({
			Name = "Fog",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * (if i == 1 then 6 else 4.4),
			CFrame = CFrame.new(pos + offset),
			Color = FOG,
			Transparency = 0.1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}, parent)
	end
end

local function zoneSign(pos: Vector3, level: number, parent: Instance)
	local anchor = part({
		Name = "ZoneSign",
		Size = Vector3.one,
		CFrame = CFrame.new(pos + Vector3.new(0, 6, 0)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	}, parent)
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(170, 36)
	board.MaxDistance = 120
	board.Parent = anchor
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundColor3 = Color3.fromRGB(255, 250, 235)
	text.BackgroundTransparency = 0.15
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(80, 70, 110)
	text.Text = "Opens at level " .. level
	text.Parent = board
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = text
end

-- The walks from a home's centre out to each of its portal gates (D40), as
-- Scenery lanes: scenery keeps off them and lamp posts line them.
function IslandBuilder.homeLanes(centre: Vector3, front: Vector3, from: number, to: number): { Scenery.Lane }
	local flat = Vector3.new(front.X, 0, front.Z).Unit
	local right = Vector3.new(-flat.Z, 0, flat.X)
	local lanes: { Scenery.Lane } = {}
	for _, slot in (WorldConfig :: any).HomePortals.slots do
		local f, r = Worlds.portalOffset(slot.angle, 1)
		local dir = (flat * f + right * r).Unit
		table.insert(lanes, {
			x = centre.X,
			z = centre.Z,
			dx = dir.X,
			dz = dir.Z,
			from = from,
			to = to,
			half = SceneryConfig.Home.laneHalfWidth,
		})
	end
	return lanes
end

-- Scenery over a home's open land (Emile, 2026-12-14: "The islands shouldn't
-- be bare and empty"): themed clusters of trees, flowers, rocks and cloud
-- tufts on the core's outer ring and every lobe, and a lamp-lit path to each
-- gate. The same for every level and seeded by the home's index, so it is
-- built once and kept when the land is rebuilt. In <home>/IslandScenery.
local function buildScenery(model: Model, centre: Vector3, front: Vector3, seed: number)
	if model:FindFirstChild("IslandScenery") then
		return
	end
	local cfg = SceneryConfig.Home
	local folder = Instance.new("Folder")
	folder.Name = "IslandScenery"
	local outward = outwardOf(front)
	local land = Island.landSpots(IslandConfig :: any, centre.X, centre.Y, centre.Z, outward.X, outward.Z)
	local keepOut = { { x = centre.X, z = centre.Z, r = cfg.keepCentre } }
	local pathFrom = cfg.keepCentre - 14
	local lanes = IslandBuilder.homeLanes(centre, front, pathFrom, FULL_RADIUS - 1)
	local used = 0
	if cfg.lanePath then
		used += SceneryBuilder.paths(lanes, cfg.pathWidth, centre.Y, folder)
	end
	local posts =
		Scenery.lanePosts(lanes, cfg.lampEvery, land, SceneryConfig.Edge, keepOut, SceneryConfig.LampScale)
	used += SceneryBuilder.props(posts, centre.Y, folder, cfg.maxParts - used)
	local rand = SceneryBuilder.source(seed * 104729 + 7)
	local props =
		Scenery.scatter(SceneryBuilder.params(land, keepOut, lanes, cfg.clusters, cfg.props, posts), rand)
	SceneryBuilder.props(props, centre.Y, folder, cfg.maxParts - used)
	folder.Parent = model
end

function IslandBuilder.build(
	model: Model,
	centre: Vector3,
	front: Vector3,
	level: number,
	seed: number
): number
	local old = model:FindFirstChild("IslandGrowth")
	if old then
		old:Destroy()
	end
	IslandBuilder.setFence(model, false)
	local folder = Instance.new("Folder")
	folder.Name = "IslandGrowth"
	local rng = Random.new(seed * 7919 + 13)
	local outward = outwardOf(front)
	local right = Vector3.new(-outward.Z, 0, outward.X)
	local top = centre.Y
	level = math.clamp(level, 1, IslandConfig.MaxLevel)
	-- D38: the full island, a hair under the home top so the two never flicker
	blob(centre, FULL_RADIUS * 2, top - 0.05, GRASS, folder)
	local rim = IslandConfig.RimBlobs
	for i = 1, rim do
		local a = (i - 1) / rim * math.pi * 2 + rng:NextNumber(-0.06, 0.06)
		local dir = outward * math.cos(a) + right * math.sin(a)
		local pos = centre + dir * (FULL_RADIUS - rng:NextNumber(4, 8))
		blob(pos, rng:NextNumber(24, 32), top - 0.1, if i % 2 == 0 then GRASS else GRASS_LIGHT, folder)
	end
	-- the lobes that make the island more than a circle, each with a soft rim
	for _, lobe in IslandConfig.Lobes do
		local a = math.rad(lobe.angle)
		local dir = outward * math.cos(a) + right * math.sin(a)
		local mid = centre + dir * lobe.d
		blob(mid, lobe.radius * 2, top - 0.08, GRASS, folder)
		local n = IslandConfig.LobeRimBlobs
		for i = 1, n do
			-- spread over the lobe's outer half only; the inner half meets the core
			local t = a + math.rad(-80 + (i - 1) * (160 / math.max(n - 1, 1)))
			local edgeDir = outward * math.cos(t) + right * math.sin(t)
			local pos = mid + edgeDir * (lobe.radius - rng:NextNumber(4, 8))
			blob(pos, rng:NextNumber(20, 28), top - 0.1, if i % 2 == 0 then GRASS else GRASS_LIGHT, folder)
		end
	end
	-- zones the level hasn't opened: fog on each slot, one sign per decor row
	local signed: { [number]: boolean } = {}
	for n = Island.slots(IslandConfig :: any, level) + 1, Island.slots(IslandConfig :: any, IslandConfig.MaxLevel) do
		local pos = IslandBuilder.slotPosition(centre, outward, n)
		fogPuff(pos, folder)
		local _, _, rowD = Island.slotOffset(IslandConfig :: any, n)
		if not signed[rowD] then
			signed[rowD] = true
			zoneSign(pos, levelForSlot(n), folder)
		end
	end
	-- the pond, tier and palace keep the spots they had on level 10 land
	local far = TOP_RADIUS + (IslandConfig.MaxLevel - 1) * RING_STEP
	-- a point `d` studs out, `degrees` to the right of the outward line
	local function at(d: number, degrees: number): Vector3
		local a = math.rad(degrees)
		return centre + (outward * math.cos(a) + right * math.sin(a)) * d
	end
	if level >= 5 then
		-- a pond with a waterfall pouring off the far edge
		local pondCfg = IslandConfig.Pond
		local pond = at(pondCfg.d, pondCfg.angle) -- beside the decor rows, never on them
		part({
			Name = "Pond",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, pondCfg.radius * 2, pondCfg.radius * 2),
			CFrame = CFrame.new(pond.X, top + 0.15, pond.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = WATER,
			Material = Enum.Material.Glass,
			Transparency = 0.2,
			CanCollide = false,
		}, folder)
		local edge = at(FULL_RADIUS + 2, pondCfg.angle)
		part({
			Name = "Waterfall",
			Size = Vector3.new(5, 26, 0.6),
			CFrame = CFrame.lookAt(
				Vector3.new(edge.X, top - 13, edge.Z),
				Vector3.new(centre.X, top - 13, centre.Z)
			),
			Color = WATER,
			Material = Enum.Material.Neon,
			Transparency = 0.35,
			CanCollide = false,
			CastShadow = false,
		}, folder)
	end
	if level >= 8 then
		-- a second floating tier, higher up, reached by a little bridge
		-- off to the side, outside the decor rows: its rock reaches down to the ground
		local tier = at(far + 2, IslandConfig.TierAngle)
		local tierTop = top + 10
		blob(tier, 22, tierTop, GRASS_LIGHT, folder)
		local foot = at(far - 6, IslandConfig.TierAngle + 10)
		local span = (Vector3.new(tier.X, tierTop, tier.Z) - Vector3.new(foot.X, top, foot.Z))
		local mid = Vector3.new(foot.X, top, foot.Z) + span / 2
		part({
			Name = "Bridge",
			Size = Vector3.new(5, 0.6, span.Magnitude),
			CFrame = CFrame.lookAt(mid, mid + span),
			Color = WOOD,
		}, folder)
		if level >= 10 then
			-- the Sky Palace on the upper tier
			local base = Vector3.new(tier.X, tierTop, tier.Z)
			part({
				Name = "Palace",
				Size = Vector3.new(10, 8, 10),
				CFrame = CFrame.new(base + Vector3.new(0, 4, 0)),
				Color = STONE,
			}, folder)
			for _, offset in
				{ Vector3.new(6, 0, 6), Vector3.new(-6, 0, 6), Vector3.new(6, 0, -6), Vector3.new(-6, 0, -6) }
			do
				part({
					Name = "Tower",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(14, 4, 4),
					CFrame = CFrame.new(base + offset + Vector3.new(0, 7, 0))
						* CFrame.Angles(0, 0, math.rad(90)),
					Color = STONE,
				}, folder)
				part({
					Name = "Roof",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * 4.6,
					CFrame = CFrame.new(base + offset + Vector3.new(0, 14.5, 0)),
					Color = ROOF,
				}, folder)
			end
		end
	end
	local n = #folder:GetChildren()
	folder.Parent = model
	buildScenery(model, centre, front, seed)
	return n
end

return IslandBuilder

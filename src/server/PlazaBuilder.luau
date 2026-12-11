--!strict
-- D36 slice 3 (B1): the plaza grows into one big shared island. The old
-- plaza (portals, beacon, trade circle, storm) stays in the middle; this
-- builds a wider disc round it from WorldConfig.Plaza and stand-in shapes for
-- each zone: a dance stage, the "Island of the hour" showcase, the Gift Post,
-- the market of shop stalls and a bounce course. Built by the server into
-- World/PlazaZones at startup, so the saved place is never changed. Stand-ins
-- until Codex makes the plaza art: a Model at Workspace/Templates/Plaza/<Slot>
-- replaces a stand-in with no code change (slots and their named parts in the
-- Codex art brief and docs/ART_INTAKE.md). What each zone does is wired
-- elsewhere (ShopUI finds the stalls by their "ShopStall" tag).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared:WaitForChild("Worlds"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local PlazaBuilder = {}

local cfg = WorldConfig :: any
local GRASS = Color3.fromRGB(150, 228, 140)
local LIP = Color3.fromRGB(112, 200, 118)
local ROCK = Color3.fromRGB(176, 150, 128)
local WOOD = Color3.fromRGB(205, 160, 112)
local ZONE = {
	stage = Color3.fromRGB(255, 190, 225),
	showcase = Color3.fromRGB(255, 236, 160),
	gift = Color3.fromRGB(190, 225, 255),
	market = Color3.fromRGB(255, 214, 170),
	course = Color3.fromRGB(240, 170, 255),
}

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

-- a flat round slab whose upper face is at `top`
local function disc(
	name: string,
	x: number,
	z: number,
	top: number,
	radius: number,
	height: number,
	color: Color3,
	parent: Instance
): Part
	return part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(x, top - height / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
	}, parent)
end

-- a floating name over a zone (BillboardGui, like the portal labels)
local function label(text: string, at: BasePart)
	local gui = Instance.new("BillboardGui")
	gui.Name = "ZoneLabel"
	gui.Size = UDim2.fromOffset(220, 44)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
	gui.MaxDistance = 140
	gui.AlwaysOnTop = false
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.4
	t.Text = text
	t.Parent = gui
	gui.Parent = at
end

-- a point `dist` studs out at `angle` degrees, at height `y`
local function spot(c: Vector3, angle: number, dist: number, y: number): Vector3
	local x, z = Worlds.zoneCentre({ angle = angle, dist = dist })
	return Vector3.new(c.X + x, y, c.Z + z)
end

-- faces `from` towards the plaza centre (flat)
local function facing(from: Vector3, c: Vector3): CFrame
	return CFrame.lookAt(from, Vector3.new(c.X, from.Y, c.Z))
end

-- Codex's model for `slot` (or the first of `slots` found), copied to `at`
-- (its pivot) under `folder`, and its part named `hook`. Nil: no model, so the
-- caller builds the stand-in. A model without its named part is reported once.
-- An empty `hook` takes the model's PrimaryPart or first part.
local warned: { [string]: boolean } = {}
local function fromArt(slots: { string }, hook: string, at: CFrame, folder: Instance): BasePart?
	local templates = Workspace:FindFirstChild("Templates")
	local shelf = templates and templates:FindFirstChild("Plaza")
	if not shelf then
		return nil
	end
	for _, slot in slots do
		local model = shelf:FindFirstChild(slot)
		if model and model:IsA("Model") then
			local part = if hook == ""
				then model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
				else model:FindFirstChild(hook, true)
			if not (part and part:IsA("BasePart")) then
				if not warned[slot] then
					warned[slot] = true
					warn(
						string.format(
							"[Assets] Templates/Plaza/%s has no part named %s",
							slot,
							if hook == "" then "(any)" else hook
						)
					)
				end
				return nil
			end
			local copy = model:Clone()
			copy:PivotTo(at)
			copy.Parent = folder
			if hook == "" then
				return copy.PrimaryPart or copy:FindFirstChildWhichIsA("BasePart", true)
			end
			return copy:FindFirstChild(hook, true) :: BasePart
		end
	end
	return nil
end

local NAMES = {
	Stage = "Dance Stage",
	Showcase = "Island of the Hour",
	GiftPost = "Gift Post",
	Market = "Sky Market",
	Course = "Bounce Course",
}

local function buildStage(zone: any, c: Vector3, top: number, folder: Instance)
	local at = spot(c, zone.angle, zone.dist, top)
	local art = fromArt({ "Stage" }, "Floor", facing(at, c), folder)
	local stage = art or disc("Stage", at.X, at.Z, top + 1.5, zone.r, 1.5, ZONE.stage, folder)
	stage:SetAttribute("PlazaZone", zone.id)
	stage:SetAttribute("Radius", zone.r) -- PlazaController: how far the floor reaches
	CollectionService:AddTag(stage, "DanceStage")
	label(NAMES.Stage, stage)
	if art then
		return
	end
	for i = 0, 3 do
		local post = spot(at, zone.angle + 45 + i * 90, zone.r - 1.5, top + 1.5 + 5)
		part(
			{ Name = "LightPost", Size = Vector3.new(1, 10, 1), CFrame = CFrame.new(post), Color = WOOD },
			folder
		)
		part({
			Name = "Light",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 2.4,
			CFrame = CFrame.new(post + Vector3.new(0, 5.6, 0)),
			Color = ZONE.stage,
			CanCollide = false,
		}, folder)
	end
end

local function buildShowcase(zone: any, c: Vector3, top: number, folder: Instance)
	local at = spot(c, zone.angle, zone.dist, top)
	local art = fromArt({ "Showcase" }, "Board", facing(at, c), folder)
	if art then
		CollectionService:AddTag(art, "IslandShowcase")
		label(NAMES.Showcase, art)
		return
	end
	local pad = disc("ShowcasePad", at.X, at.Z, top + 0.6, zone.r, 0.6, ZONE.showcase, folder)
	pad:SetAttribute("PlazaZone", zone.id)
	local back = spot(c, zone.angle, zone.dist + zone.r - 2, top)
	local board = part({
		Name = "ShowcaseBoard",
		Size = Vector3.new(16, 10, 1),
		CFrame = facing(back + Vector3.new(0, 7, 0), c),
		Color = Color3.fromRGB(255, 250, 235),
	}, folder)
	CollectionService:AddTag(board, "IslandShowcase")
	label(NAMES.Showcase, board)
	part({
		Name = "Podium",
		Size = Vector3.new(6, 2, 6),
		CFrame = CFrame.new(at + Vector3.new(0, 1.6, 0)),
		Color = WOOD,
	}, folder)
end

local function buildGift(zone: any, c: Vector3, top: number, folder: Instance)
	local at = spot(c, zone.angle, zone.dist, top)
	local art = fromArt({ "GiftPost" }, "Post", facing(at, c), folder)
	if art then
		CollectionService:AddTag(art, "GiftPost")
		label(NAMES.GiftPost, art)
		return
	end
	local pad = disc("GiftPad", at.X, at.Z, top + 0.4, zone.r, 0.4, ZONE.gift, folder)
	pad:SetAttribute("PlazaZone", zone.id)
	local post = part({
		Name = "GiftPost",
		Size = Vector3.new(1.2, 7, 1.2),
		CFrame = CFrame.new(at + Vector3.new(0, 3.5, 0)),
		Color = WOOD,
	}, folder)
	CollectionService:AddTag(post, "GiftPost")
	label(NAMES.GiftPost, post)
	part({
		Name = "GiftBox",
		Size = Vector3.new(3, 3, 3),
		CFrame = CFrame.new(at + Vector3.new(0, 8.5, 0)),
		Color = Color3.fromRGB(255, 140, 170),
	}, folder)
end

local function buildMarket(zone: any, c: Vector3, top: number, folder: Instance)
	local stalls = cfg.Plaza.stalls
	local step = zone.span / #stalls
	for i, shop in stalls do
		local angle = zone.angle - zone.span / 2 + step * (i - 0.5)
		local at = spot(c, angle, zone.dist, top)
		local art = fromArt({ "Stall_" .. shop, "Stall" }, "Counter", facing(at, c), folder)
		local counter = art
			or part({
				Name = "Stall_" .. shop,
				Size = Vector3.new(8, 3, 4),
				CFrame = facing(at + Vector3.new(0, 1.5, 0), c),
				Color = ZONE.market,
			}, folder)
		counter:SetAttribute("Shop", shop)
		counter:SetAttribute("PlazaZone", zone.id)
		CollectionService:AddTag(counter, "ShopStall")
		if i == 1 then
			label(NAMES.Market, counter)
		end
		if art then
			continue
		end
		local roof = facing(at + Vector3.new(0, 8, 0), c) * CFrame.new(0, 0, 1)
		part({ Name = "Roof", Size = Vector3.new(9, 0.8, 6), CFrame = roof, Color = WOOD }, folder)
		for _, side in { -3.8, 3.8 } do
			local pole = facing(at, c) * CFrame.new(side, 4.3, 1.5)
			part({ Name = "Pole", Size = Vector3.new(0.6, 7.6, 0.6), CFrame = pole, Color = WOOD }, folder)
		end
	end
end

-- Jelly pads (BounceController's D30 jelly: each bounce is aimed at the next
-- pad, so a child climbs without steering) up to a high deck. Hop off the
-- deck to come back down: falls never hurt.
local function buildCourse(zone: any, c: Vector3, top: number, folder: Instance)
	local plaza = cfg.Plaza
	local pads = plaza.coursePads
	local step = zone.span / (#pads + 1)
	local deckAt = spot(c, zone.angle + zone.span / 2 - step / 2, zone.dist, top)
	local deckTop = top + plaza.deckHeight
	local tops: { Vector3 } = {}
	for i, height in pads do
		tops[i] = spot(c, zone.angle - zone.span / 2 + step * (i - 0.5), zone.dist, top + height)
	end
	local first: Part? = nil
	for i, padTop in tops do
		local art = fromArt({ "JellyPad" }, "Pad", facing(padTop, c), folder)
		local pad = art
			or part({
				Name = "JellyPad" .. i,
				Size = Vector3.new(7, 1.6, 7),
				CFrame = facing(padTop - Vector3.new(0, 0.8, 0), c),
				Color = ZONE.course,
				Transparency = 0.12,
			}, folder)
		local target = tops[i + 1] or Vector3.new(deckAt.X, deckTop, deckAt.Z)
		local rise = math.max(target.Y - padTop.Y, 0) + plaza.courseApex
		pad:SetAttribute("PlazaZone", zone.id)
		pad:SetAttribute("Jelly", true)
		pad:SetAttribute("Note", i)
		pad:SetAttribute("Aim", target)
		pad:SetAttribute("Rise", rise)
		pad:SetAttribute("BounceHeight", math.min(rise, cfg.BounceMaxHeight))
		CollectionService:AddTag(pad, "Bounce")
		local stem = padTop.Y - 1.6 - top
		if stem > 0.2 and not art then
			part({
				Name = "Stem",
				Size = Vector3.new(1.4, stem, 1.4),
				CFrame = CFrame.new(padTop.X, top + stem / 2, padTop.Z),
				Color = WOOD,
				CanCollide = false,
			}, folder)
		end
		first = first or pad
	end
	local deckArt =
		fromArt({ "CourseDeck" }, "Deck", facing(Vector3.new(deckAt.X, deckTop, deckAt.Z), c), folder)
	local deck = deckArt or disc("CourseDeck", deckAt.X, deckAt.Z, deckTop, 7, 1.5, ZONE.course, folder)
	deck:SetAttribute("PlazaZone", zone.id)
	CollectionService:AddTag(deck, "CourseDeck")
	if first then
		label(NAMES.Course, first)
	end
	if deckArt then
		return
	end
	part({
		Name = "DeckStem",
		Size = Vector3.new(2, plaza.deckHeight - 1.5, 2),
		CFrame = CFrame.new(deckAt.X, top + (plaza.deckHeight - 1.5) / 2, deckAt.Z),
		Color = WOOD,
		CanCollide = false,
	}, folder)
end

local BUILDERS = {
	stage = buildStage,
	showcase = buildShowcase,
	gift = buildGift,
	market = buildMarket,
	course = buildCourse,
}

-- Builds the grown plaza round the old one. `centre` is the plaza centre,
-- `top` the height of its walkable top. Returns the PlazaZones folder.
-- `oldRadius`: the old plaza's own radius; when Codex's World/Shared already
-- reaches the grown size, no ground is added.
function PlazaBuilder.build(world: Instance, centre: Vector3, top: number, oldRadius: number): Folder?
	local plaza = cfg.Plaza
	if not plaza then
		return nil
	end
	for _, problem in Worlds.plazaProblems(plaza) do
		warn("[PlazaBuilder] " .. problem)
	end
	local old = world:FindFirstChild("PlazaZones")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "PlazaZones"
	if oldRadius < plaza.radius - 1 then
		local groundAt = CFrame.new(centre.X, top, centre.Z)
		if not fromArt({ "Ground" }, "", groundAt, folder) then
			local ground = Instance.new("Model")
			ground.Name = "Ground"
			-- a hair under the old top, so the old plaza's own grass still shows
			disc("Grass", centre.X, centre.Z, top - 0.05, plaza.radius, 3, GRASS, ground)
			disc("Lip", centre.X, centre.Z, top - 2.6, plaza.radius + 1.2, 2.2, LIP, ground)
			disc("RockUpper", centre.X, centre.Z, top - 3.6, plaza.radius - 6, 8, ROCK, ground)
			disc("RockLower", centre.X, centre.Z, top - 11.4, plaza.radius - 26, 10, ROCK, ground)
			ground.Parent = folder
		end
	end
	for _, zone in plaza.zones do
		local build = BUILDERS[zone.kind]
		if build then
			local zoneFolder = Instance.new("Folder")
			zoneFolder.Name = zone.id
			build(zone, centre, top, zoneFolder)
			zoneFolder.Parent = folder
		else
			warn("[PlazaBuilder] no stand-in for zone kind " .. tostring(zone.kind))
		end
	end
	folder.Parent = world
	return folder
end

return PlazaBuilder

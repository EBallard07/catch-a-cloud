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
local PlazaConfig = require(Shared.Config:WaitForChild("PlazaConfig"))
local SceneryConfig = require(Shared.Config:WaitForChild("SceneryConfig"))
local Scenery = require(Shared:WaitForChild("Scenery"))
local SceneryBuilder = require(script.Parent:WaitForChild("SceneryBuilder"))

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
	field = Color3.fromRGB(170, 238, 150),
	obby = Color3.fromRGB(255, 255, 255),
	dash = Color3.fromRGB(255, 220, 120),
	toss = Color3.fromRGB(190, 230, 255),
	puddle = Color3.fromRGB(150, 205, 255),
}
local RAINBOW = {
	Color3.fromRGB(255, 120, 120),
	Color3.fromRGB(255, 190, 110),
	Color3.fromRGB(255, 240, 120),
	Color3.fromRGB(140, 230, 140),
	Color3.fromRGB(120, 190, 255),
	Color3.fromRGB(190, 150, 255),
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
	Boutique = "Sky Boutique",
	Course = "Bounce Course",
	CatchField = "Catch Field",
	Obby = "Sky Obby",
	Dash = "Sunbeam Dash",
	Toss = "Fluff Toss",
	Puddle = "Puddle Hop",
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
		if shop == "Boutique" then
			-- D54: opens the Inventory's Boutique tab (BoutiqueUI), not the Sky Shop
			CollectionService:AddTag(counter, "BoutiqueStall")
			label(NAMES.Boutique, counter)
		else
			CollectionService:AddTag(counter, "ShopStall")
		end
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

-- D42 Catch Field: a wide meadow where extra clouds roam (CloudService reads
-- the FieldCentre part), with a little pond.
local function buildField(zone: any, c: Vector3, top: number, folder: Instance)
	local at = spot(c, zone.angle, zone.dist, top)
	local meadow = disc("FieldCentre", at.X, at.Z, top - 0.03, zone.r, 0.6, ZONE.field, folder)
	meadow.CanCollide = false
	meadow:SetAttribute("FieldRadius", zone.r)
	meadow:SetAttribute("PlazaZone", zone.id)
	local pondAt = spot(c, zone.angle + 5, zone.dist + 30, top)
	local pond = disc("Pond", pondAt.X, pondAt.Z, top + 0.05, 9, 0.4, Color3.fromRGB(120, 200, 255), folder)
	pond.Material = Enum.Material.Glass
	pond.Transparency = 0.25
	pond.CanCollide = false
	local post = part({
		Name = "FieldSign",
		Size = Vector3.new(1, 6, 1),
		CFrame = facing(spot(c, zone.angle, zone.dist - zone.r + 4, top + 3), c),
		Color = WOOD,
	}, folder)
	label(NAMES[zone.id] or zone.id, post)
end

-- D42 obby, made harder after the 2026-12-17 phone playtest ("the obby is too
-- easy"): small pillars that wander side to side up to checkpoint 1, a thin
-- beam and shrinking pads up to checkpoint 2, another thin beam and a climb of
-- tiny pads to the top deck (checkpoint 3), then the rainbow slide down to the
-- finish. No jelly pads aim the jumps any more. Invisible nets under the
-- course send a fallen player back to their last checkpoint (PlazaService).
-- Each `{ x, y, side }`: studs along the course, top height, studs sideways.
local OBBY_PILLARS =
	{ { -57, 2.5, 0 }, { -50, 4.5, 2.5 }, { -43, 6.5, -2.5 }, { -36, 8.5, 1.5 }, { -29.5, 10.5, -1 } }
local OBBY_MIDDLE = { { -5, 14.5, 2 }, { 0.5, 17, -2 }, { 5.5, 19.5, 1 } }
local OBBY_CLIMB = { { 27.5, 22.5, 2 }, { 33, 25, -2 }, { 38.5, 27.5, 1 } }

local function buildObby(zone: any, c: Vector3, top: number, folder: Instance)
	local mid = spot(c, zone.angle, zone.dist, top)
	local inward = (Vector3.new(c.X, top, c.Z) - mid).Unit
	local along = Vector3.new(-inward.Z, 0, inward.X)
	local function at(x: number, y: number, side: number?): Vector3
		return mid + along * x + inward * (side or 0) + Vector3.new(0, y, 0)
	end
	local function block(
		name: string,
		x: number,
		y: number,
		size: Vector3,
		color: Color3,
		side: number?
	): Part
		local centre = at(x, y - size.Y / 2, side)
		local p = part({
			Name = name,
			Size = size,
			CFrame = CFrame.lookAt(centre, centre + along),
			Color = color,
		}, folder)
		p:SetAttribute("PlazaZone", zone.id)
		return p
	end
	local start = block("ObbyStart", -64, 0.4, Vector3.new(8, 0.4, 8), RAINBOW[5])
	label(NAMES[zone.id] or zone.id, start)
	for i, s in OBBY_PILLARS do
		block("Pillar" .. i, s[1], s[2], Vector3.new(3, 1.2, 3), RAINBOW[(i % #RAINBOW) + 1], s[3])
	end
	local cp1 = block("Checkpoint1", -22, 12, Vector3.new(7, 1.2, 7), RAINBOW[3])
	cp1:SetAttribute("Checkpoint", 1)
	block("Beam1", -13, 12, Vector3.new(1.2, 1, 8), ZONE.obby)
	for i, s in OBBY_MIDDLE do
		block("Pad" .. i, s[1], s[2], Vector3.new(2.6, 1.2, 2.6), ZONE.course, s[3])
	end
	local cp2 = block("Checkpoint2", 12, 20, Vector3.new(7, 1.2, 7), RAINBOW[4])
	cp2:SetAttribute("Checkpoint", 2)
	block("Beam2", 20, 20, Vector3.new(1, 1, 8), ZONE.obby)
	for i, s in OBBY_CLIMB do
		block("Climb" .. i, s[1], s[2], Vector3.new(2.2, 1.2, 2.2), RAINBOW[6], s[3])
	end
	local deck = block("ObbyDeck", 46, 30, Vector3.new(8, 1.2, 8), RAINBOW[1])
	deck:SetAttribute("Checkpoint", 3)
	-- the rainbow slide: one long wedge per colour, side by side
	local slideFrom, slideTo = at(50.5, 29.4), at(70, 0.2)
	local run = slideTo - slideFrom
	for i, colour in RAINBOW do
		local offset = Vector3.new(0, 0, 0) + inward * ((i - 3.5) * 1.1)
		local midPoint = slideFrom + run / 2 + offset
		local w = Instance.new("WedgePart")
		w.Name = "Slide" .. i
		w.Anchored = true
		w.Size = Vector3.new(1.1, 0.6, run.Magnitude)
		w.CFrame = CFrame.lookAt(midPoint, midPoint + run)
		w.Color = colour
		w.Material = Enum.Material.SmoothPlastic
		w.Parent = folder
	end
	local finish = block("ObbyFinish", 74, 0.4, Vector3.new(8, 0.4, 8), RAINBOW[2])
	finish:SetAttribute("Finish", true)
	-- nets under the course, from the first pillar to the slide
	for i, span in { { -60, -25 }, { -25, 8.5 }, { 8.5, 50 } } do
		local x = (span[1] + span[2]) / 2
		local net = block("ObbyNet" .. i, x, 1.2, Vector3.new(16, 1, span[2] - span[1]), ZONE.obby)
		net.Transparency = 1
		net.CanCollide = false
		net:SetAttribute("ObbyNet", true)
	end
end

-- D42 Sunbeam Dash: a loop of sun orbs round the zone, and a start pad.
local function buildDash(zone: any, c: Vector3, top: number, folder: Instance)
	local at = spot(c, zone.angle, zone.dist, top)
	local n = PlazaConfig.Dash.orbs
	local ring = zone.r - 6
	for i = 1, n do
		local a = (i - 1) / n * math.pi * 2
		local p = at + Vector3.new(math.cos(a) * ring, 0, math.sin(a) * ring)
		part({
			Name = "Track",
			Size = Vector3.new(9, 0.3, 2 * math.pi * ring / n + 0.5),
			CFrame = CFrame.lookAt(p + Vector3.new(0, 0.1, 0), p + Vector3.new(-math.sin(a), 0, math.cos(a))),
			Color = ZONE.dash,
			CanCollide = false,
		}, folder)
		local orb = part({
			Name = "DashOrb",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 2.4,
			CFrame = CFrame.new(p + Vector3.new(0, 3, 0)),
			Color = Color3.fromRGB(255, 214, 90),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
		}, folder)
		orb:SetAttribute("OrbId", i)
	end
	local pad = part({
		Name = "DashStart",
		Size = Vector3.new(7, 0.4, 7),
		CFrame = facing(at + Vector3.new(0, 0.2, 0), c),
		Color = RAINBOW[2],
	}, folder)
	pad:SetAttribute("PlazaZone", zone.id)
	label(NAMES[zone.id] or zone.id, pad)
	-- dressing (2026-12-17 phone playtest: "too bare and plain")
	local dc = SceneryConfig.Dash
	local trim = Instance.new("Folder")
	trim.Name = "DashTrim"
	-- a sun arch over the start pad
	local arch = facing(at, c)
	for _, side in { -5, 5 } do
		part({
			Name = "ArchPost",
			Size = Vector3.new(1, 10, 1),
			CFrame = arch * CFrame.new(side, 5, 0),
			Color = WOOD,
		}, trim)
	end
	part({
		Name = "ArchBar",
		Size = Vector3.new(11, 1, 1),
		CFrame = arch * CFrame.new(0, 10.5, 0),
		Color = ZONE.dash,
	}, trim)
	local sunAt = arch * CFrame.new(0, 14, 0)
	part({
		Name = "ArchSun",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 4.5,
		CFrame = sunAt,
		Color = Color3.fromRGB(255, 214, 90),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
	}, trim)
	for i = 0, 7 do
		part({
			Name = "ArchRay",
			Size = Vector3.new(0.5, 1.6, 0.5),
			CFrame = sunAt * CFrame.Angles(0, 0, i * math.pi / 4) * CFrame.new(0, 3.3, 0),
			Color = Color3.fromRGB(255, 236, 150),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
		}, trim)
	end
	-- rainbow flags round the outside of the track, between the orbs
	local flagRing = ring + 6
	for i = 1, dc.flags do
		local a = (i - 0.5) / dc.flags * math.pi * 2
		local foot = at + Vector3.new(math.cos(a) * flagRing, 0, math.sin(a) * flagRing)
		local pole = CFrame.lookAt(foot, Vector3.new(at.X, foot.Y, at.Z))
		part({
			Name = "FlagPole",
			Size = Vector3.new(0.4, 9, 0.4),
			CFrame = pole * CFrame.new(0, 4.5, 0),
			Color = Color3.new(1, 1, 1),
		}, trim)
		part({
			Name = "Flag",
			Size = Vector3.new(2.6, 1.8, 0.2),
			CFrame = pole * CFrame.new(1.5, 7.9, 0),
			Color = RAINBOW[(i - 1) % #RAINBOW + 1],
			CanCollide = false,
			CastShadow = false,
		}, trim)
	end
	-- low flowers inside the loop, clear of the start pad
	local land = { { x = at.X, z = at.Z, r = ring - 4.5 - 1 } }
	local keepOut = { { x = at.X, z = at.Z, r = dc.startClear } }
	local params = SceneryBuilder.params(land, keepOut, {}, dc.clusters, dc.props, nil)
	params.themes = { DashMeadow = dc.theme }
	params.clusterRadius = dc.clusterRadius
	local props = Scenery.scatter(params, SceneryBuilder.source(7070))
	SceneryBuilder.props(props, top, trim, dc.maxParts)
	trim.Parent = folder
end

-- D42 Fluff Toss: a stand and a target ring that swings side to side (each
-- client moves its own copy from the server clock; the server judges hits).
local function buildToss(zone: any, c: Vector3, top: number, folder: Instance)
	local at = spot(c, zone.angle, zone.dist, top)
	local inward = (Vector3.new(c.X, top, c.Z) - at).Unit
	local stand = part({
		Name = "TossStand",
		Size = Vector3.new(6, 1, 6),
		CFrame = CFrame.lookAt(at + inward * 8 + Vector3.new(0, 0.5, 0), at + Vector3.new(0, 0.5, 0)),
		Color = ZONE.toss,
	}, folder)
	stand:SetAttribute("PlazaZone", zone.id)
	label(NAMES[zone.id] or zone.id, stand)
	local ringAt = at - inward * 8 + Vector3.new(0, 6, 0)
	local ringPart = part({
		Name = "TossRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 6, 6),
		CFrame = CFrame.lookAt(ringAt, ringAt + inward) * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(255, 160, 210),
		Material = Enum.Material.Neon,
		Transparency = 0.35,
		CanCollide = false,
	}, folder)
	ringPart:SetAttribute("Swing", 10) -- studs either side
	ringPart:SetAttribute("Home", ringAt)
	ringPart:SetAttribute("Across", Vector3.new(-inward.Z, 0, inward.X))
end

-- D42 Puddle Hop: a raised grid of tiles; puddles pop under players in a round.
local function buildPuddle(zone: any, c: Vector3, top: number, folder: Instance)
	local at = spot(c, zone.angle, zone.dist, top)
	local g, size = PlazaConfig.Puddle.grid, PlazaConfig.Puddle.tile
	local raise = 4
	for i = 1, g do
		for j = 1, g do
			local x = (i - (g + 1) / 2) * size
			local z = (j - (g + 1) / 2) * size
			local tile = part({
				Name = "PuddleTile",
				Size = Vector3.new(size - 0.3, 1, size - 0.3),
				CFrame = CFrame.new(at + Vector3.new(x, raise - 0.5, z)),
				Color = if (i + j) % 2 == 0 then ZONE.puddle else Color3.fromRGB(200, 230, 255),
			}, folder)
			tile:SetAttribute("Tile", (i - 1) * g + j)
		end
	end
	local stairs = part({
		Name = "PuddleSteps",
		Size = Vector3.new(6, raise, 4),
		CFrame = CFrame.new(at + Vector3.new(0, raise / 2, -(g * size) / 2 - 2)),
		Color = WOOD,
	}, folder)
	stairs:SetAttribute("PlazaZone", zone.id)
	local centre = part({
		Name = "PuddleCentre",
		Size = Vector3.one,
		CFrame = CFrame.new(at + Vector3.new(0, raise, 0)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	}, folder)
	centre:SetAttribute("Half", g * size / 2)
	label(NAMES[zone.id] or zone.id, centre)
end

-- How far a part reaches above its centre, in world space. A disc stands on
-- its side (its height is Size.X), so Size.Y / 2 is not its top.
local function halfHeight(p: BasePart): number
	local cf, s = p.CFrame, p.Size / 2
	return math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
end

-- D42 Easter eggs: small props with a prompt; PlazaService pays the find.
-- "Rainbow" has no prop (four dancers on the stage find it). An `anchor` is
-- looked for in the plaza zones first, then the whole world (the old plaza's
-- beacon); a missing anchor falls back to the egg's angle spot, if it has one.
local function buildEggs(c: Vector3, top: number, folder: Instance, world: Instance)
	local eggs = Instance.new("Folder")
	eggs.Name = "Eggs"
	for _, egg in PlazaConfig.Eggs do
		local anchor = egg.anchor
			and (folder:FindFirstChild(egg.anchor, true) or world:FindFirstChild(egg.anchor, true))
		local p: Vector3? = nil
		if anchor and anchor:IsA("BasePart") then
			p = anchor.Position + Vector3.new(2.5, halfHeight(anchor), 2.5)
		elseif egg.zone then
			-- placed by its zone: `out` studs further from the centre, `side` degrees round
			for _, zone in cfg.Plaza.zones do
				if zone.id == egg.zone then
					p = spot(c, zone.angle + (egg.side or 0), zone.dist + (egg.out or 0), top + (egg.y or 0))
				end
			end
		elseif egg.angle then
			p = spot(c, egg.angle, egg.dist, top + egg.y)
		end
		if p then
			local prop = part({
				Name = "Egg_" .. egg.id,
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(1.4, 1.8, 1.4),
				CFrame = CFrame.new(p + Vector3.new(0, 0.9, 0)),
				Color = Color3.fromHSV((#egg.id * 0.13) % 1, 0.35, 1),
				CanCollide = false,
			}, eggs)
			prop:SetAttribute("EggId", egg.id)
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "EggPrompt"
			prompt.ActionText = "Look closer"
			prompt.ObjectText = ""
			prompt.HoldDuration = 0.4
			prompt.MaxActivationDistance = egg.range or PlazaConfig.EggRange
			prompt.RequiresLineOfSight = false
			prompt.Parent = prop
		end
	end
	eggs.Parent = folder
end

local function flatYaw(v: Vector3): number
	return math.atan2(v.X, v.Z)
end

-- D42: the Sky World gates move out to the tips of the plaza's lobes, each
-- facing the middle. Runtime only; the place keeps their old spots.
local function spreadGates(world: Instance, c: Vector3)
	local plaza = cfg.Plaza
	local portals = world:FindFirstChild("Portals")
	if not (portals and plaza.gates) then
		return
	end
	for id in plaza.gates do
		local model = portals:FindFirstChild(id)
		local gate = model and model:FindFirstChild("Gate")
		local angle, dist = Worlds.gateSpot(plaza, id)
		if model and model:IsA("Model") and gate and gate:IsA("BasePart") and angle and dist then
			local x, z = Worlds.zoneCentre({ angle = angle, dist = dist })
			local pivot = model:GetPivot()
			local at = Vector3.new(c.X + x, pivot.Y, c.Z + z)
			local from = flatYaw(gate.CFrame.LookVector)
			local want = flatYaw(Vector3.new(c.X, at.Y, c.Z) - at)
			model:PivotTo(CFrame.new(at) * CFrame.Angles(0, from - want, 0) * pivot.Rotation)
		end
	end
end

-- Scenery round the Plaza's districts (Emile, 2026-12-14: "The islands
-- shouldn't be bare and empty"): themed clusters on the open grass of the
-- core's outer ring and each lobe, clear of every zone, Easter egg and the
-- walk out to each lobe. Into <PlazaZones>/Scenery.
local function buildScenery(c: Vector3, top: number, folder: Instance)
	local plaza = cfg.Plaza
	local sc = SceneryConfig.Plaza
	local land: { Scenery.Circle } = { { x = c.X, z = c.Z, r = plaza.radius } }
	local lanes: { Scenery.Lane } = {}
	for _, lobe in plaza.lobes or {} do
		local x, z = Worlds.zoneCentre(lobe)
		table.insert(land, { x = c.X + x, z = c.Z + z, r = lobe.r })
		local a = math.rad(lobe.angle)
		table.insert(lanes, {
			x = c.X,
			z = c.Z,
			dx = math.cos(a),
			dz = math.sin(a),
			from = 0,
			to = lobe.dist + lobe.r,
			half = sc.laneHalfWidth,
		})
	end
	local keepOut: { Scenery.Circle } = { { x = c.X, z = c.Z, r = sc.coreClear } }
	for _, zone in plaza.zones do
		local x, z = Worlds.zoneCentre(zone)
		table.insert(keepOut, { x = c.X + x, z = c.Z + z, r = zone.r + (zone.span or 0) / 2 + sc.zoneMargin })
	end
	local eggs = folder:FindFirstChild("Eggs")
	for _, egg in if eggs then eggs:GetChildren() else {} do
		if egg:IsA("BasePart") then
			table.insert(keepOut, { x = egg.Position.X, z = egg.Position.Z, r = 8 })
		end
	end
	local scenery = Instance.new("Folder")
	scenery.Name = "Scenery"
	local params = SceneryBuilder.params(land, keepOut, lanes, sc.clusters, sc.props, nil)
	local props = Scenery.scatter(params, SceneryBuilder.source(4242))
	SceneryBuilder.props(props, top, scenery, sc.maxParts)
	scenery.Parent = folder
end

local BUILDERS = {
	stage = buildStage,
	showcase = buildShowcase,
	gift = buildGift,
	market = buildMarket,
	course = buildCourse,
	field = buildField,
	obby = buildObby,
	dash = buildDash,
	toss = buildToss,
	puddle = buildPuddle,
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
			-- the flower's lobes, each a district joined to the core
			for _, lobe in plaza.lobes or {} do
				local x, z = Worlds.zoneCentre(lobe)
				local lx, lz = centre.X + x, centre.Z + z
				disc(lobe.id, lx, lz, top - 0.07, lobe.r, 3, GRASS, ground)
				disc(lobe.id .. "Lip", lx, lz, top - 2.62, lobe.r + 1.2, 2.2, LIP, ground)
				disc(lobe.id .. "RockUpper", lx, lz, top - 3.62, lobe.r - 6, 8, ROCK, ground)
				disc(lobe.id .. "RockLower", lx, lz, top - 11.42, lobe.r - 26, 10, ROCK, ground)
			end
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
	buildEggs(centre, top, folder, world)
	buildScenery(centre, top, folder)
	spreadGates(world, centre)
	folder.Parent = world
	return folder
end

return PlazaBuilder

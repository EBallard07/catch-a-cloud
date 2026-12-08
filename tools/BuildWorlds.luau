--!nocheck
-- Builds the Sky Worlds (D25; D26 six big worlds, PLAN.md section 21) in
-- Studio's Edit mode: each world under Workspace/World/Worlds/<id>, its hub
-- portal under Workspace/World/Portals/<id>, and its cloud templates on the
-- Workspace/Templates shelf. Run it through the Studio MCP or paste it into
-- the command bar, with `rojo serve` running: it reads WorldConfig (slots,
-- accents, reach) from ReplicatedStorage. Running it again replaces only the
-- worlds it builds. Everything is plain Parts with built-in materials: no
-- uploads.
--
-- A world is a THEMES entry below (palette, decor recipes and counts). The
-- shape is shared: a main island of radius 110, two small islands joined by
-- cloud bridges, a third small island up high reached by a bounce cloud, a
-- spawn and a portal home on the side facing the hub. Every part stays within
-- WorldConfig.Reach of the centre and under WorldConfig.MaxWorldParts (the
-- asset contract checks both).
--
-- Set ONLY to a list of world ids to rebuild just those (nil builds every
-- world that has a theme).

local ONLY = nil

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Studio caches require() in Edit mode, so read a fresh copy of each module
-- (Rojo may have changed it since the last run)
local function fresh(module)
	return require(module:Clone())
end

local WorldConfig = fresh(ReplicatedStorage.Shared.Config.WorldConfig)
local Worlds = fresh(ReplicatedStorage.Shared.Worlds)
local CloudTypes = fresh(ReplicatedStorage.Shared.Config.CloudTypes)

local World = Workspace:FindFirstChild("World")
local Templates = Workspace:FindFirstChild("Templates")
assert(World, "Workspace/World is missing")
assert(
	Templates and Templates:FindFirstChild("Clouds"),
	"Workspace/Templates/Clouds is missing (run in Edit mode)"
)

local GROUND_Y = WorldConfig.GroundY
local MAIN_R = 110
-- small islands, by angle from the direction away from the hub (degrees)
local ISLES = {
	{ angle = 100, dist = 192, r = 38, lift = 0 },
	{ angle = -100, dist = 195, r = 36, lift = 0 },
	{ angle = 0, dist = 145, r = 35, lift = 30 }, -- up high: reached by the bounce cloud
}
local BOUNCE_R = 100 -- the bounce cloud's distance out, under the high island's near edge
local BOUNCE_HEIGHT = 44 -- studs (WorldConfig.BounceMaxHeight caps it)
local SPAWN_R, HOME_R = 70, 92 -- on the hub side

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function folderIn(parent, name, class)
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new(class or "Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end

local function part(parent, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		p[k] = v
	end
	p.Parent = parent
	return p
end

-- vertical cylinder: height h, diameter d, centred at pos
local function disc(parent, name, pos, h, d, color, material)
	return part(parent, {
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(h, d, d),
		CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

local function ball(parent, name, pos, d, color, material)
	return part(parent, {
		Name = name,
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * d,
		CFrame = CFrame.new(pos),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

local function block(parent, name, cf, size, color, material)
	return part(parent, {
		Name = name,
		Size = size,
		CFrame = cf,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- an ellipsoid: a block drawn as a stretched sphere (a Ball part is always
-- round, whatever its Size)
local function blob(parent, name, cf, size, color, material)
	local p = block(parent, name, cf, size, color, material)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function deco(p)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	return p
end

local function light(parent, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = parent
	return l
end

-- one unit vector in the ground plane at `deg` degrees from `forward`
local function turned(forward, deg)
	return (CFrame.Angles(0, -math.rad(deg), 0) * forward).Unit
end

local RAINBOW = {
	rgb(255, 120, 130),
	rgb(255, 180, 100),
	rgb(255, 232, 120),
	rgb(140, 220, 140),
	rgb(120, 180, 255),
	rgb(190, 150, 255),
}

-- A rainbow arch with a glowing Gate, standing at `pos` (on the ground) and
-- facing `facing` (players walk through along it).
local function portal(parent, name, pos, facing, gateColor)
	local model = Instance.new("Model")
	model.Name = name
	local base = CFrame.lookAt(pos, pos + facing)
	local legH, n = 9, 7
	for i, colour in RAINBOW do
		local r = 6.2 - (i - 1) * 0.42
		local t = 0.42
		for _, side in { -1, 1 } do
			block(
				model,
				"Leg",
				base * CFrame.new(side * r, legH / 2, 0),
				Vector3.new(t, legH, 1.2),
				colour,
				Enum.Material.Neon
			)
		end
		local chord = 2 * r * math.sin(math.pi / (2 * n)) * 1.15
		for k = 0, n - 1 do
			local a = math.pi * (k + 0.5) / n
			local cf = base * CFrame.new(math.cos(a) * r, legH + math.sin(a) * r, 0) * CFrame.Angles(0, 0, a)
			block(model, "Arc", cf, Vector3.new(t, chord, 1.2), colour, Enum.Material.Neon)
		end
	end
	local gate = block(
		model,
		"Gate",
		base * CFrame.new(0, 5.5, 0),
		Vector3.new(7, 11, 0.4), -- fits inside the innermost band
		gateColor,
		Enum.Material.Neon
	)
	gate.Transparency = 0.55
	deco(gate)
	gate.CastShadow = false
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(gateColor)
	sparkle.LightEmission = 0.7
	sparkle.Rate = 6
	sparkle.Lifetime = NumberRange.new(1, 1.6)
	sparkle.Speed = NumberRange.new(0.5, 1.5)
	sparkle.Size = NumberSequence.new(0.5, 0)
	sparkle.Parent = gate
	local pad = disc(model, "Pad", pos + Vector3.new(0, 0.1, 0), 0.2, 14, rgb(255, 250, 240))
	pad.CanCollide = false
	model.PrimaryPart = pad
	model.Parent = parent
	return model
end

-- An island body: a flat top, a rim and layers tapering underneath. The top
-- is the PrimaryPart and the pivot is its top-surface centre.
local function islandBody(model, centre, radius, palette)
	local d = radius * 2
	local topPart = disc(model, "Top", centre - Vector3.new(0, 2, 0), 4, d, palette.top, palette.topMaterial)
	disc(model, "Rim", centre - Vector3.new(0, 2.4, 0), 3.4, d + 6, palette.rim) -- a band at the edge
	local layers = palette.layers
	for i, colour in layers do
		local ld = d * (1 - i / (#layers + 1.2))
		disc(model, "Layer" .. i, centre - Vector3.new(0, 4 + i * 5, 0), 6, ld, colour)
	end
	model.PrimaryPart = topPart
	topPart.PivotOffset = topPart.CFrame:Inverse() * CFrame.new(centre)
	return topPart
end

-- A cloud bridge from `a` to `b` (ground points): a gently arched deck of
-- soft slabs with puffy rails that stop little ones walking off.
local function bridge(parent, name, a, b, palette)
	local model = Instance.new("Model")
	model.Name = name
	local flat = (b - a) * Vector3.new(1, 0, 1)
	local length = flat.Magnitude
	local dir = flat.Unit
	local side = dir:Cross(Vector3.yAxis).Unit
	local segments = math.max(3, math.ceil(length / 9))
	local step = length / segments
	for i = 0, segments - 1 do
		local t0, t1 = i / segments, (i + 1) / segments
		local tm = (t0 + t1) / 2
		local rise = math.sin(tm * math.pi) * 2.2
		local mid = a + dir * (tm * length) + Vector3.new(0, rise - 0.75, 0)
		block(
			model,
			"Deck",
			CFrame.lookAt(mid, mid + dir),
			Vector3.new(12, 1.5, step + 0.6),
			palette.deck,
			Enum.Material.SmoothPlastic
		)
		for _, s in { -1, 1 } do
			local railAt = mid + side * s * 6.4 + Vector3.new(0, 1.6, 0)
			ball(model, "Rail", railAt, 3.4, palette.rail)
		end
		local under = mid - Vector3.new(0, 2.2, 0)
		deco(ball(model, "Puff", under, 6.5, palette.puff))
	end
	model.Parent = parent
	return model
end

-- A bounce cloud: a soft pad tagged "Bounce" and two puffs beside it.
local function bounceCloud(parent, at, palette)
	local model = Instance.new("Model")
	model.Name = "BounceCloud"
	local pad = disc(model, "Pad", at + Vector3.new(0, 0.8, 0), 1.6, 10, palette.bounce)
	pad:SetAttribute("BounceHeight", BOUNCE_HEIGHT)
	CollectionService:AddTag(pad, "Bounce")
	for k = 0, 3 do
		local a = k * math.pi / 2 + 0.4
		deco(
			ball(
				model,
				"Puff",
				at + Vector3.new(math.cos(a) * 5.2, 1.2, math.sin(a) * 5.2),
				3.6,
				palette.bounceRim
			)
		)
	end
	-- a soft arrow of sparkles pointing up
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(palette.bounceRim)
	sparkle.LightEmission = 0.6
	sparkle.Rate = 5
	sparkle.Lifetime = NumberRange.new(1, 1.5)
	sparkle.Speed = NumberRange.new(6, 9)
	sparkle.Size = NumberSequence.new(0.6, 0)
	sparkle.Parent = pad
	model.PrimaryPart = pad
	model.Parent = parent
	return model
end

-- Decor recipes ----------------------------------------------------------
-- Each takes (parent, ground point, rng, palette, index) and builds one prop.

local RECIPES = {}

-- Candy Sky
function RECIPES.lollipop(parent, at, rng, pal, i)
	local h = rng:NextNumber(9, 15)
	local m = Instance.new("Model")
	m.Name = "Lollipop"
	disc(m, "Stick", at + Vector3.new(0, h / 2, 0), h, 0.9, rgb(255, 252, 245))
	local face = CFrame.new(at + Vector3.new(0, h + 2.5, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
	local c1, c2 = pal.sweets[(i % #pal.sweets) + 1], rgb(255, 252, 245)
	for ring = 0, 3 do
		part(m, {
			Name = "Candy",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.9 + ring * 0.02, 6 - ring * 1.4, 6 - ring * 1.4),
			CFrame = face * CFrame.Angles(0, math.rad(90), 0) * CFrame.new(ring * 0.03, 0, 0),
			Color = if ring % 2 == 0 then c1 else c2,
		})
	end
	m.Parent = parent
end

function RECIPES.gumdrop(parent, at, rng, pal, i)
	local d = rng:NextNumber(2.5, 4.5)
	local g = ball(
		parent,
		"Gumdrop",
		at + Vector3.new(0, d * 0.3, 0),
		d,
		pal.sweets[(i % #pal.sweets) + 1],
		Enum.Material.Glass
	)
	g.Transparency = 0.15
end

function RECIPES.cupcake(parent, at, _rng, pal, i)
	local m = Instance.new("Model")
	m.Name = "Cupcake"
	disc(m, "Base", at + Vector3.new(0, 2, 0), 4, 8, rgb(240, 190, 140))
	ball(m, "Frosting", at + Vector3.new(0, 5, 0), 8.5, pal.sweets[(i % #pal.sweets) + 1])
	ball(m, "Cherry", at + Vector3.new(0, 9.5, 0), 1.8, rgb(230, 40, 70))
	m.Parent = parent
end

function RECIPES.candycane(parent, at, rng)
	local turn = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local m = Instance.new("Model")
	m.Name = "CandyCane"
	local red, white = rgb(240, 50, 70), Color3.new(1, 1, 1)
	for s = 0, 4 do
		disc(m, "Stripe", at + Vector3.new(0, 0.8 + s * 1.6, 0), 1.6, 1.1, if s % 2 == 0 then red else white)
	end
	for k = 1, 4 do
		local a = math.pi * k / 4
		local p = (CFrame.new(at) * turn * CFrame.new(1.1 - math.cos(a) * 1.1, 8 + math.sin(a) * 1.1, 0)).Position
		ball(m, "Hook", p, 1.15, if k % 2 == 0 then red else white)
	end
	m.Parent = parent
end

function RECIPES.sprinkle(parent, at, rng, pal)
	deco(
		block(
			parent,
			"Sprinkle",
			CFrame.new(at + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			Vector3.new(0.35, 0.3, 1.3),
			pal.sweets[rng:NextInteger(1, #pal.sweets)]
		)
	)
end

-- a big three-tier cake, the Candy Sky landmark
function RECIPES.cakeTower(parent, at, _rng, pal)
	local m = Instance.new("Model")
	m.Name = "CakeTower"
	local y = 0
	for tier, d in { 22, 16, 10 } do
		local h = 5 - tier * 0.6
		disc(m, "Tier", at + Vector3.new(0, y + h / 2, 0), h, d, pal.sweets[tier])
		disc(m, "Icing", at + Vector3.new(0, y + h + 0.3, 0), 0.6, d + 0.8, rgb(255, 252, 245))
		y += h + 0.6
	end
	ball(m, "Cherry", at + Vector3.new(0, y + 1.2, 0), 2.6, rgb(230, 40, 70))
	m.Parent = parent
end

-- Starry Night
function RECIPES.mushroom(parent, at, rng, pal, i, state)
	local h = rng:NextNumber(3, 7)
	local m = Instance.new("Model")
	m.Name = "Mushroom"
	disc(m, "Stem", at + Vector3.new(0, h / 2, 0), h, h * 0.35, rgb(235, 230, 255))
	local cap = ball(
		m,
		"Cap",
		at + Vector3.new(0, h, 0),
		h * 1.1,
		pal.glows[(i % #pal.glows) + 1],
		Enum.Material.Neon
	)
	cap.Size = Vector3.new(h * 1.3, h * 0.6, h * 1.3)
	if state.lights < 8 then
		light(cap, cap.Color, 14, 1.4)
		state.lights += 1
	end
	m.Parent = parent
end

function RECIPES.lantern(parent, at, _rng, _pal, _i, state)
	local m = Instance.new("Model")
	m.Name = "Lantern"
	disc(m, "Post", at + Vector3.new(0, 4, 0), 8, 0.6, rgb(60, 50, 80))
	local lamp = block(
		m,
		"Lamp",
		CFrame.new(at + Vector3.new(0, 8.8, 0)),
		Vector3.new(1.6, 2, 1.6),
		rgb(255, 220, 140),
		Enum.Material.Neon
	)
	block(m, "Roof", CFrame.new(at + Vector3.new(0, 10, 0)), Vector3.new(2.2, 0.4, 2.2), rgb(60, 50, 80))
	if state.lights < 14 then
		light(lamp, lamp.Color, 16, 1.6)
		state.lights += 1
	end
	m.Parent = parent
end

function RECIPES.crystals(parent, at, rng, pal, i)
	local m = Instance.new("Model")
	m.Name = "Crystals"
	for k = 1, 4 do
		local h = rng:NextNumber(2.5, 6)
		block(
			m,
			"Crystal",
			CFrame.new(at + Vector3.new(rng:NextNumber(-1.5, 1.5), h / 2, rng:NextNumber(-1.5, 1.5)))
				* CFrame.Angles(
					rng:NextNumber(-0.3, 0.3),
					rng:NextNumber(0, math.pi),
					rng:NextNumber(-0.3, 0.3)
				),
			Vector3.new(1, h, 1),
			pal.glows[((i + k) % #pal.glows) + 1],
			Enum.Material.Glass
		).Transparency =
			0.2
	end
	m.Parent = parent
end

function RECIPES.speck(parent, at, rng, pal)
	deco(
		ball(
			parent,
			"Speck",
			at + Vector3.new(0, 0.2, 0),
			0.5,
			pal.glows[rng:NextInteger(1, #pal.glows)],
			Enum.Material.Neon
		)
	)
end

-- a big crescent moon on a stand, the Starry Night landmark
function RECIPES.moon(parent, at, _rng, _pal, _i, state)
	local m = Instance.new("Model")
	m.Name = "Moon"
	local side = state.side
	local moonAt = at + Vector3.new(0, 18, 0)
	for k = 0, 10 do
		local a = math.rad(-110 + k * 22)
		local p = moonAt + side * (math.cos(a) * 10) + Vector3.yAxis * (math.sin(a) * 10)
		ball(m, "Moon", p, 5.5 - math.abs(k - 5) * 0.6, rgb(255, 240, 170), Enum.Material.Neon)
	end
	disc(m, "Stand", at + Vector3.new(0, 4, 0), 8, 1.2, rgb(60, 50, 80))
	m.Parent = parent
end

-- a telescope on a tripod pointing at the sky
function RECIPES.telescope(parent, at, rng)
	local m = Instance.new("Model")
	m.Name = "Telescope"
	local turn = CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	for k = 0, 2 do
		local a = k * math.pi * 2 / 3
		block(
			m,
			"Leg",
			turn
				* CFrame.new(math.cos(a) * 1.2, 2, math.sin(a) * 1.2)
				* CFrame.Angles(math.sin(a) * 0.3, 0, -math.cos(a) * 0.3),
			Vector3.new(0.3, 4.2, 0.3),
			rgb(120, 90, 70)
		)
	end
	part(m, {
		Name = "Tube",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(5, 1.1, 1.1),
		CFrame = turn * CFrame.new(0, 4.6, 0) * CFrame.Angles(0, 0, math.rad(35)),
		Color = rgb(200, 170, 90),
		Material = Enum.Material.Metal,
	})
	m.Parent = parent
end

-- Rainbow Falls
-- the landmark: a stone cliff with a glassy waterfall, a pool and a rainbow
function RECIPES.waterfall(parent, at, _rng, pal, _i, state)
	local m = Instance.new("Model")
	m.Name = "Waterfall"
	local face = CFrame.lookAt(at, at + state.toHub) -- the front faces the spawn side
	local stone = rgb(150, 160, 176)
	block(m, "Cliff", face * CFrame.new(0, 11, 6), Vector3.new(26, 22, 8), stone, Enum.Material.Slate)
	block(m, "CliffTop", face * CFrame.new(0, 22.5, 5), Vector3.new(30, 2, 11), pal.top, pal.topMaterial)
	for _, sx in { -1, 1 } do
		block(
			m,
			"CliffSide",
			face * CFrame.new(sx * 14, 7, 4) * CFrame.Angles(0, sx * 0.3, 0),
			Vector3.new(6, 14, 7),
			stone,
			Enum.Material.Slate
		)
	end
	local fall = deco(
		block(
			m,
			"Fall",
			face * CFrame.new(0, 11.5, 1.6),
			Vector3.new(10, 21, 0.8),
			rgb(170, 220, 255),
			Enum.Material.Glass
		)
	)
	fall.Transparency = 0.25
	local pool = deco(
		disc(
			m,
			"Pool",
			at + Vector3.new(0, 0.12, 0) + state.toHub * 5,
			0.2,
			18,
			rgb(150, 210, 255),
			Enum.Material.Glass
		)
	)
	pool.Transparency = 0.2
	for k = 0, 4 do
		local a = math.rad(-60 + k * 30)
		deco(
			ball(
				m,
				"Foam",
				(face * CFrame.new(math.sin(a) * 5, 0.6, -1 - math.cos(a) * 2)).Position,
				2.4,
				rgb(250, 252, 255)
			)
		)
	end
	local mist = Instance.new("ParticleEmitter")
	mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist.Color = ColorSequence.new(Color3.new(1, 1, 1))
	mist.Transparency = NumberSequence.new(0.7, 1)
	mist.Rate = 4
	mist.Lifetime = NumberRange.new(2, 3)
	mist.Speed = NumberRange.new(1, 2)
	mist.Size = NumberSequence.new(3, 7)
	mist.Parent = pool
	-- the rainbow over the pool
	for band, colour in RAINBOW do
		local r = 17 - band * 1.1
		local chord = 2 * r * math.sin(math.pi / 18) * 1.15
		for k = 0, 8 do
			local a = math.pi * (k + 0.5) / 9
			local cf = face * CFrame.new(math.cos(a) * r, math.sin(a) * r, -4) * CFrame.Angles(0, 0, a)
			deco(block(m, "Rainbow", cf, Vector3.new(1, chord, 0.6), colour, Enum.Material.Neon))
		end
	end
	m.Parent = parent
end

function RECIPES.fern(parent, at, rng, pal)
	local m = Instance.new("Model")
	m.Name = "Fern"
	local green = pal.greens[rng:NextInteger(1, #pal.greens)]
	local turn = rng:NextNumber(0, math.pi * 2)
	for k = 0, 4 do
		local a = turn + k * math.pi * 2 / 5
		local cf = CFrame.new(at)
			* CFrame.Angles(0, a, 0)
			* CFrame.new(0, 1.4, -1.6)
			* CFrame.Angles(math.rad(50), 0, 0)
		deco(block(m, "Leaf", cf, Vector3.new(0.9, 0.2, 4), green))
	end
	m.Parent = parent
end

function RECIPES.reeds(parent, at, rng, pal)
	local m = Instance.new("Model")
	m.Name = "Reeds"
	for _ = 1, 3 do
		local h = rng:NextNumber(4, 6.5)
		local p = at + Vector3.new(rng:NextNumber(-0.8, 0.8), 0, rng:NextNumber(-0.8, 0.8))
		deco(disc(m, "Reed", p + Vector3.new(0, h / 2, 0), h, 0.3, pal.greens[1]))
		deco(disc(m, "Tail", p + Vector3.new(0, h + 0.5, 0), 1.2, 0.6, rgb(150, 100, 70)))
	end
	m.Parent = parent
end

function RECIPES.mossRock(parent, at, rng)
	local d = rng:NextNumber(3, 6)
	local cf = CFrame.new(at + Vector3.new(0, d * 0.25, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
	blob(parent, "MossRock", cf, Vector3.new(d * 1.2, d * 0.7, d), rgb(130, 160, 130), Enum.Material.Slate)
end

function RECIPES.flower(parent, at, rng, pal, i)
	local h = rng:NextNumber(1.6, 3)
	local m = Instance.new("Model")
	m.Name = "Flower"
	deco(disc(m, "Stem", at + Vector3.new(0, h / 2, 0), h, 0.25, pal.greens[1]))
	deco(ball(m, "Bloom", at + Vector3.new(0, h + 0.4, 0), 1.2, pal.blooms[(i % #pal.blooms) + 1]))
	m.Parent = parent
end

-- a shallow pool with two lily pads (Rainbow Falls) or a rock pool (Bubble Bay)
function RECIPES.pond(parent, at, rng, pal)
	local m = Instance.new("Model")
	m.Name = "Pond"
	local d = rng:NextNumber(9, 13)
	local water =
		deco(disc(m, "Water", at + Vector3.new(0, 0.1, 0), 0.2, d, rgb(150, 210, 255), Enum.Material.Glass))
	water.Transparency = 0.2
	for _ = 1, 2 do
		local a = rng:NextNumber(0, math.pi * 2)
		local padAt = at + Vector3.new(math.cos(a) * d * 0.25, 0.25, math.sin(a) * d * 0.25)
		deco(disc(m, "Lily", padAt, 0.15, 2.2, pal.greens[#pal.greens]))
	end
	m.Parent = parent
end

function RECIPES.petal(parent, at, rng, pal)
	local cf = CFrame.new(at + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
	deco(block(parent, "Petal", cf, Vector3.new(0.6, 0.2, 0.6), pal.blooms[rng:NextInteger(1, #pal.blooms)]))
end

-- Snowglobe Hills
-- the landmark: a giant snowglobe players can walk into, with a house and a tree inside
function RECIPES.snowglobe(parent, at, _rng, pal, _i, state)
	local m = Instance.new("Model")
	m.Name = "Snowglobe"
	disc(m, "Base", at + Vector3.new(0, 1.5, 0), 3, 34, rgb(150, 100, 70), Enum.Material.Wood)
	disc(m, "Band", at + Vector3.new(0, 3.2, 0), 0.6, 35, rgb(255, 210, 90), Enum.Material.Metal)
	local dome =
		deco(ball(m, "Dome", at + Vector3.new(0, 14, 0), 30, rgb(220, 240, 255), Enum.Material.Glass))
	dome.Transparency = 0.7
	dome.CastShadow = false
	local face = CFrame.lookAt(at, at + state.toHub)
	block(m, "House", face * CFrame.new(5, 6.5, 3), Vector3.new(7, 6, 6), rgb(230, 90, 90))
	block(
		m,
		"Roof",
		face * CFrame.new(5, 9.8, 3) * CFrame.Angles(0, 0, math.rad(45)),
		Vector3.new(5.4, 5.4, 6.6),
		pal.top,
		pal.topMaterial
	)
	block(m, "Door", face * CFrame.new(5, 5, -0.05), Vector3.new(1.8, 3.2, 0.2), rgb(120, 80, 60))
	local treeAt = (face * CFrame.new(-6, 3.5, 2)).Position
	disc(m, "Trunk", treeAt + Vector3.new(0, 1.5, 0), 3, 1.4, rgb(120, 80, 60))
	for tier = 1, 3 do
		disc(m, "Pine", treeAt + Vector3.new(0, 2 + tier * 2.6, 0), 2.6, 9 - tier * 2.2, rgb(60, 140, 90))
	end
	ball(m, "Star", treeAt + Vector3.new(0, 11.4, 0), 1.4, rgb(255, 220, 90), Enum.Material.Neon)
	local snow = Instance.new("ParticleEmitter")
	snow.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	snow.Color = ColorSequence.new(Color3.new(1, 1, 1))
	snow.Rate = 18
	snow.Lifetime = NumberRange.new(3, 4)
	snow.Speed = NumberRange.new(2, 4)
	snow.SpreadAngle = Vector2.new(60, 60)
	snow.EmissionDirection = Enum.NormalId.Bottom
	snow.Size = NumberSequence.new(0.35)
	snow.Parent = dome
	m.Parent = parent
end

function RECIPES.pine(parent, at, rng, pal)
	local h = rng:NextNumber(0.8, 1.3)
	local m = Instance.new("Model")
	m.Name = "Pine"
	disc(m, "Trunk", at + Vector3.new(0, 1.5 * h, 0), 3 * h, 1.2 * h, rgb(120, 80, 60))
	for tier = 1, 3 do
		local y = (2 + tier * 2.8) * h
		local d = (10 - tier * 2.4) * h
		disc(m, "Pine", at + Vector3.new(0, y, 0), 2.8 * h, d, pal.pines[rng:NextInteger(1, #pal.pines)])
		deco(
			disc(
				m,
				"Snow",
				at + Vector3.new(0, y + 1.5 * h, 0),
				0.4,
				d * 0.8,
				rgb(250, 252, 255),
				Enum.Material.Snow
			)
		)
	end
	m.Parent = parent
end

function RECIPES.snowman(parent, at, rng)
	local m = Instance.new("Model")
	m.Name = "Snowman"
	local face = CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local white = rgb(250, 252, 255)
	ball(m, "Base", at + Vector3.new(0, 2, 0), 4.4, white, Enum.Material.Snow)
	ball(m, "Middle", at + Vector3.new(0, 5, 0), 3.4, white, Enum.Material.Snow)
	ball(m, "Head", at + Vector3.new(0, 7.4, 0), 2.6, white, Enum.Material.Snow)
	block(m, "Carrot", face * CFrame.new(0, 7.4, -1.6), Vector3.new(0.4, 0.4, 1.4), rgb(255, 140, 50))
	disc(m, "Hat", at + Vector3.new(0, 9.2, 0), 1.6, 1.8, rgb(50, 50, 60))
	disc(m, "Brim", at + Vector3.new(0, 8.5, 0), 0.25, 2.8, rgb(50, 50, 60))
	block(m, "Scarf", face * CFrame.new(0, 6.3, 0), Vector3.new(2.8, 0.5, 2.8), rgb(230, 60, 70))
	m.Parent = parent
end

function RECIPES.present(parent, at, rng, pal, i)
	local m = Instance.new("Model")
	m.Name = "Present"
	local sz = rng:NextNumber(1.6, 2.8)
	local cf = CFrame.new(at + Vector3.new(0, sz / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
	block(m, "Box", cf, Vector3.one * sz, pal.gifts[(i % #pal.gifts) + 1])
	local ribbon = rgb(255, 245, 230)
	deco(block(m, "Ribbon", cf, Vector3.new(sz + 0.05, sz + 0.05, 0.3), ribbon))
	deco(block(m, "Ribbon", cf, Vector3.new(0.3, sz + 0.05, sz + 0.05), ribbon))
	m.Parent = parent
end

function RECIPES.snowball(parent, at, rng)
	local d = rng:NextNumber(0.6, 1.2)
	deco(ball(parent, "Snowball", at + Vector3.new(0, 0.3, 0), d, rgb(250, 252, 255), Enum.Material.Snow))
end

-- Bubble Bay
-- the landmark: a striped lighthouse with a glowing lamp
function RECIPES.lighthouse(parent, at, _rng, _pal, _i, state)
	local m = Instance.new("Model")
	m.Name = "Lighthouse"
	disc(m, "Rock", at + Vector3.new(0, 1, 0), 2, 18, rgb(150, 150, 160), Enum.Material.Slate)
	for k = 0, 4 do
		local stripe = if k % 2 == 0 then rgb(250, 250, 252) else rgb(230, 70, 70)
		disc(m, "Tower", at + Vector3.new(0, 4 + k * 4, 0), 4, 10 - k * 0.9, stripe)
	end
	disc(m, "Deck", at + Vector3.new(0, 22.4, 0), 0.8, 9, rgb(60, 60, 70))
	local lamp = ball(m, "Lamp", at + Vector3.new(0, 25, 0), 4.4, rgb(255, 236, 150), Enum.Material.Neon)
	disc(m, "Cap", at + Vector3.new(0, 27.6, 0), 1.2, 6, rgb(230, 70, 70))
	ball(m, "Tip", at + Vector3.new(0, 28.8, 0), 1.6, rgb(230, 70, 70))
	if state.lights < 14 then
		light(lamp, lamp.Color, 40, 2)
		state.lights += 1
	end
	m.Parent = parent
end

function RECIPES.coral(parent, at, rng, pal, i)
	local m = Instance.new("Model")
	m.Name = "Coral"
	local colour = pal.corals[(i % #pal.corals) + 1]
	local h = rng:NextNumber(5, 8)
	disc(m, "Stem", at + Vector3.new(0, h / 2, 0), h, 1.4, colour)
	for _ = 1, 3 do
		local bh = rng:NextNumber(3.5, 5.5)
		local tilt = CFrame.new(at + Vector3.new(0, h * 0.6, 0))
			* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
			* CFrame.Angles(math.rad(35), 0, 0)
			* CFrame.new(0, bh / 2, 0)
		block(m, "Branch", tilt, Vector3.new(1.1, bh, 1.1), colour)
		ball(m, "Tip", (tilt * CFrame.new(0, bh / 2, 0)).Position, 1.8, colour)
	end
	m.Parent = parent
end

function RECIPES.seaweed(parent, at, rng, pal)
	local m = Instance.new("Model")
	m.Name = "Seaweed"
	local green = pal.greens[rng:NextInteger(1, #pal.greens)]
	local phase = rng:NextNumber(0, math.pi * 2)
	for k = 0, 4 do
		local sway = math.sin(phase + k * 1.1) * 0.7
		local cf = CFrame.new(at + Vector3.new(sway, 1.3 + k * 2.4, 0)) * CFrame.Angles(0, phase, sway * 0.4)
		deco(block(m, "Leaf", cf, Vector3.new(1.2, 2.6, 0.35), green))
	end
	m.Parent = parent
end

function RECIPES.shell(parent, at, rng, pal, i)
	local d = rng:NextNumber(1.8, 3)
	local colour = pal.corals[(i % #pal.corals) + 1]:Lerp(Color3.new(1, 1, 1), 0.5)
	local cf = CFrame.new(at + Vector3.new(0, d * 0.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
	blob(parent, "Shell", cf, Vector3.new(d, d * 0.5, d * 0.8), colour)
end

function RECIPES.starfish(parent, at, rng, pal)
	local m = Instance.new("Model")
	m.Name = "Starfish"
	local colour = pal.corals[rng:NextInteger(1, #pal.corals)]
	local turn = rng:NextNumber(0, math.pi * 2)
	local base = at + Vector3.new(0, 0.2, 0)
	deco(ball(m, "Middle", base, 0.9, colour))
	for k = 0, 4 do
		local cf = CFrame.new(base) * CFrame.Angles(0, turn + k * math.pi * 2 / 5, 0) * CFrame.new(0, 0, -0.8)
		deco(block(m, "Arm", cf, Vector3.new(0.45, 0.25, 1.4), colour))
	end
	m.Parent = parent
end

-- a round leafy tree (Rainbow Falls)
function RECIPES.tree(parent, at, rng, pal)
	local h = rng:NextNumber(6, 10)
	local m = Instance.new("Model")
	m.Name = "Tree"
	disc(m, "Trunk", at + Vector3.new(0, h / 2, 0), h, 1.4, rgb(140, 100, 70))
	local green = pal.greens[rng:NextInteger(1, #pal.greens)]
	ball(m, "Leaves", at + Vector3.new(0, h + 2, 0), 8, green)
	ball(m, "Leaves", at + Vector3.new(1.8, h + 0.4, 1), 5.5, green:Lerp(Color3.new(1, 1, 1), 0.12))
	m.Parent = parent
end

-- a striped beach umbrella (Bubble Bay)
function RECIPES.umbrella(parent, at, rng, pal, i)
	local m = Instance.new("Model")
	m.Name = "Umbrella"
	disc(m, "Pole", at + Vector3.new(0, 3.5, 0), 7, 0.4, rgb(250, 250, 252))
	local tilt = CFrame.Angles(rng:NextNumber(-0.15, 0.15), 0, rng:NextNumber(-0.15, 0.15))
	blob(
		m,
		"Canopy",
		CFrame.new(at + Vector3.new(0, 7, 0)) * tilt,
		Vector3.new(9, 2.4, 9),
		pal.corals[(i % #pal.corals) + 1]
	)
	local towel = deco(
		block(
			m,
			"Towel",
			CFrame.new(at + Vector3.new(2.5, 0.1, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			Vector3.new(3, 0.2, 5),
			pal.corals[((i + 2) % #pal.corals) + 1]
		)
	)
	towel.CastShadow = false
	m.Parent = parent
end

function RECIPES.pearl(parent, at, rng)
	deco(ball(parent, "Pearl", at + Vector3.new(0, 0.25, 0), rng:NextNumber(0.4, 0.7), rgb(250, 246, 255)))
end
-- Themes -----------------------------------------------------------------
-- palette: island colours, bridge, bounce; decor: { recipe, count, where,
-- min share, max share } where "main" is the main island, "isles" each
-- small island (count per isle), and "landmark" one prop at the centre.

local THEMES = {
	CandySky = {
		palette = {
			top = rgb(255, 205, 228),
			rim = rgb(255, 250, 252),
			layers = { rgb(255, 170, 205), rgb(190, 240, 222), rgb(255, 222, 170), rgb(255, 170, 205) },
			isleTop = rgb(200, 240, 226),
			deck = rgb(255, 236, 246),
			rail = rgb(255, 196, 228),
			puff = rgb(255, 245, 250),
			bounce = rgb(255, 150, 200),
			bounceRim = rgb(255, 220, 238),
			sweets = {
				rgb(255, 120, 170),
				rgb(120, 210, 255),
				rgb(255, 220, 90),
				rgb(150, 230, 150),
				rgb(200, 150, 255),
			},
		},
		decor = {
			{ "cakeTower", 1, "landmark" },
			{ "lollipop", 18, "main", 0.2, 0.92 },
			{ "lollipop", 2, "isles", 0.2, 0.75 },
			{ "gumdrop", 26, "main", 0.1, 0.95 },
			{ "gumdrop", 3, "isles", 0.1, 0.8 },
			{ "cupcake", 7, "main", 0.25, 0.85 },
			{ "cupcake", 1, "isles", 0.2, 0.6 },
			{ "candycane", 10, "main", 0.15, 0.92 },
			{ "candycane", 1, "isles", 0.2, 0.7 },
			{ "sprinkle", 120, "main", 0.05, 0.97 },
			{ "sprinkle", 12, "isles", 0.05, 0.9 },
		},
	},
	StarryNight = {
		landmarkOut = 30, -- the moon stands toward the far edge
		palette = {
			top = rgb(76, 70, 140),
			rim = rgb(150, 140, 220),
			layers = { rgb(60, 52, 120), rgb(46, 40, 100), rgb(34, 30, 80), rgb(46, 40, 100) },
			isleTop = rgb(90, 82, 160),
			deck = rgb(170, 176, 236),
			rail = rgb(120, 130, 220),
			puff = rgb(196, 202, 250),
			bounce = rgb(255, 226, 120),
			bounceRim = rgb(200, 210, 255),
			glows = { rgb(120, 230, 255), rgb(255, 140, 230), rgb(180, 255, 160), rgb(255, 220, 120) },
		},
		decor = {
			{ "moon", 1, "landmark" },
			{ "mushroom", 22, "main", 0.15, 0.92 },
			{ "mushroom", 3, "isles", 0.1, 0.8 },
			{ "lantern", 12, "main", 0.2, 0.9 },
			{ "lantern", 1, "isles", 0.3, 0.6 },
			{ "crystals", 14, "main", 0.12, 0.94 },
			{ "crystals", 1, "isles", 0.2, 0.8 },
			{ "telescope", 3, "main", 0.3, 0.8 },
			{ "speck", 90, "main", 0.05, 0.97 },
			{ "speck", 10, "isles", 0.05, 0.9 },
		},
	},
	RainbowFalls = {
		landmarkOut = 40, -- the waterfall stands on the far side, facing the spawn
		landmarkKeep = 20,
		palette = {
			top = rgb(150, 220, 140),
			topMaterial = Enum.Material.Grass,
			rim = rgb(240, 250, 255),
			layers = { rgb(150, 170, 190), rgb(130, 150, 175), rgb(110, 130, 160), rgb(130, 150, 175) },
			isleTop = rgb(170, 230, 150),
			deck = rgb(240, 248, 255),
			rail = rgb(200, 230, 255),
			puff = rgb(250, 252, 255),
			bounce = rgb(180, 140, 255),
			bounceRim = rgb(230, 215, 255),
			blooms = {
				rgb(255, 120, 140),
				rgb(255, 190, 90),
				rgb(255, 240, 110),
				rgb(120, 200, 255),
				rgb(200, 150, 255),
			},
			greens = { rgb(90, 180, 90), rgb(120, 200, 100) },
		},
		decor = {
			{ "waterfall", 1, "landmark" },
			{ "fern", 18, "main", 0.15, 0.92 },
			{ "fern", 2, "isles", 0.2, 0.75 },
			{ "reeds", 10, "main", 0.2, 0.9 },
			{ "tree", 10, "main", 0.3, 0.9 },
			{ "tree", 1, "isles", 0.3, 0.6 },
			{ "mossRock", 12, "main", 0.2, 0.95 },
			{ "mossRock", 1, "isles", 0.3, 0.7 },
			{ "flower", 40, "main", 0.1, 0.95 },
			{ "flower", 5, "isles", 0.1, 0.85 },
			{ "pond", 3, "main", 0.35, 0.75 },
			{ "petal", 90, "main", 0.05, 0.97 },
			{ "petal", 10, "isles", 0.05, 0.9 },
		},
	},
	SnowglobeHills = {
		landmarkKeep = 20, -- the snowglobe is wide
		palette = {
			top = rgb(248, 250, 255),
			topMaterial = Enum.Material.Snow,
			rim = rgb(220, 235, 255),
			layers = { rgb(200, 215, 240), rgb(180, 200, 232), rgb(160, 182, 220), rgb(180, 200, 232) },
			isleTop = rgb(240, 246, 255),
			deck = rgb(255, 255, 255),
			rail = rgb(200, 225, 255),
			puff = rgb(240, 246, 255),
			bounce = rgb(140, 200, 255),
			bounceRim = rgb(220, 236, 255),
			glows = { rgb(170, 220, 255), rgb(200, 240, 255), rgb(150, 200, 255) },
			pines = { rgb(60, 140, 90), rgb(50, 120, 80), rgb(80, 160, 100) },
			gifts = { rgb(230, 60, 70), rgb(60, 170, 90), rgb(70, 130, 230), rgb(255, 200, 60) },
		},
		decor = {
			{ "snowglobe", 1, "landmark" },
			{ "pine", 16, "main", 0.3, 0.92 },
			{ "pine", 1, "isles", 0.3, 0.7 },
			{ "snowman", 4, "main", 0.3, 0.85 },
			{ "snowman", 1, "isles", 0.2, 0.6 },
			{ "present", 12, "main", 0.25, 0.9 },
			{ "present", 2, "isles", 0.2, 0.8 },
			{ "crystals", 8, "main", 0.25, 0.94 },
			{ "lantern", 8, "main", 0.3, 0.9 },
			{ "snowball", 70, "main", 0.05, 0.97 },
			{ "snowball", 8, "isles", 0.05, 0.9 },
		},
	},
	BubbleBay = {
		palette = {
			top = rgb(250, 232, 190),
			topMaterial = Enum.Material.Sand,
			rim = rgb(190, 245, 235),
			layers = { rgb(120, 210, 220), rgb(90, 180, 210), rgb(70, 150, 200), rgb(90, 180, 210) },
			isleTop = rgb(255, 240, 205),
			deck = rgb(220, 250, 245),
			rail = rgb(120, 220, 210),
			puff = rgb(235, 252, 250),
			bounce = rgb(255, 140, 130),
			bounceRim = rgb(255, 210, 200),
			corals = {
				rgb(255, 120, 110),
				rgb(255, 170, 90),
				rgb(255, 130, 190),
				rgb(180, 130, 255),
				rgb(255, 220, 120),
			},
			greens = { rgb(70, 190, 120), rgb(110, 210, 140) },
		},
		decor = {
			{ "lighthouse", 1, "landmark" },
			{ "coral", 16, "main", 0.2, 0.92 },
			{ "coral", 2, "isles", 0.2, 0.75 },
			{ "seaweed", 14, "main", 0.2, 0.92 },
			{ "umbrella", 6, "main", 0.3, 0.85 },
			{ "umbrella", 1, "isles", 0.2, 0.5 },
			{ "seaweed", 1, "isles", 0.2, 0.7 },
			{ "shell", 20, "main", 0.1, 0.95 },
			{ "shell", 3, "isles", 0.1, 0.85 },
			{ "starfish", 10, "main", 0.15, 0.95 },
			{ "starfish", 1, "isles", 0.2, 0.8 },
			{ "pond", 2, "main", 0.35, 0.75 },
			{ "pearl", 70, "main", 0.05, 0.97 },
			{ "pearl", 8, "isles", 0.05, 0.9 },
		},
	},
}

-- scatter recipes: tiny, may overlap anything, keep nothing clear
local SMALL = { sprinkle = true, speck = true, petal = true, snowball = true, pearl = true }

-- Building ---------------------------------------------------------------

-- a clear ground point on `island` ({centre, r}) between two radius shares,
-- away from every keep-out circle; nil if none is found
local function spot(island, rng, minShare, maxShare, keep, gap)
	for _ = 1, 80 do
		local a = rng:NextNumber(0, math.pi * 2)
		local minR, maxR = island.r * minShare, island.r * maxShare
		local r = math.sqrt(rng:NextNumber(minR * minR, maxR * maxR))
		local p = island.centre + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local ok = true
		for _, k in keep do
			if (Vector2.new(p.X, p.Z) - k.at).Magnitude < k.r then
				ok = false
				break
			end
		end
		if ok then
			if gap > 0 then
				table.insert(keep, { at = Vector2.new(p.X, p.Z), r = gap })
			end
			return p
		end
	end
	return nil
end

local function keepOut(keep, pos, r)
	table.insert(keep, { at = Vector2.new(pos.X, pos.Z), r = r })
end

local function buildWorld(parent, id, theme)
	local def = WorldConfig.Worlds[id]
	assert(def and def.slot, id .. " has no slot in WorldConfig")
	local x, z = Worlds.slotCenter(WorldConfig, def.slot)
	local centre = Vector3.new(x, GROUND_Y, z)
	local toHub = (Vector3.new(0, GROUND_Y, 0) - centre).Unit
	local outward = -toHub
	local pal = theme.palette
	local gateColor = def.accent or rgb(255, 255, 255)
	local rng = Random.new(2600 + def.slot)

	local model = Instance.new("Model")
	model.Name = id
	islandBody(model, centre, MAIN_R, pal)

	-- spawn and the portal home, on the hub side
	local spawnAt = centre + toHub * SPAWN_R + Vector3.new(0, 0.5, 0)
	block(
		model,
		"Spawn",
		CFrame.lookAt(spawnAt, centre * Vector3.new(1, 0, 1) + Vector3.new(0, spawnAt.Y, 0)),
		Vector3.new(8, 1, 8),
		rgb(255, 252, 240)
	)
	portal(model, "PortalHome", centre + toHub * HOME_R, toHub, gateColor)

	local islands = { { centre = centre, r = MAIN_R } }
	local keep = {}
	keepOut(keep, spawnAt, 11)
	keepOut(keep, centre + toHub * HOME_R, 12)
	keepOut(keep, centre, 15) -- the landmark
	local landmarkAt = centre + outward * (theme.landmarkOut or 0)
	if theme.landmarkKeep then
		keepOut(keep, landmarkAt, theme.landmarkKeep) -- a wide landmark keeps decor further off
	end

	-- small islands, bridges and the bounce cloud
	local bridges = Instance.new("Folder")
	bridges.Name = "Bridges"
	bridges.Parent = model
	local islePal = table.clone(pal)
	islePal.top = pal.isleTop or pal.top
	islePal.layers = { pal.layers[1], pal.layers[2], pal.layers[3] }
	for n, isle in ISLES do
		local dir = turned(outward, isle.angle)
		local at = centre + dir * isle.dist + Vector3.new(0, isle.lift, 0)
		local m = Instance.new("Model")
		m.Name = "Isle_" .. n
		islandBody(m, at, isle.r, islePal)
		m.Parent = model
		table.insert(islands, { centre = at, r = isle.r, isle = true })
		if isle.lift == 0 then
			local from = centre + dir * (MAIN_R - 3)
			local to = centre + dir * (isle.dist - isle.r + 3)
			bridge(bridges, "Bridge_" .. n, from, to, pal)
			keepOut(keep, from, 9)
			keepOut(keep, to, 9)
		else
			local padAt = centre + dir * BOUNCE_R
			bounceCloud(model, padAt, pal)
			keepOut(keep, padAt, 10)
		end
	end

	-- decor
	local decor = folderIn(model, "Decor")
	local state = { lights = 0, side = toHub:Cross(Vector3.yAxis).Unit, toHub = toHub }
	for _, entry in theme.decor do
		local recipe, count, where, minS, maxS = entry[1], entry[2], entry[3], entry[4], entry[5]
		local make = RECIPES[recipe]
		assert(make, "no decor recipe " .. tostring(recipe))
		local small = SMALL[recipe] == true
		if where == "landmark" then
			make(decor, landmarkAt, rng, pal, 1, state)
		else
			local targets = {}
			if where == "main" then
				targets = { islands[1] }
			else
				for k = 2, #islands do
					table.insert(targets, islands[k])
				end
			end
			for _, island in targets do
				for i = 1, count do
					local at =
						spot(island, rng, minS, maxS, if small then {} else keep, if small then 0 else 6)
					if at then
						make(decor, at, rng, pal, i, state)
					end
				end
			end
		end
	end
	model.Parent = parent
	return model
end

-- the hub portal: an outward-facing spot on the shared island's edge, clear
-- of everything, at least 30 degrees from every other portal
local function hubPortal(portals, id, gateColor)
	local shared = World:FindFirstChild("Shared")
	local hubY = GROUND_Y
	local taken = {}
	for _, p in portals:GetChildren() do
		if p.Name ~= id and p:IsA("Model") then
			local pos = p:GetPivot().Position
			table.insert(taken, math.atan2(pos.Z, pos.X))
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { Workspace:FindFirstChild("Clouds"), Templates }
	local best
	for _, r in { 54, 50, 46 } do
		for deg = 0, 355, 5 do
			local a = math.rad(deg)
			local free = true
			for _, t in taken do
				local diff = math.abs(math.atan2(math.sin(a - t), math.cos(a - t)))
				if diff < math.rad(30) then
					free = false
					break
				end
			end
			if free then
				local pos = Vector3.new(math.cos(a) * r, hubY, math.sin(a) * r)
				local facing = Vector3.new(math.cos(a), 0, math.sin(a))
				local box = CFrame.lookAt(pos + Vector3.new(0, 8, 0), pos + Vector3.new(0, 8, 0) + facing)
				local hits = Workspace:GetPartBoundsInBox(box, Vector3.new(15, 14, 8), params)
				if #hits == 0 then
					best = { pos = pos, facing = facing }
					break
				end
			end
		end
		if best then
			break
		end
	end
	assert(best, "no clear spot for the " .. id .. " portal on the shared island")
	assert(shared, "World/Shared is missing")
	return portal(portals, id, best.pos, best.facing, gateColor)
end

-- Cloud templates: copies of the Rainy part template (body, puffs, face)
-- recoloured, drops removed, and one small mark each (D25).
local CLOUD_LOOKS = {
	CottonCandy = { slot = 1, body = rgb(255, 196, 228), puff = rgb(255, 220, 238), mark = "stick" },
	Bubblegum = { slot = 2, body = rgb(196, 240, 226), puff = rgb(220, 250, 240), mark = "bubble" },
	MoonCloud = { slot = 3, body = rgb(180, 190, 255), puff = rgb(205, 212, 255), mark = "moon" },
	StarPuff = { slot = 4, body = rgb(255, 226, 120), puff = rgb(255, 238, 160), mark = "star" },
	MistCloud = { slot = 5, body = rgb(226, 236, 248), puff = rgb(240, 246, 255), mark = "mist" },
	PrismCloud = { slot = 6, body = rgb(230, 220, 255), puff = rgb(242, 236, 255), mark = "prism" },
	Snowflake = { slot = 7, body = rgb(236, 246, 255), puff = rgb(250, 252, 255), mark = "flake" },
	CocoaPuff = { slot = 8, body = rgb(214, 176, 146), puff = rgb(236, 210, 186), mark = "mug" },
	Seafoam = { slot = 9, body = rgb(190, 245, 235), puff = rgb(220, 252, 246), mark = "foam" },
	CoralPuff = { slot = 10, body = rgb(255, 192, 174), puff = rgb(255, 216, 204), mark = "coral" },
}

local MARKS = {}

function MARKS.stick(add, body)
	add(
		"Stick",
		body.CFrame * CFrame.new(0, -body.Size.Y / 2 - 1.5, 0),
		Vector3.new(0.4, 3, 0.4),
		rgb(255, 252, 240)
	)
end

function MARKS.bubble(add, _body, top)
	local b = add(
		"Bubble",
		top * CFrame.new(1.5, 0.8, 0),
		Vector3.one * 2.2,
		rgb(255, 150, 200),
		Enum.PartType.Ball,
		Enum.Material.Glass
	)
	b.Transparency = 0.35
end

function MARKS.moon(add, _body, top)
	for k = 0, 4 do
		local a = math.rad(-80 + k * 40)
		add(
			"Moon",
			top * CFrame.new(math.cos(a) * 1.2, 1.2 + math.sin(a) * 1.2, 0),
			Vector3.one * (0.9 - math.abs(k - 2) * 0.15),
			rgb(255, 240, 170),
			Enum.PartType.Ball,
			Enum.Material.Neon
		)
	end
end

function MARKS.star(add, _body, top)
	for k = 0, 4 do
		add(
			"Star",
			top * CFrame.new(0, 1.2, 0) * CFrame.Angles(0, 0, math.rad(k * 72)) * CFrame.new(0, 0.7, 0),
			Vector3.new(0.5, 1.4, 0.3),
			rgb(255, 210, 60),
			nil,
			Enum.Material.Neon
		)
	end
end

function MARKS.mist(add, _body, top)
	for k = 0, 2 do
		local b = add(
			"Mist",
			top * CFrame.new(-1.4 + k * 1.4, 0.8 + (k % 2) * 0.4, 0),
			Vector3.one * (1.4 - k * 0.2),
			rgb(150, 190, 230),
			Enum.PartType.Ball,
			Enum.Material.Glass
		)
		b.Transparency = 0.4
	end
end

function MARKS.prism(add, _body, top)
	for k, colour in RAINBOW do
		add(
			"Prism",
			top * CFrame.new(0, 0.9, 0) * CFrame.Angles(0, 0, math.rad(-50 + k * 16)) * CFrame.new(0, 0.9, 0),
			Vector3.new(0.3, 1.6, 0.3),
			colour,
			nil,
			Enum.Material.Neon
		)
	end
end

function MARKS.flake(add, _body, top)
	for k = 0, 2 do
		add(
			"Flake",
			top * CFrame.new(0, 1.4, 0) * CFrame.Angles(0, 0, math.rad(k * 60)),
			Vector3.new(0.25, 2.2, 0.25),
			rgb(170, 220, 255),
			nil,
			Enum.Material.Neon
		)
	end
end

function MARKS.mug(add, _body, top)
	add("Mug", top * CFrame.new(1.4, 0.8, 0), Vector3.new(1.2, 1.4, 1.2), rgb(230, 70, 70))
	add("Cocoa", top * CFrame.new(1.4, 1.55, 0), Vector3.new(1, 0.15, 1), rgb(120, 70, 40))
	add("Handle", top * CFrame.new(2.15, 0.8, 0), Vector3.new(0.3, 0.8, 0.3), rgb(230, 70, 70))
end

function MARKS.foam(add, _body, top)
	for k = 0, 2 do
		local b = add(
			"Foam",
			top * CFrame.new(-0.9 + k * 0.9, 0.7 + k * 0.5, 0),
			Vector3.one * (0.7 + k * 0.25),
			rgb(210, 245, 255),
			Enum.PartType.Ball,
			Enum.Material.Glass
		)
		b.Transparency = 0.35
	end
end

function MARKS.coral(add, _body, top)
	local colour = rgb(255, 110, 100)
	add("Coral", top * CFrame.new(0, 0.9, 0), Vector3.new(0.4, 1.8, 0.4), colour)
	for _, s in { -1, 1 } do
		add(
			"Coral",
			top * CFrame.new(s * 0.5, 1.2, 0) * CFrame.Angles(0, 0, math.rad(-s * 40)),
			Vector3.new(0.35, 1.2, 0.35),
			colour
		)
	end
end
local function cloudTemplates(ids)
	local clouds = Templates.Clouds
	local base = clouds:FindFirstChild("Rainy")
	assert(base, "Templates/Clouds/Rainy is missing")
	for _, id in ids do
		local look = CLOUD_LOOKS[id]
		local old = clouds:FindFirstChild(id)
		if old then
			old:Destroy()
		end
		local m = base:Clone()
		m.Name = id
		m:PivotTo(base:GetPivot() * CFrame.new(0, 0, -12 * look.slot)) -- its own spot on the shelf
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") and string.match(p.Name, "^Drop") then
				p:Destroy()
			end
		end
		local body = m.PrimaryPart
		body.Color = look.body
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") and string.match(p.Name, "^Puff") then
				p.Color = look.puff -- no Neon: it washes out to white in daylight and hides the face
			end
		end
		local top = body.CFrame * CFrame.new(0, body.Size.Y / 2, 0)
		local function add(name, cf, size, colour, shape, material)
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored = true
			p.CanCollide = false
			p.Shape = shape or Enum.PartType.Block
			p.Size = size
			p.CFrame = cf
			p.Color = colour
			p.Material = material or Enum.Material.SmoothPlastic
			p.Parent = m
			return p
		end
		MARKS[look.mark](add, body, top)
		m.Parent = clouds
	end
end

-- go -----------------------------------------------------------------------

local function count(m)
	local n = 0
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end

local worldsFolder = folderIn(World, "Worlds")
local portals = folderIn(World, "Portals")
local report = {}
local cloudIds = {}
for _, id in WorldConfig.Order do
	local theme = THEMES[id]
	if theme and (ONLY == nil or table.find(ONLY, id)) then
		local old = worldsFolder:FindFirstChild(id)
		if old then
			old:Destroy()
		end
		local built = buildWorld(worldsFolder, id, theme)
		local def = WorldConfig.Worlds[id]
		-- a hub portal keeps its spot when it already has one
		if not portals:FindFirstChild(id) then
			hubPortal(portals, id, def.accent or rgb(255, 255, 255))
		end
		for cloudId, cdef in CloudTypes do
			if cdef.world == id and cdef.enabled then
				assert(CLOUD_LOOKS[cloudId], "no template look for cloud type " .. cloudId)
				table.insert(cloudIds, cloudId)
			end
		end
		table.insert(report, string.format("%s %d parts", id, count(built)))
		task.wait()
	end
end
table.sort(cloudIds)
cloudTemplates(cloudIds)
table.insert(report, "templates: " .. table.concat(cloudIds, ", "))
table.insert(report, string.format("portals %d parts", count(portals)))
print("[BuildWorlds] " .. table.concat(report, "; "))
return table.concat(report, "\n")

--!nocheck
-- Builds the Sky Worlds (D25, PLAN.md section 20) in Studio's Edit mode: the
-- Candy Sky and Starry Night islands under Workspace/World/Worlds, their hub
-- portals under Workspace/World/Portals, and the four new cloud templates on
-- the Workspace/Templates shelf. Paste into Studio's command bar (or run it
-- through the Studio MCP). Running it again replaces only what it built.
-- Everything is plain Parts with built-in materials: no uploads.
--
-- Budgets (Codex review, PLAN.md section 20): each island at most 600 parts.

local Workspace = game:GetService("Workspace")

local World = Workspace:FindFirstChild("World")
local Templates = Workspace:FindFirstChild("Templates")
assert(World, "Workspace/World is missing")
assert(
	Templates and Templates:FindFirstChild("Clouds"),
	"Workspace/Templates/Clouds is missing (run in Edit mode)"
)

local GROUND_Y = 52 -- top surface of the shared island; worlds sit at the same height
local DIST = 700
local RNG = Random.new(2512)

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

-- a spot on the island (polar, from the centre), clear of the keep-out circles
local function spot(minR, maxR, keep)
	for _ = 1, 80 do
		local a = RNG:NextNumber(0, math.pi * 2)
		local r = math.sqrt(RNG:NextNumber(minR * minR, maxR * maxR))
		local x, z = math.cos(a) * r, math.sin(a) * r
		local ok = true
		for _, k in keep do
			if (Vector2.new(x, z) - k.at).Magnitude < k.r then
				ok = false
				break
			end
		end
		if ok then
			table.insert(keep, { at = Vector2.new(x, z), r = 6 })
			return x, z
		end
	end
	return nil
end

local RAINBOW = {
	Color3.fromRGB(255, 120, 130),
	Color3.fromRGB(255, 180, 100),
	Color3.fromRGB(255, 232, 120),
	Color3.fromRGB(140, 220, 140),
	Color3.fromRGB(120, 180, 255),
	Color3.fromRGB(190, 150, 255),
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
	gate.CanCollide = false
	gate.CanQuery = false
	gate.CanTouch = false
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
	local pad = disc(model, "Pad", pos + Vector3.new(0, 0.1, 0), 0.2, 14, Color3.fromRGB(255, 250, 240))
	pad.CanCollide = false
	model.PrimaryPart = pad
	model.Parent = parent
	return model
end

-- The island body: a flat top, a rim, and layers tapering underneath.
local function islandBody(model, centre, top, rim, layers)
	local topPart = disc(model, "Top", centre - Vector3.new(0, 2, 0), 4, 150, top)
	disc(model, "Rim", centre - Vector3.new(0, 2.4, 0), 3.4, 156, rim) -- top 0.7 below the ground: a band at the edge
	for i, colour in layers do
		local d = 150 - i * 24
		disc(model, "Layer" .. i, centre - Vector3.new(0, 4 + i * 5, 0), 6, d, colour)
	end
	model.PrimaryPart = topPart
	topPart.PivotOffset = topPart.CFrame:Inverse() * CFrame.new(centre)
	return topPart
end

local function spawnAndHome(model, centre, toHub, gateColor)
	local spawnAt = centre + toHub * 38 + Vector3.new(0, 0.5, 0)
	block(model, "Spawn", CFrame.lookAt(spawnAt, centre), Vector3.new(8, 1, 8), Color3.fromRGB(255, 252, 240))
	local home = portal(model, "PortalHome", centre + toHub * 58, toHub, gateColor)
	return home
end

local function candySky(parent)
	local angle = math.rad(202.5)
	local centre = Vector3.new(math.cos(angle) * DIST, GROUND_Y, math.sin(angle) * DIST)
	local toHub = (Vector3.new(0, GROUND_Y, 0) - centre).Unit
	local model = Instance.new("Model")
	model.Name = "CandySky"
	islandBody(model, centre, Color3.fromRGB(255, 205, 228), Color3.fromRGB(255, 250, 252), {
		Color3.fromRGB(255, 170, 205),
		Color3.fromRGB(190, 240, 222),
		Color3.fromRGB(255, 222, 170),
		Color3.fromRGB(255, 170, 205),
	})
	spawnAndHome(model, centre, toHub, Color3.fromRGB(255, 160, 210))
	local decor = folderIn(model, "Decor")
	local keep = {
		{ at = Vector2.new(toHub.X, toHub.Z) * 38, r = 10 },
		{ at = Vector2.new(toHub.X, toHub.Z) * 58, r = 11 },
		{ at = Vector2.new(0, 0), r = 8 },
	}
	local sweets = {
		Color3.fromRGB(255, 120, 170),
		Color3.fromRGB(120, 210, 255),
		Color3.fromRGB(255, 220, 90),
		Color3.fromRGB(150, 230, 150),
		Color3.fromRGB(200, 150, 255),
	}
	-- lollipop trees: a white stick and a striped candy disc on top
	for i = 1, 9 do
		local x, z = spot(18, 64, keep)
		if x then
			local h = RNG:NextNumber(9, 14)
			local at = centre + Vector3.new(x, 0, z)
			local tree = Instance.new("Model")
			tree.Name = "Lollipop"
			disc(tree, "Stick", at + Vector3.new(0, h / 2, 0), h, 0.9, Color3.fromRGB(255, 252, 245))
			local face = CFrame.new(at + Vector3.new(0, h + 2.5, 0))
				* CFrame.Angles(0, RNG:NextNumber(0, math.pi), 0)
			local c1, c2 = sweets[(i % #sweets) + 1], Color3.fromRGB(255, 252, 245)
			for ring = 0, 3 do
				part(tree, {
					Name = "Candy",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(0.9 + ring * 0.02, 6 - ring * 1.4, 6 - ring * 1.4),
					CFrame = face * CFrame.Angles(0, math.rad(90), 0) * CFrame.new(ring * 0.03, 0, 0),
					Color = if ring % 2 == 0 then c1 else c2,
				})
			end
			tree.Parent = decor
		end
	end
	-- gumdrops
	for i = 1, 14 do
		local x, z = spot(10, 68, keep)
		if x then
			local d = RNG:NextNumber(2.5, 4.5)
			local g = ball(
				decor,
				"Gumdrop",
				centre + Vector3.new(x, d * 0.3, z),
				d,
				sweets[(i % #sweets) + 1],
				Enum.Material.Glass
			)
			g.Transparency = 0.15
		end
	end
	-- cupcakes: a striped base, a frosting ball and a cherry
	for i = 1, 4 do
		local x, z = spot(22, 60, keep)
		if x then
			local at = centre + Vector3.new(x, 0, z)
			local cake = Instance.new("Model")
			cake.Name = "Cupcake"
			disc(cake, "Base", at + Vector3.new(0, 2, 0), 4, 8, Color3.fromRGB(240, 190, 140))
			ball(cake, "Frosting", at + Vector3.new(0, 5, 0), 8.5, sweets[(i % #sweets) + 1])
			ball(cake, "Cherry", at + Vector3.new(0, 9.5, 0), 1.8, Color3.fromRGB(230, 40, 70))
			cake.Parent = decor
		end
	end
	-- candy canes: a stick and a hook
	for i = 1, 5 do
		local x, z = spot(14, 66, keep)
		if x then
			local at = centre + Vector3.new(x, 0, z)
			local turn = CFrame.Angles(0, RNG:NextNumber(0, math.pi * 2), 0)
			local cane = Instance.new("Model")
			cane.Name = "CandyCane"
			for s = 0, 4 do
				disc(
					cane,
					"Stripe",
					at + Vector3.new(0, 0.8 + s * 1.6, 0),
					1.6,
					1.1,
					if s % 2 == 0 then Color3.fromRGB(240, 50, 70) else Color3.new(1, 1, 1)
				)
			end
			for k = 1, 4 do
				local a = math.pi * k / 4
				local p = (CFrame.new(at) * turn * CFrame.new(
					1.1 - math.cos(a) * 1.1,
					8 + math.sin(a) * 1.1,
					0
				)).Position
				ball(
					cane,
					"Hook",
					p,
					1.15,
					if k % 2 == 0 then Color3.fromRGB(240, 50, 70) else Color3.new(1, 1, 1)
				)
			end
			cane.Parent = decor
		end
	end
	-- sprinkles on the ground
	for _ = 1, 70 do
		local x, z = spot(6, 70, {})
		if x then
			block(
				decor,
				"Sprinkle",
				CFrame.new(centre + Vector3.new(x, 0.15, z)) * CFrame.Angles(0, RNG:NextNumber(0, math.pi), 0),
				Vector3.new(0.35, 0.3, 1.3),
				sweets[RNG:NextInteger(1, #sweets)]
			).CanCollide =
				false
		end
	end
	model.Parent = parent
	return model
end

local function starryNight(parent)
	local angle = math.rad(337.5)
	local centre = Vector3.new(math.cos(angle) * DIST, GROUND_Y, math.sin(angle) * DIST)
	local toHub = (Vector3.new(0, GROUND_Y, 0) - centre).Unit
	local model = Instance.new("Model")
	model.Name = "StarryNight"
	islandBody(model, centre, Color3.fromRGB(76, 70, 140), Color3.fromRGB(150, 140, 220), {
		Color3.fromRGB(60, 52, 120),
		Color3.fromRGB(46, 40, 100),
		Color3.fromRGB(34, 30, 80),
		Color3.fromRGB(46, 40, 100),
	})
	spawnAndHome(model, centre, toHub, Color3.fromRGB(150, 170, 255))
	local decor = folderIn(model, "Decor")
	local keep = {
		{ at = Vector2.new(toHub.X, toHub.Z) * 38, r = 10 },
		{ at = Vector2.new(toHub.X, toHub.Z) * 58, r = 11 },
		{ at = Vector2.new(0, 0), r = 8 },
	}
	local glows = {
		Color3.fromRGB(120, 230, 255),
		Color3.fromRGB(255, 140, 230),
		Color3.fromRGB(180, 255, 160),
		Color3.fromRGB(255, 220, 120),
	}
	local lights = 0
	-- glowing mushrooms
	for i = 1, 12 do
		local x, z = spot(12, 66, keep)
		if x then
			local at = centre + Vector3.new(x, 0, z)
			local h = RNG:NextNumber(3, 7)
			local m = Instance.new("Model")
			m.Name = "Mushroom"
			disc(m, "Stem", at + Vector3.new(0, h / 2, 0), h, h * 0.35, Color3.fromRGB(235, 230, 255))
			local cap = ball(
				m,
				"Cap",
				at + Vector3.new(0, h, 0),
				h * 1.1,
				glows[(i % #glows) + 1],
				Enum.Material.Neon
			)
			cap.Size = Vector3.new(h * 1.3, h * 0.6, h * 1.3)
			if lights < 6 then
				local light = Instance.new("PointLight")
				light.Color = cap.Color
				light.Range = 14
				light.Brightness = 1.4
				light.Parent = cap
				lights += 1
			end
			m.Parent = decor
		end
	end
	-- lanterns on posts
	for _ = 1, 6 do
		local x, z = spot(20, 64, keep)
		if x then
			local at = centre + Vector3.new(x, 0, z)
			local l = Instance.new("Model")
			l.Name = "Lantern"
			disc(l, "Post", at + Vector3.new(0, 4, 0), 8, 0.6, Color3.fromRGB(60, 50, 80))
			local lamp = block(
				l,
				"Lamp",
				CFrame.new(at + Vector3.new(0, 8.8, 0)),
				Vector3.new(1.6, 2, 1.6),
				Color3.fromRGB(255, 220, 140),
				Enum.Material.Neon
			)
			block(
				l,
				"Roof",
				CFrame.new(at + Vector3.new(0, 10, 0)),
				Vector3.new(2.2, 0.4, 2.2),
				Color3.fromRGB(60, 50, 80)
			)
			if lights < 10 then
				local light = Instance.new("PointLight")
				light.Color = lamp.Color
				light.Range = 16
				light.Brightness = 1.6
				light.Parent = lamp
				lights += 1
			end
			l.Parent = decor
		end
	end
	-- crystal clusters
	for i = 1, 8 do
		local x, z = spot(14, 68, keep)
		if x then
			local at = centre + Vector3.new(x, 0, z)
			local c = Instance.new("Model")
			c.Name = "Crystals"
			for k = 1, 4 do
				local h = RNG:NextNumber(2.5, 6)
				block(
					c,
					"Crystal",
					CFrame.new(at + Vector3.new(RNG:NextNumber(-1.5, 1.5), h / 2, RNG:NextNumber(-1.5, 1.5)))
						* CFrame.Angles(
							RNG:NextNumber(-0.3, 0.3),
							RNG:NextNumber(0, math.pi),
							RNG:NextNumber(-0.3, 0.3)
						),
					Vector3.new(1, h, 1),
					glows[((i + k) % #glows) + 1],
					Enum.Material.Glass
				).Transparency =
					0.2
			end
			c.Parent = decor
		end
	end
	-- a big crescent moon on the far side: a ring of balls, the inner side left open
	local moonAt = centre - toHub * 40 + Vector3.new(0, 16, 0)
	local moon = Instance.new("Model")
	moon.Name = "Moon"
	local side = toHub:Cross(Vector3.yAxis).Unit
	for k = 0, 10 do
		local a = math.rad(-110 + k * 22)
		local r = 9
		local p = moonAt + side * (math.cos(a) * r) + Vector3.yAxis * (math.sin(a) * r)
		ball(moon, "Moon", p, 5 - math.abs(k - 5) * 0.55, Color3.fromRGB(255, 240, 170), Enum.Material.Neon)
	end
	disc(moon, "Stand", centre - toHub * 40 + Vector3.new(0, 3, 0), 6, 1.2, Color3.fromRGB(60, 50, 80))
	moon.Parent = decor
	-- star specks on the ground
	for _ = 1, 50 do
		local x, z = spot(6, 70, {})
		if x then
			local s = ball(
				decor,
				"Speck",
				centre + Vector3.new(x, 0.2, z),
				0.5,
				glows[RNG:NextInteger(1, #glows)],
				Enum.Material.Neon
			)
			s.CanCollide = false
		end
	end
	model.Parent = parent
	return model
end

-- New cloud templates: copies of the Rainy part template (body, puffs, face)
-- recoloured, drops removed, and one small mark each (D25).
local function cloudTemplates()
	local clouds = Templates.Clouds
	local base = clouds:FindFirstChild("Rainy")
	assert(base, "Templates/Clouds/Rainy is missing")
	local looks = {
		CottonCandy = {
			body = Color3.fromRGB(255, 196, 228),
			puff = Color3.fromRGB(255, 220, 238),
			mark = "stick",
		},
		Bubblegum = {
			body = Color3.fromRGB(196, 240, 226),
			puff = Color3.fromRGB(220, 250, 240),
			mark = "bubble",
		},
		MoonCloud = {
			body = Color3.fromRGB(180, 190, 255),
			puff = Color3.fromRGB(205, 212, 255),
			mark = "moon",
		},
		StarPuff = {
			body = Color3.fromRGB(255, 226, 120),
			puff = Color3.fromRGB(255, 238, 160),
			mark = "star",
		},
	}
	local slot = { CottonCandy = 1, Bubblegum = 2, MoonCloud = 3, StarPuff = 4 }
	for id, look in looks do
		local old = clouds:FindFirstChild(id)
		if old then
			old:Destroy()
		end
		local m = base:Clone()
		m.Name = id
		m:PivotTo(base:GetPivot() * CFrame.new(0, 0, -12 * slot[id])) -- its own spot on the shelf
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
		if look.mark == "stick" then
			add(
				"Stick",
				body.CFrame * CFrame.new(0, -body.Size.Y / 2 - 1.5, 0),
				Vector3.new(0.4, 3, 0.4),
				Color3.fromRGB(255, 252, 240)
			)
		elseif look.mark == "bubble" then
			local b = add(
				"Bubble",
				top * CFrame.new(1.5, 0.8, 0),
				Vector3.one * 2.2,
				Color3.fromRGB(255, 150, 200),
				Enum.PartType.Ball,
				Enum.Material.Glass
			)
			b.Transparency = 0.35
		elseif look.mark == "moon" then
			for k = 0, 4 do
				local a = math.rad(-80 + k * 40)
				add(
					"Moon",
					top * CFrame.new(math.cos(a) * 1.2, 1.2 + math.sin(a) * 1.2, 0),
					Vector3.one * (0.9 - math.abs(k - 2) * 0.15),
					Color3.fromRGB(255, 240, 170),
					Enum.PartType.Ball,
					Enum.Material.Neon
				)
			end
		elseif look.mark == "star" then
			for k = 0, 4 do
				add(
					"Star",
					top
						* CFrame.new(0, 1.2, 0)
						* CFrame.Angles(0, 0, math.rad(k * 72))
						* CFrame.new(0, 0.7, 0),
					Vector3.new(0.5, 1.4, 0.3),
					Color3.fromRGB(255, 210, 60),
					nil,
					Enum.Material.Neon
				)
			end
		end
		m.Parent = clouds
	end
end

-- go: replace what this tool built before, then build
local worlds = folderIn(World, "Worlds")
local portals = folderIn(World, "Portals")
for _, name in { "CandySky", "StarryNight" } do
	local old = worlds:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local oldPortal = portals:FindFirstChild(name)
	if oldPortal then
		oldPortal:Destroy()
	end
end
local candy = candySky(worlds)
local starry = starryNight(worlds)
-- hub portals at clear spots on the shared island's edge, facing outward
portal(
	portals,
	"CandySky",
	Vector3.new(-46, GROUND_Y, 0),
	Vector3.new(-1, 0, 0),
	Color3.fromRGB(255, 160, 210)
)
portal(
	portals,
	"StarryNight",
	Vector3.new(54, GROUND_Y, 0),
	Vector3.new(1, 0, 0),
	Color3.fromRGB(150, 170, 255)
)
cloudTemplates()

local function count(m)
	local n = 0
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end
print(
	string.format(
		"[BuildWorlds] CandySky %d parts, StarryNight %d parts, portals %d parts",
		count(candy),
		count(starry),
		count(portals)
	)
)
return { CandySky = count(candy), StarryNight = count(starry), Portals = count(portals) }

--!strict
-- Builds the Cloud Kingdom on a home island (D46 to D51, Emile approved
-- 2026-12-14): one castle piece per island level from KingdomConfig.Pieces,
-- each drawn in its chosen style's roof shape and the castle's colours.
-- Stand-in shapes until Codex's modular kit: a Model at
-- Templates/Kingdom/<PieceId> (pivot at its ground centre, front facing the
-- home centre) replaces a stand-in with no code change. Its parts are
-- recoloured by name: "Wall*", "Roof*" and "Trim*"; a child named
-- Roof_Cone, Roof_Dome, Roof_Puff or Roof_Flat is kept only for the style
-- that wants that roof. Server only; everything sits in <home>/Kingdom.
--
-- Each piece's frame stands at its spot on the ground with -Z facing the
-- home centre, so +Z runs outward and X runs along the castle walls.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Kingdom = require(Shared:WaitForChild("Kingdom"))
local KingdomConfig = require(Shared.Config:WaitForChild("KingdomConfig"))
local Assets = require(script.Parent:WaitForChild("Assets"))

local KingdomBuilder = {}

export type Look = { wall: { number }, roof: { number }, trim: { number }, roofShape: string }

local cfg = KingdomConfig :: any
local WATER = Color3.fromRGB(110, 200, 255)
local INK = Color3.fromRGB(60, 50, 80)
local GLOW = Color3.fromRGB(255, 220, 120)

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- A small part factory bound to one piece's frame, colours and folder.
local function maker(frame: CFrame, look: Look, parent: Instance)
	local self = {}
	local colours = { wall = rgb(look.wall), roof = rgb(look.roof), trim = rgb(look.trim) }
	local count = 0

	local function part(
		name: string,
		shape: Enum.PartType,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		extra: { [string]: any }?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Shape = shape
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanQuery = false
		p.CanTouch = false
		for k, v in extra or {} do
			(p :: any)[k] = v
		end
		p.Parent = parent
		count += 1
		return p
	end

	-- a block centred at local (x, y, z)
	function self.block(
		name: string,
		role: string,
		w: number,
		h: number,
		dz: number,
		x: number,
		y: number,
		z: number,
		extra: { [string]: any }?
	): Part
		local color = (colours :: any)[role] or INK
		return part(
			name,
			Enum.PartType.Block,
			Vector3.new(w, h, dz),
			frame * CFrame.new(x, y, z),
			color,
			extra
		)
	end

	-- a standing cylinder with its base at local (x, y, z)
	function self.cyl(
		name: string,
		role: string,
		d: number,
		h: number,
		x: number,
		y: number,
		z: number,
		extra: { [string]: any }?
	): Part
		local color = (colours :: any)[role] or INK
		local cf = frame * CFrame.new(x, y + h / 2, z) * CFrame.Angles(0, 0, math.rad(90))
		return part(name, Enum.PartType.Cylinder, Vector3.new(h, d, d), cf, color, extra)
	end

	function self.ball(
		name: string,
		role: string,
		d: number,
		x: number,
		y: number,
		z: number,
		extra: { [string]: any }?
	): Part
		local color = (colours :: any)[role] or INK
		return part(name, Enum.PartType.Ball, Vector3.one * d, frame * CFrame.new(x, y, z), color, extra)
	end

	function self.colour(
		c: Color3,
		name: string,
		shape: Enum.PartType,
		size: Vector3,
		local_: CFrame,
		extra: { [string]: any }?
	): Part
		return part(name, shape, size, frame * local_, c, extra)
	end

	-- the style's roof on a round top of diameter `d` whose top is at local y
	function self.roof(d: number, x: number, y: number, z: number)
		local shape = look.roofShape
		if shape == "Dome" then
			self.ball("Roof", "roof", d * 1.05, x, y, z)
		elseif shape == "Puff" then
			self.ball("Roof", "roof", d * 0.9, x, y + d * 0.2, z)
			self.ball("Roof", "roof", d * 0.6, x - d * 0.3, y + d * 0.05, z)
			self.ball("Roof", "roof", d * 0.6, x + d * 0.3, y + d * 0.05, z)
		elseif shape == "Flat" then
			self.cyl("Trim", "trim", d * 1.15, 0.8, x, y, z)
			for i = 0, 3 do
				local a = i * math.pi / 2 + math.pi / 4
				self.block(
					"Trim",
					"trim",
					d * 0.28,
					1.2,
					d * 0.28,
					x + math.cos(a) * d * 0.42,
					y + 1.4,
					z + math.sin(a) * d * 0.42
				)
			end
		else -- "Cone": stepped cylinders read as a cone from afar
			self.cyl("Roof", "roof", d * 1.15, d * 0.35, x, y, z)
			self.cyl("Roof", "roof", d * 0.75, d * 0.4, x, y + d * 0.35, z)
			self.cyl("Roof", "roof", d * 0.4, d * 0.45, x, y + d * 0.75, z)
			self.ball("Trim", "trim", d * 0.22, x, y + d * 1.25, z)
		end
	end

	-- a round tower: body, a trim band, and the style's roof
	function self.tower(d: number, h: number, x: number, y: number, z: number)
		self.cyl("Wall", "wall", d, h, x, y, z)
		self.cyl("Trim", "trim", d * 1.12, 1, x, y + h - 1, z)
		self.roof(d, x, y + h, z)
	end

	function self.count(): number
		return count
	end
	return self
end

-- A pitched roof of two wedges over a box `w` wide and `dz` deep, ridge along Z.
local function gable(m: any, w: number, dz: number, rise: number, y: number, z: number)
	local half = w / 2
	m.colour(
		rgb({ 0, 0, 0 }), -- recoloured just below
		"Roof",
		Enum.PartType.Wedge,
		Vector3.new(dz, rise, half),
		CFrame.new(-half / 2, y + rise / 2, z) * CFrame.Angles(0, math.rad(90), 0)
	)
	m.colour(
		rgb({ 0, 0, 0 }),
		"Roof",
		Enum.PartType.Wedge,
		Vector3.new(dz, rise, half),
		CFrame.new(half / 2, y + rise / 2, z) * CFrame.Angles(0, math.rad(-90), 0)
	)
end

local BUILD: { [string]: (m: any, look: Look, ctx: any) -> () } = {}

-- Level 1: the keep, with an open arch through the middle so the walk to the
-- gate behind it stays clear (10 studs wide, 12 high).
BUILD.Keep = function(m, _look, _ctx)
	m.block("Wall", "wall", 8, 16, 22, -9, 8, 0)
	m.block("Wall", "wall", 8, 16, 22, 9, 8, 0)
	m.block("Wall", "wall", 10, 4, 22, 0, 14, 0)
	m.block("Trim", "trim", 27, 1.2, 23, 0, 16.6, 0)
	m.block("Trim", "trim", 10.6, 1, 0.6, 0, 11.6, -11.2) -- the arch's lintel, facing home
	m.colour(
		GLOW,
		"Window",
		Enum.PartType.Block,
		Vector3.new(2, 3, 0.3),
		CFrame.new(-9, 10, -11.1),
		{ Material = Enum.Material.Neon }
	)
	m.colour(
		GLOW,
		"Window",
		Enum.PartType.Block,
		Vector3.new(2, 3, 0.3),
		CFrame.new(9, 10, -11.1),
		{ Material = Enum.Material.Neon }
	)
	for _, c in { { -13, -11 }, { 13, -11 }, { -13, 11 }, { 13, 11 } } do
		m.tower(6, 21, c[1], 0, c[2])
	end
end

-- Level 7: a tall weather spire at the keep's back, with a vane on top.
BUILD.Spire = function(m, _look, _ctx)
	m.tower(5, 34, 0, 0, 14)
	m.block("Trim", "trim", 0.4, 3, 0.4, 0, 34 + 5 * 1.4, 14)
	m.block("Trim", "trim", 4, 0.4, 0.4, 0, 34 + 5 * 1.4 + 1.2, 14)
end

-- Level 10: the crown keep, a second storey on the keep with four spires and a glowing throne window.
BUILD.Crown = function(m, _look, _ctx)
	m.block("Wall", "wall", 18, 10, 16, 0, 22.2, 0)
	m.block("Trim", "trim", 19, 1, 17, 0, 27.7, 0)
	for _, c in { { -8, -7 }, { 8, -7 }, { -8, 7 }, { 8, 7 } } do
		m.tower(3.6, 8, c[1], 28.2, c[2])
	end
	m.roof(10, 0, 28.2, 0)
	m.colour(
		GLOW,
		"Throne",
		Enum.PartType.Block,
		Vector3.new(5, 6, 0.3),
		CFrame.new(0, 22, -8.1),
		{ Material = Enum.Material.Neon }
	)
end

-- Level 2: the gatehouse on the front walk, two towers and an arch (the Cloud Nursery's tower wears a cloud).
BUILD.Gatehouse = function(m, _look, _ctx)
	m.tower(8, 18, -8, 0, 0)
	m.tower(8, 18, 8, 0, 0)
	m.block("Wall", "wall", 8.4, 5, 6, 0, 15.5, 0)
	m.block("Trim", "trim", 9, 1, 6.6, 0, 18.4, 0)
	m.ball("Nest", "wall", 4, -8, 18 + 8 * 1.6, 0, { Color = Color3.fromRGB(250, 250, 255) })
end

-- Level 3: walls round the courtyard, open at every gate walk, with a turret at each end.
BUILD.Walls = function(_m, _look, ctx)
	local r = cfg.WallRadius
	local gapAngle = math.deg(math.asin(cfg.WallGap / r))
	-- `ctx.toWorld(angle, d)` gives a local frame at that spot (see build)
	for i = 0, 5 do
		local from = i * 60 + gapAngle
		local to = (i + 1) * 60 - gapAngle
		local steps = 3
		for s = 0, steps - 1 do
			local a0 = from + (to - from) * s / steps
			local a1 = from + (to - from) * (s + 1) / steps
			local mid = (a0 + a1) / 2
			local chord = 2 * r * math.sin(math.rad(a1 - a0) / 2) + 0.6
			local f = ctx.frameAt(mid, r)
			ctx.partAt(f, "Wall", "wall", Vector3.new(chord, 8, 2.6), CFrame.new(0, 4, 0))
			ctx.partAt(f, "Trim", "trim", Vector3.new(chord, 1, 3.4), CFrame.new(0, 8.5, 0))
		end
		for _, a in { from, to } do
			-- the gatehouse covers the front walk (180) once it stands; skip turrets there
			if not (ctx.has("Gatehouse") and math.abs(((a - 180 + 540) % 360) - 180) < gapAngle + 1) then
				ctx.towerAt(ctx.frameAt(a, r), 4.4, 11)
			end
		end
	end
end

-- Level 3: the lookout tower on the walls, a telescope on its roof.
BUILD.Lookout = function(m, _look, _ctx)
	m.tower(9, 26, 0, 0, 0)
	m.cyl("Telescope", "trim", 1.2, 4, 3.4, 26 + 9 * 1.6, 0)
end

-- Level 4: the stable wing, a long hall with a pitched roof and a wide door.
BUILD.Stable = function(m, _look, _ctx)
	m.block("Wall", "wall", 18, 9, 12, 0, 4.5, 0)
	m.block("Trim", "trim", 19, 0.8, 13, 0, 9.2, 0)
	gable(m, 19, 13, 5, 9.6, 0)
	m.block("Door", "", 5, 6, 0.4, 0, 3, -6.1, { Color = Color3.fromRGB(150, 105, 70) })
end

-- Level 5: the fountain moat. Its water is the Fluff Pond (a part named Pond).
BUILD.Moat = function(m, _look, _ctx)
	m.cyl("Rim", "trim", 16, 1.4, 0, 0, 0)
	m.colour(
		WATER,
		"Pond",
		Enum.PartType.Cylinder,
		Vector3.new(0.4, 14, 14),
		CFrame.new(0, 1.3, 0) * CFrame.Angles(0, 0, math.rad(90)),
		{
			Material = Enum.Material.Glass,
			Transparency = 0.2,
			CanCollide = false,
		}
	)
	m.cyl("Wall", "wall", 2, 5, 0, 0, 0)
	m.colour(
		WATER,
		"Spray",
		Enum.PartType.Ball,
		Vector3.one * 2.6,
		CFrame.new(0, 5.6, 0),
		{ Material = Enum.Material.Neon, Transparency = 0.3, CanCollide = false }
	)
end

-- Level 6: the sky drawbridge on the front walk, with two chain posts.
BUILD.Drawbridge = function(m, _look, _ctx)
	m.block("Deck", "", 9, 0.8, 16, 0, 0.3, 0, { Color = Color3.fromRGB(196, 150, 104) })
	for _, x in { -5, 5 } do
		m.block("Post", "trim", 1, 6, 1, x, 3, -7)
		m.block("Chain", "trim", 0.3, 0.3, 14, x, 5.5, 0)
	end
end

-- Level 8: the upper terrace, a raised round deck with steps and a little dome.
BUILD.Terrace = function(m, _look, _ctx)
	m.cyl("Wall", "wall", 18, 8, 0, 0, 0)
	m.cyl("Trim", "trim", 19, 1, 0, 8, 0)
	for i, h in { 2, 4, 6 } do
		m.block("Step", "trim", 5, h, 2.4, 0, h / 2, -9 - (4 - i) * 2.4 + 2.4)
	end
	for _, c in { { -4, -4 }, { 4, -4 }, { -4, 4 }, { 4, 4 } } do
		m.cyl("Pillar", "wall", 0.8, 6, c[1], 9, c[2])
	end
	m.roof(11, 0, 15, 0)
end

-- Level 9: the workshop wing, with a chimney and a big gear on its front.
BUILD.Workshop = function(m, _look, _ctx)
	m.block("Wall", "wall", 14, 10, 12, 0, 5, 0)
	m.block("Trim", "trim", 15, 0.8, 13, 0, 10.2, 0)
	gable(m, 15, 13, 4.5, 10.6, 0)
	m.cyl("Chimney", "trim", 2.2, 6, 4.5, 10.6, 3)
	m.colour(
		GLOW,
		"Gear",
		Enum.PartType.Cylinder,
		Vector3.new(0.6, 5, 5),
		CFrame.new(0, 6, -6.3) * CFrame.Angles(0, math.rad(90), 0),
		{ Material = Enum.Material.Neon }
	)
end

-- Codex's piece, recoloured by part name, keeping only the roof the style wants.
local function buildArt(pieceId: string, frame: CFrame, look: Look, parent: Instance): boolean
	local path = "Kingdom/" .. pieceId
	if not Assets.template(path) then
		return false
	end
	local art = Assets.clone(path)
	if not art then
		return false
	end
	for _, child in art:GetChildren() do
		local roof = string.match(child.Name, "^Roof_(%a+)$")
		if roof and roof ~= look.roofShape then
			child:Destroy()
		end
	end
	for _, d in art:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanTouch = false
			local role = string.match(d.Name, "^(%a-)%d*$")
			if role == "Wall" then
				d.Color = rgb(look.wall)
			elseif role == "Roof" then
				d.Color = rgb(look.roof)
			elseif role == "Trim" then
				d.Color = rgb(look.trim)
			end
		end
	end
	art:PivotTo(frame)
	art.Parent = parent
	return true
end

-- Builds the castle for an island of `level` round `centre` (its home top),
-- `front` the way the spawn faces. `lookOf(pieceId)` gives a piece's colours
-- and roof. Returns the number of parts used.
function KingdomBuilder.build(
	model: Model,
	centre: Vector3,
	front: Vector3,
	level: number,
	lookOf: (string) -> Look
): number
	local old = model:FindFirstChild("Kingdom")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Kingdom"
	local flat = Vector3.new(front.X, 0, front.Z).Unit
	local outward = -flat
	local right = Vector3.new(-outward.Z, 0, outward.X)
	local built: { [string]: boolean } = {}
	for _, p in Kingdom.pieces(cfg, level) do
		built[p.id] = true
	end
	local function frameAt(angle: number, d: number): CFrame
		local a = math.rad(angle)
		local at = centre + (outward * math.cos(a) + right * math.sin(a)) * d
		if d < 0.01 then
			return CFrame.lookAt(at, at - outward)
		end
		-- -Z faces the centre
		return CFrame.lookAt(at, Vector3.new(centre.X, at.Y, centre.Z))
	end
	local used = 0
	for _, p in Kingdom.pieces(cfg, level) do
		local look = lookOf(p.id)
		local holder = Instance.new("Model")
		holder.Name = p.id
		holder:SetAttribute("PieceId", p.id)
		holder:SetAttribute("PieceName", p.name)
		if p.building then
			holder:SetAttribute("Building", p.building)
		end
		local frame = frameAt(p.angle, p.d)
		if not buildArt(p.id, frame, look, holder) then
			local m = maker(frame, look, holder)
			local ctx = {
				frameAt = frameAt,
				has = function(id: string): boolean
					return built[id] == true
				end,
				partAt = function(f: CFrame, name: string, role: string, size: Vector3, local_: CFrame)
					local mm = maker(f, look, holder)
					mm.block(name, role, size.X, size.Y, size.Z, local_.X, local_.Y, local_.Z)
				end,
				towerAt = function(f: CFrame, d: number, h: number)
					local mm = maker(f, look, holder)
					mm.tower(d, h, 0, 0, 0)
				end,
			}
			local build = BUILD[p.id]
			if build then
				build(m, look, ctx)
			end
			-- wedge roofs are made black above, then take the roof colour
			for _, d in holder:GetDescendants() do
				if d:IsA("BasePart") and d.Name == "Roof" and d.Shape == Enum.PartType.Wedge then
					d.Color = rgb(look.roof)
				end
			end
		end
		for _, d in holder:GetDescendants() do
			if d:IsA("BasePart") then
				used += 1
			end
		end
		holder.Parent = folder
	end
	folder.Parent = model
	return used
end

return KingdomBuilder

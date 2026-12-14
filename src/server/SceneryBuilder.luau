--!strict
-- Builds scenery props (Emile, 2026-12-14: "The islands shouldn't be bare and
-- empty"): where they stand comes from Scenery.luau, their stand-in looks from
-- SceneryShapes. A Codex model at Templates/Scenery/<kind> (pivot at the bottom
-- centre) replaces a kind's stand-in with no code change. Everything is
-- anchored, never queried or touched, and capped by a part budget for mobile
-- streaming. Server only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Scenery = require(Shared:WaitForChild("Scenery"))
local SceneryShapes = require(Shared:WaitForChild("SceneryShapes"))
local SceneryConfig = require(Shared.Config:WaitForChild("SceneryConfig"))
local Assets = require(script.Parent:WaitForChild("Assets"))

local SceneryBuilder = {}

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function newPart(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanQuery = false
	p.CanTouch = false
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

-- One stand-in prop; returns how many parts it used.
local function buildShape(
	pieces: { SceneryShapes.Piece },
	base: CFrame,
	scale: number,
	parent: Instance
): number
	for _, piece in pieces do
		local size = Vector3.new(piece.size[1], piece.size[2], piece.size[3]) * scale
		local cf = base * CFrame.new(piece.at[1] * scale, piece.at[2] * scale, piece.at[3] * scale)
		local shape = Enum.PartType.Block
		if piece.shape == "Ball" then
			shape = Enum.PartType.Ball
		elseif piece.shape == "Cylinder" then
			shape = Enum.PartType.Cylinder
			size = Vector3.new(size.Y, size.X, size.Z)
			cf *= CFrame.Angles(0, 0, math.rad(90))
		elseif piece.shape == "Disc" then
			shape = Enum.PartType.Cylinder
			size = Vector3.new(size.Z, size.Y, size.X)
			cf *= CFrame.Angles(0, math.rad(90), 0)
		end
		local big = math.max(size.X, size.Y, size.Z) >= 4
		newPart({
			Name = piece.shape,
			Shape = shape,
			Size = size,
			CFrame = cf,
			Color = rgb(SceneryShapes.COLORS[piece.color] or SceneryShapes.COLORS.White),
			Material = if piece.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			Transparency = piece.transparency or 0,
			CanCollide = piece.solid == true,
			CastShadow = big and not piece.neon,
		}, parent)
	end
	return #pieces
end

-- Codex's model for `kind`, placed and anchored; returns its part count, or nil.
local function buildArt(kind: string, base: CFrame, scale: number, parent: Instance): number?
	local path = "Scenery/" .. kind
	if not Assets.template(path) then
		return nil
	end
	local art = Assets.clone(path)
	if not art then
		return nil
	end
	local n = 0
	for _, d in art:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanQuery = false
			d.CanTouch = false
			n += 1
		end
	end
	if scale ~= 1 then
		art:ScaleTo(scale)
	end
	art:PivotTo(base)
	art.Parent = parent
	return n
end

-- Builds `props` standing on height `groundY` into `parent`, stopping at
-- `maxParts`. Returns the parts used.
function SceneryBuilder.props(
	props: { Scenery.Prop },
	groundY: number,
	parent: Instance,
	maxParts: number
): number
	local used = 0
	for _, prop in props do
		local pieces = SceneryShapes.Kinds[prop.kind]
		if pieces then
			if used + #pieces > maxParts then
				break
			end
			local model = Instance.new("Model")
			model.Name = prop.kind
			local base = CFrame.new(prop.x, groundY, prop.z) * CFrame.Angles(0, math.rad(prop.yaw), 0)
			used += buildArt(prop.kind, base, prop.scale, model) or buildShape(
				pieces,
				base,
				prop.scale,
				model
			)
			model.Parent = parent
		end
	end
	return used
end

-- A flat path along each lane, from its `from` to its `to`, on `groundY`.
function SceneryBuilder.paths(
	lanes: { Scenery.Lane },
	width: number,
	groundY: number,
	parent: Instance
): number
	for i, l in lanes do
		local len = l.to - l.from
		local mid =
			Vector3.new(l.x + l.dx * (l.from + len / 2), groundY + 0.06, l.z + l.dz * (l.from + len / 2))
		newPart({
			Name = "Path_" .. i,
			Size = Vector3.new(width, 0.2, len),
			CFrame = CFrame.lookAt(mid, mid + Vector3.new(l.dx, 0, l.dz)),
			Color = rgb(SceneryShapes.COLORS.Path),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
		}, parent)
	end
	return #lanes
end

-- A shared random source for a seed, as Scenery wants it.
function SceneryBuilder.source(seed: number): () -> number
	local rng = Random.new(seed)
	return function()
		return rng:NextNumber()
	end
end

-- The Scenery.scatter params from SceneryConfig plus this island's own land,
-- keep-outs, lanes and counts.
function SceneryBuilder.params(
	land: { Scenery.Circle },
	keepOut: { Scenery.Circle },
	lanes: { Scenery.Lane },
	clusters: number,
	props: number,
	taken: { Scenery.Prop }?
): Scenery.Params
	return {
		land = land,
		keepOut = keepOut,
		lanes = lanes,
		themes = SceneryConfig.Themes,
		gap = SceneryConfig.Gap,
		clusters = clusters,
		props = props,
		clusterRadius = SceneryConfig.ClusterRadius,
		edge = SceneryConfig.Edge,
		scale = SceneryConfig.Scale,
		tries = SceneryConfig.Tries,
		taken = taken,
	}
end

return SceneryBuilder

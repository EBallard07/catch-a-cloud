--!strict
-- Island maps (D32, PLAN.md section 27): each Sky World stands on its own
-- Codex map (Templates/Maps/<WorldId>) instead of the shared stand-in ground.
-- Runs once at start, before WorldService reads the worlds. A world with no
-- map, or a broken one, keeps its stand-in exactly as before.
--
-- The stand-in Top stays as the invisible floor (scripts can't set a mesh's
-- CollisionFidelity, and every critter, pad and portal already sits on it),
-- so the world's PrimaryPart, radius and cloud spots don't change.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapFit = require(Shared:WaitForChild("MapFit"))
local MapPaint = require(Shared:WaitForChild("MapPaint"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local Assets = require(script.Parent:WaitForChild("Assets"))

local WorldMaps = {}

local STAND_IN_HIDDEN = { "Layer1", "Layer2", "Layer3", "Layer4", "Rim" }

-- Drops the shared palette texture (its UVs cross many cells, which drew a
-- checkerboard) and gives the part its world's flat colour (D33).
local function paint(id: string, part: BasePart)
	local p = MapPaint.paint(id, part.Name)
	if not p then
		return
	end
	if part:IsA("MeshPart") then
		part.TextureID = ""
	end
	part.Color = Color3.fromRGB(p.color[1], p.color[2], p.color[3])
	local ok, material = pcall(function()
		return (Enum.Material :: any)[p.material]
	end)
	part.Material = if ok and material then material else Enum.Material.SmoothPlastic
	part.Transparency = p.transparency
end

local function hide(part: BasePart)
	part.Transparency = 1
	part.CastShadow = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

-- The world-space top of a part's bounding box (works for any rotation).
local function topY(part: BasePart): number
	local cf, s = part.CFrame, part.Size
	local half = (
		math.abs(cf.RightVector.Y) * s.X
		+ math.abs(cf.UpVector.Y) * s.Y
		+ math.abs(cf.LookVector.Y) * s.Z
	) / 2
	return cf.Position.Y + half
end

-- The cylinder's round face is across Y and Z (its axis is X).
local function floorDiameter(top: BasePart): number
	return math.min(top.Size.Y, top.Size.Z)
end

-- The first part whose name, without Blender's ".001" suffix, is `base`.
local function partNamed(root: Instance, base: string): BasePart?
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and MapFit.baseName(d.Name) == base then
			return d
		end
	end
	return nil
end

local function fit(id: string, model: Model, top: BasePart): string?
	local map = Assets.clone("Maps/" .. id)
	if not map then
		return "no copy"
	end
	local surface = partNamed(map, MapFit.surfaceName(id))
	if not surface then
		map:Destroy()
		return "has no part named " .. MapFit.surfaceName(id)
	end
	local size = map:GetExtentsSize()
	local scale = MapFit.scale(size.X, size.Z, floorDiameter(top))
	if not scale then
		map:Destroy()
		return "has no size"
	end
	map:ScaleTo(map:GetScale() * scale)

	-- turn the map's own gate toward the live home portal
	local pivot = model:GetPivot().Position
	local yaw = 0
	local mapGate = partNamed(map, "Gate")
	local portal = model:FindFirstChild("PortalHome")
	local liveGate = portal and portal:FindFirstChild("Gate")
	if mapGate and liveGate and liveGate:IsA("BasePart") then
		local m = mapGate.Position - map:GetPivot().Position
		local l = liveGate.Position - pivot
		yaw = MapFit.yaw(m.X, m.Z, l.X, l.Z)
	end
	map:PivotTo(CFrame.new(pivot) * CFrame.Angles(0, yaw, 0))
	map:PivotTo(map:GetPivot() + Vector3.new(0, MapFit.raise(topY(surface), topY(top)), 0))

	local floorTop = topY(top)
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanTouch = false
			paint(id, d)
			local role = MapFit.role(d.Name)
			if role == "hide" then
				hide(d)
			elseif role == "pass" or (d ~= surface and MapFit.isLow(topY(d), floorTop)) then
				d.CanCollide = false
				d.CanQuery = false
			end
		end
	end
	map.Name = "Map"
	map.Parent = model

	-- our own pieces win over decoration: critters stand on top of a prop
	-- they'd be buried in, and the portal, bounce cloud and spawn get room
	local critters = model.Parent and model.Parent.Parent
	critters = critters and critters:FindFirstChild("Critters")
	local here = critters and critters:FindFirstChild(id)
	if here then
		WorldMaps.lift(map, here:GetChildren())
	end
	local keep = {}
	for _, name in { "PortalHome", "BounceCloud", "Spawn" } do
		local thing = model:FindFirstChild(name)
		if thing then
			table.insert(keep, thing)
		end
	end
	WorldMaps.makeRoom(map, keep)

	-- the stand-in ground goes quiet; Top stays as the floor
	top.Transparency = 1
	top.CastShadow = false
	for _, name in STAND_IN_HIDDEN do
		local part = model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			hide(part)
		end
	end
	local decor = model:FindFirstChild("Decor")
	if decor then
		decor:Destroy() -- visual only (checked 2026-12-08: no tags, scripts or prompts)
	end
	return nil
end

-- Solid, visible map parts inside `thing`'s box (surface, rim and underside
-- excluded: they are the ground itself).
local function blockers(map: Model, thing: Instance): { BasePart }
	local cf: CFrame, size: Vector3
	if thing:IsA("Model") then
		cf, size = thing:GetBoundingBox()
	elseif thing:IsA("BasePart") then
		cf, size = thing.CFrame, thing.Size
	else
		return {}
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	local out = {}
	for _, part in workspace:GetPartBoundsInBox(cf, size * 0.8, params) do
		local base = string.lower(MapFit.baseName(part.Name))
		local ground = string.find(base, " surface$")
			or string.find(base, " rim$")
			or string.find(base, " underside$")
		if part.CanCollide and part.Transparency < 1 and not ground then
			table.insert(out, part)
		end
	end
	return out
end

-- Hides every map prop that would bury one of `things` (play pieces, the
-- portal): the game must stay playable. Returns the hidden parts' names.
function WorldMaps.makeRoom(map: Model, things: { Instance }): { string }
	local hidden = {}
	for _, thing in things do
		for _, part in blockers(map, thing) do
			hide(part)
			table.insert(hidden, part.Name)
		end
	end
	if #hidden > 0 then
		print(
			string.format(
				"[WorldMaps] %s: made room by hiding %s",
				map.Parent and map.Parent.Name or "?",
				table.concat(hidden, ", ")
			)
		)
	end
	return hidden
end

-- Lifts each critter that sits inside a solid map prop onto the prop's top
-- (a jump at most); a taller prop is hidden so the critter stays findable.
function WorldMaps.lift(map: Model, critters: { Instance })
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	for _, critter in critters do
		if critter:IsA("Model") and #blockers(map, critter) > 0 then
			local cf, size = critter:GetBoundingBox()
			local bottom = cf.Position.Y - size.Y / 2
			local from = Vector3.new(cf.Position.X, bottom + 120, cf.Position.Z)
			local hit = workspace:Raycast(from, Vector3.new(0, -240, 0), params)
			local rise = if hit then hit.Position.Y - bottom else 0
			if MapFit.canLift(rise) then
				critter:PivotTo(critter:GetPivot() + Vector3.new(0, rise, 0))
			else
				WorldMaps.makeRoom(map, { critter }) -- too high to reach: the prop goes
			end
		end
	end
end

-- Puts each world's map in place. Returns the ids that got one.
function WorldMaps.apply(worlds: Instance?): { string }
	local done = {}
	if not worlds then
		return done
	end
	for _, id in WorldConfig.Order do
		local model = worlds:FindFirstChild(id)
		local top = model and model:FindFirstChild("Top")
		if
			id ~= WorldConfig.Hub
			and model
			and model:IsA("Model")
			and top
			and top:IsA("BasePart")
			and not model:FindFirstChild("Map")
			and Assets.template("Maps/" .. id)
		then
			local problem = fit(id, model, top)
			if problem then
				warn("[Assets] Templates/Maps/" .. id .. " " .. problem .. "; keeping the stand-in ground")
			else
				table.insert(done, id)
			end
		end
	end
	return done
end

return WorldMaps

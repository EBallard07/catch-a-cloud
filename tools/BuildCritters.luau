--!nocheck
-- Builds the hidden critters (D25 slice B, PLAN.md section 20; D26 section 21) from parts
-- and places them on the islands, under Workspace/World/Critters/<worldId>.
-- Paste into Studio's command bar in Edit mode. It reads the list and looks
-- from ReplicatedStorage/Shared/Config/CritterConfig (synced by Rojo), so run
-- `rojo serve` first. Seeded: running it again rebuilds the same critters in
-- the same spots. Hand moves made after that belong in the snapshot.
--
-- Each critter faces -Z, stands with its pivot on the ground, and stays within
-- CritterConfig.MaxParts parts. Spots are on the island top, clear of other
-- parts, and next to something to hide behind when one is close.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Studio caches require() in Edit mode, so read a fresh copy of each module
-- (Rojo may have changed it since the last run)
local function fresh(module)
	return require(module:Clone())
end

local CritterConfig = fresh(ReplicatedStorage.Shared.Config.CritterConfig)
local WorldConfig = fresh(ReplicatedStorage.Shared.Config.WorldConfig)

-- Set ONLY to a list of world ids to rebuild just those worlds' critters and
-- keep the rest where they are (D26: the Meadow's six stay put); nil
-- rebuilds every world.
local ONLY = nil

local SEED = 2513
local SIZE = 1.2 -- every critter's overall size, before its own scale
local INK = Color3.fromRGB(45, 46, 66)
local GOLD = Color3.fromRGB(255, 210, 90)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local world = Workspace:WaitForChild("World")

-- one island: its top part, top-surface centre, radius and ground height
local function island(model)
	local top = model.PrimaryPart
	local ground = top.Position.Y + top.Size.X / 2 -- island tops are vertical cylinders
	return {
		model = model,
		top = top,
		centre = Vector3.new(top.Position.X, ground, top.Position.Z),
		radius = top.Size.Y / 2,
		ground = ground,
	}
end

-- each world's main island, then its small islands (Isle_1, Isle_2, ...)
local function islands()
	local out = {}
	for _, id in WorldConfig.Order do
		local model = if id == WorldConfig.Hub then world.Shared else world.Worlds:FindFirstChild(id)
		if model then
			local list = { island(model) }
			for n = 1, 9 do
				local isle = model:FindFirstChild("Isle_" .. n)
				if isle and isle.PrimaryPart then
					table.insert(list, island(isle))
				end
			end
			out[id] = list
		end
	end
	return out
end

local function part(model, class, shape, size, offset, color)
	local p = Instance.new(class)
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = offset
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = model
	return p
end

local function ball(model, d, x, y, z, color)
	return part(model, "Part", Enum.PartType.Ball, Vector3.one * d, CFrame.new(x, y, z), color)
end

local function block(model, size, cf, color)
	return part(model, "Part", Enum.PartType.Block, size, cf, color)
end

local function wedge(model, size, cf, color)
	return part(model, "WedgePart", nil, size, cf, color)
end

-- one critter at the origin, ground at y = 0, facing -Z
local function critter(def)
	local model = Instance.new("Model")
	model.Name = def.id
	local color = def.color
	local accent = def.accent
	local belly = color:Lerp(WHITE, 0.5)

	local body = ball(model, 1.8, 0, 0.9, 0, color)
	ball(model, 1.2, 0, 0.8, -0.45, belly)
	ball(model, 1.4, 0, 2.05, -0.25, color)
	ball(model, 0.55, 0, 1.85, -0.88, accent) -- muzzle or beak
	ball(model, 0.2, 0.26, 2.22, -0.86, INK)
	ball(model, 0.2, -0.26, 2.22, -0.86, INK)
	ball(model, 0.45, 0.45, 0.2, -0.65, accent)
	ball(model, 0.45, -0.45, 0.2, -0.65, accent)

	for _, side in { 1, -1 } do
		if def.ears == "long" then
			block(
				model,
				Vector3.new(0.3, 1.1, 0.18),
				CFrame.new(0.28 * side, 3.15, -0.25) * CFrame.Angles(0, 0, math.rad(-8 * side)),
				color
			)
		elseif def.ears == "round" then
			ball(model, 0.5, 0.5 * side, 2.62, -0.2, color)
		elseif def.ears == "point" then
			wedge(
				model,
				Vector3.new(0.18, 0.55, 0.45),
				CFrame.new(0.4 * side, 2.85, -0.2) * CFrame.Angles(0, math.rad(180), math.rad(-12 * side)),
				color
			)
		elseif def.ears == "tuft" then
			wedge(
				model,
				Vector3.new(0.15, 0.45, 0.3),
				CFrame.new(0.42 * side, 2.82, -0.15) * CFrame.Angles(0, math.rad(180), math.rad(-20 * side)),
				color
			)
		end
	end

	if def.extra == "tail" then
		ball(model, 0.55, 0, 0.95, 0.95, belly)
	elseif def.extra == "wings" then
		for _, side in { 1, -1 } do
			block(
				model,
				Vector3.new(0.15, 0.9, 1.1),
				CFrame.new(0.95 * side, 1.05, 0.05) * CFrame.Angles(0, 0, math.rad(12 * side)),
				color
			)
		end
	elseif def.extra == "horn" then
		wedge(
			model,
			Vector3.new(0.2, 0.6, 0.25),
			CFrame.new(0, 2.95, -0.55) * CFrame.Angles(0, math.rad(180), 0),
			GOLD
		)
	elseif def.extra == "shell" then
		ball(model, 1.9, 0, 1.05, 0.3, color:Lerp(BLACK, 0.25))
	end

	body.PivotOffset = CFrame.new(0, -0.9, 0) -- the pivot sits on the ground
	model.PrimaryPart = body
	model:ScaleTo(SIZE * def.scale)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("CritterId", def.id)
	assert(#model:GetChildren() <= CritterConfig.MaxParts, def.id .. " has too many parts")
	return model
end

-- a clear spot on the island top, near something to hide behind if possible
local function findSpot(island, rng, angle, others)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { island.top, world:FindFirstChild("Critters") }
	local fallback
	for try = 0, 59 do
		local a = angle + math.rad((try % 12) * 9) * (if try % 2 == 0 then 1 else -1)
		local d = island.radius * (0.42 + 0.4 * rng:NextNumber())
		local x = island.centre.X + math.cos(a) * d
		local z = island.centre.Z + math.sin(a) * d
		local ray = Workspace:Raycast(Vector3.new(x, island.ground + 60, z), Vector3.new(0, -120, 0))
		if ray and ray.Instance == island.top and math.abs(ray.Position.Y - island.ground) < 0.3 then
			local spot = Vector3.new(x, island.ground, z)
			local tooClose = false
			for _, other in others do
				if (other - spot).Magnitude < 16 then
					tooClose = true
				end
			end
			-- nothing inside the critter's own space
			local blocked = #Workspace:GetPartBoundsInBox(
				CFrame.new(spot + Vector3.new(0, 2, 0)),
				Vector3.new(4, 4, 4),
				overlap
			) > 0
			if not tooClose and not blocked then
				local near = #Workspace:GetPartBoundsInRadius(spot + Vector3.new(0, 2, 0), 7, overlap) > 0
				if near then
					return spot
				end
				fallback = fallback or spot
			end
		end
	end
	return fallback
end

local root = world:FindFirstChild("Critters")
if not root then
	root = Instance.new("Folder")
	root.Name = "Critters"
	root.Parent = world
end

local placed = {}
local report = {}
local all = islands()
for order, worldId in WorldConfig.Order do
	local list = all[worldId]
	if list and (ONLY == nil or table.find(ONLY, worldId)) then
		local old = root:FindFirstChild(worldId)
		if old then
			old:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = worldId
		folder.Parent = root
		local rng = Random.new(SEED + order * 101)
		local defs = {}
		for _, def in CritterConfig.List do
			if def.world == worldId then
				table.insert(defs, def)
			end
		end
		-- one critter on each small island, the rest on the main island (D26)
		local isles = #list - 1
		local onMain = #defs - math.min(isles, #defs)
		local others = {}
		for k, def in defs do
			local where = if k <= onMain then list[1] else list[1 + (k - onMain)]
			local angle = if k <= onMain
				then math.rad(k * (360 / onMain) + 15)
				else rng:NextNumber(0, math.pi * 2)
			local spot = findSpot(where, rng, angle, others)
			if spot then
				table.insert(others, spot)
				local model = critter(def)
				local facing = CFrame.lookAt(spot, Vector3.new(where.centre.X, spot.Y, where.centre.Z))
				model:PivotTo(facing)
				model.Parent = folder
				placed[#placed + 1] = def.id
			else
				table.insert(report, "no spot for " .. def.id)
			end
		end
	end
end
table.insert(report, 1, "placed " .. #placed .. " critters")
print(table.concat(report, "\n"))
return table.concat(report, "\n")

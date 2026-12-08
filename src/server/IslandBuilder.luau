--!strict
-- Builds a home island's extra land from its level (D27 S5). The land grows
-- outward, in a fan away from the shared island, so neighbouring homes never
-- touch: the gap between petals widens with distance from the hub. Soft grassy
-- blobs on rocky bottoms, one ring per level; level 5 adds a pond and a
-- waterfall, level 8 a second floating tier with a bridge, level 10 a little
-- Sky Palace. Seeded by the home's index, so an island looks the same on every
-- visit. Server only; everything sits in <home>/IslandGrowth.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))

local IslandBuilder = {}

local GRASS = Color3.fromRGB(118, 214, 120)
local GRASS_LIGHT = Color3.fromRGB(150, 228, 140)
local ROCK = Color3.fromRGB(176, 150, 128)
local WATER = Color3.fromRGB(110, 200, 255)
local STONE = Color3.fromRGB(245, 240, 232)
local ROOF = Color3.fromRGB(255, 150, 200)
local WOOD = Color3.fromRGB(196, 150, 104)

local TOP_RADIUS = 18 -- the home island's own top (a 36-stud cylinder)
local RING_STEP = 4.5 -- studs each level pushes the land outward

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
	part({
		Name = "Land",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, diameter, diameter),
		CFrame = CFrame.new(centre.X, top - height / 2, centre.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
	}, parent)
	part({
		Name = "Rock",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * diameter * 0.8,
		CFrame = CFrame.new(centre.X, top - height - diameter * 0.22, centre.Z),
		Color = ROCK,
		CanCollide = false,
		CastShadow = false,
	}, parent)
end

-- Where decor slot `n` sits on this island (D27 S5): the first two on the home
-- island's top, the rest spread over the grown land, nearest first. Pure maths
-- from the home's centre and its outward direction; used by IslandService.
function IslandBuilder.slotPosition(centre: Vector3, outward: Vector3, n: number): Vector3
	local right = Vector3.new(-outward.Z, 0, outward.X)
	if n <= 2 then
		local side = if n == 1 then -1 else 1
		return centre + outward * 10 + right * side * 9
	end
	local ring = math.floor((n - 3) / 3) -- three slots per step outward
	local k = (n - 3) % 3 - 1 -- -1, 0, 1 across the fan
	local d = TOP_RADIUS + 4 + ring * RING_STEP * 1.6
	local angle = k * math.rad(26)
	local dir = outward * math.cos(angle) + right * math.sin(angle)
	return centre + dir * d
end

-- Rebuilds the growth for `level` on a home model. `centre` is the top
-- surface centre, `front` the unit vector toward the shared island, `seed` the
-- home index. Returns the number of parts built.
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
	if level <= 1 then
		return 0
	end
	local folder = Instance.new("Folder")
	folder.Name = "IslandGrowth"
	local rng = Random.new(seed * 7919 + 13)
	local outward = -Vector3.new(front.X, 0, front.Z).Unit
	local right = Vector3.new(-outward.Z, 0, outward.X)
	local top = centre.Y
	for ring = 2, math.min(level, IslandConfig.MaxLevel) do
		local d = TOP_RADIUS + (ring - 1) * RING_STEP
		local spread = math.rad(28 + ring * 3)
		local count = IslandConfig.BlobsPerLevel
		for i = 1, count do
			local a = -spread + (i - 1) / (count - 1) * spread * 2 + rng:NextNumber(-0.05, 0.05)
			local dir = outward * math.cos(a) + right * math.sin(a)
			local pos = centre + dir * (d + rng:NextNumber(-1.5, 1.5))
			local colour = if (i + ring) % 2 == 0 then GRASS else GRASS_LIGHT
			blob(pos, rng:NextNumber(11, 15), top, colour, folder)
		end
	end
	local far = TOP_RADIUS + (math.min(level, IslandConfig.MaxLevel) - 1) * RING_STEP
	if level >= 5 then
		-- a pond with a waterfall pouring off the far edge
		local pond = centre + outward * (TOP_RADIUS + 3 * RING_STEP) + right * 9
		part({
			Name = "Pond",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, 9, 9),
			CFrame = CFrame.new(pond.X, top + 0.15, pond.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = WATER,
			Material = Enum.Material.Glass,
			Transparency = 0.2,
			CanCollide = false,
		}, folder)
		local edge = centre + outward * (far + 6) + right * 9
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
		local tier = centre + outward * (far + 4) - right * 10
		local tierTop = top + 10
		blob(tier, 22, tierTop, GRASS_LIGHT, folder)
		local foot = centre + outward * (far - 8) - right * 6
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
	return n
end

return IslandBuilder

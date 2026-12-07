--!strict
-- Builds the Phase 1 gray-box world from code: one floating home island, a
-- placeholder weather beacon and a spawn point. Final art replaces this in Phase 4.

local Workspace = game:GetService("Workspace")

local WorldService = {}

WorldService.IslandCenter = Vector3.new(0, 50, 0)
WorldService.IslandRadius = 70
-- island top surface is at center.Y + 2; the spawn pad sits on it
WorldService.SpawnPosition = WorldService.IslandCenter + Vector3.new(0, 5, 30)

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		(p :: any)[key] = value
	end
	return p
end

function WorldService.init()
	local folder = Instance.new("Folder")
	folder.Name = "World"
	folder.Parent = Workspace

	local c = WorldService.IslandCenter
	local r = WorldService.IslandRadius

	-- grass top (cylinder lies on its side by default, so rotate it upright)
	part({
		Name = "IslandTop",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(4, r * 2, r * 2),
		CFrame = CFrame.new(c) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(120, 205, 110),
		Parent = folder,
	})
	-- rocky underside, two stacked tapers for a chunky silhouette
	part({
		Name = "IslandRockUpper",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(10, r * 1.7, r * 1.7),
		CFrame = CFrame.new(c - Vector3.new(0, 7, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(150, 130, 110),
		CastShadow = false,
		Parent = folder,
	})
	part({
		Name = "IslandRockLower",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(12, r * 1.1, r * 1.1),
		CFrame = CFrame.new(c - Vector3.new(0, 17, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(130, 112, 96),
		CastShadow = false,
		Parent = folder,
	})

	-- placeholder weather beacon at the centre
	part({
		Name = "BeaconBase",
		Size = Vector3.new(10, 3, 10),
		CFrame = CFrame.new(c + Vector3.new(0, 3.5, 0)),
		Color = Color3.fromRGB(235, 225, 200),
		Parent = folder,
	})
	local beacon = part({
		Name = "BeaconTower",
		Size = Vector3.new(4, 16, 4),
		CFrame = CFrame.new(c + Vector3.new(0, 13, 0)),
		Color = Color3.fromRGB(255, 240, 190),
		Material = Enum.Material.Neon,
		CastShadow = false,
		Parent = folder,
	})
	local light = Instance.new("PointLight")
	light.Range = 24
	light.Brightness = 1.5
	light.Color = Color3.fromRGB(255, 230, 160)
	light.Parent = beacon

	-- a few gray-box garden plot markers (no garden logic in Phase 1)
	for i = 0, 5 do
		local angle = math.rad(i * 60 + 30)
		local pos = c + Vector3.new(math.cos(angle) * 40, 2.2, math.sin(angle) * 40)
		part({
			Name = "PlotMarker" .. i,
			Size = Vector3.new(10, 0.4, 10),
			CFrame = CFrame.new(pos),
			Color = Color3.fromRGB(150, 105, 70),
			CanCollide = false,
			CastShadow = false,
			Parent = folder,
		})
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	-- faces -Z: toward the starter cloud and the beacon
	spawn.CFrame = CFrame.new(WorldService.SpawnPosition - Vector3.new(0, 2.5, 0))
	spawn.Color = Color3.fromRGB(255, 250, 235)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Duration = 0
	spawn.Parent = folder

	-- safety net: anyone who falls off is respawned
	local killPlane = part({
		Name = "FallReset",
		Size = Vector3.new(2048, 1, 2048),
		CFrame = CFrame.new(0, -40, 0),
		Transparency = 1,
		CanCollide = false,
		Parent = folder,
	})
	killPlane.Touched:Connect(function(hit: BasePart)
		local humanoid = hit.Parent and hit.Parent:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Health = 0
		end
	end)
end

return WorldService

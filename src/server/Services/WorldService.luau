--!strict
-- Builds the gray-box world from code: the shared island with a placeholder
-- weather beacon, and small personal home islands around it (D9), each with a
-- spawn pad and garden plots. Hands one home island to each player while they
-- are in the server. Final art replaces this in Phase 4.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local GardenConfig = require(Shared.Config:WaitForChild("GardenConfig"))

local WorldService = {}

export type Home = {
	index: number,
	center: Vector3, -- top surface centre
	front: Vector3, -- unit vector from the home toward the shared island
	spawn: Vector3,
	model: Model,
	plots: { BasePart },
	sign: TextLabel,
}

local homes: { Home } = {}
local owners: { [Player]: Home } = {}
local assignedListeners: { (Player, Home) -> () } = {}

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

local function cylinder(
	name: string,
	center: Vector3,
	height: number,
	diameter: number,
	color: Color3,
	parent: Instance
)
	return part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, diameter, diameter),
		CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Parent = parent,
	})
end

local function buildHome(index: number, parent: Instance): Home
	local angle = (index - 1) / GardenConfig.HomeCount * math.pi * 2
	local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local right = Vector3.new(-outward.Z, 0, outward.X)
	local c = WorldService.IslandCenter
	local r = GardenConfig.HomeRadius
	local center = c + outward * GardenConfig.HomeRingRadius

	local model = Instance.new("Model")
	model.Name = "Home_" .. index
	model:SetAttribute("HomeIndex", index)
	model:SetAttribute("OwnerUserId", 0)
	-- streams in as one piece; the owner's own island never streams out (see assign)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	-- the top sits 0.05 above the shared island so the overlap doesn't flicker
	cylinder("Top", center + Vector3.new(0, 0.05, 0), 4, r * 2, Color3.fromRGB(140, 215, 120), model)
	local rock =
		cylinder("Rock", center - Vector3.new(0, 6, 0), 8, r * 1.6, Color3.fromRGB(150, 130, 110), model)
	rock.CastShadow = false
	model.PrimaryPart = model:FindFirstChild("Top") :: BasePart

	local surface = center + Vector3.new(0, 2.05, 0)
	local spawnPos = surface - outward * 9
	part({
		Name = "SpawnPad",
		Size = Vector3.new(6, 0.4, 6),
		CFrame = CFrame.new(spawnPos + Vector3.new(0, 0.2, 0)),
		Color = Color3.fromRGB(255, 250, 235),
		CanCollide = false,
		Parent = model,
	})

	-- owner sign on a post by the spawn pad
	local post = part({
		Name = "SignPost",
		Size = Vector3.new(0.6, 5, 0.6),
		CFrame = CFrame.new(spawnPos + right * 5 + Vector3.new(0, 2.5, 0)),
		Color = Color3.fromRGB(170, 125, 85),
		Parent = model,
	})
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(180, 40)
	billboard.StudsOffset = Vector3.new(0, 3.5, 0)
	billboard.MaxDistance = 50 -- far-away signs clutter the view
	billboard.Parent = post
	local sign = Instance.new("TextLabel")
	sign.Size = UDim2.fromScale(1, 1)
	sign.BackgroundTransparency = 1
	sign.Font = Enum.Font.FredokaOne
	sign.TextScaled = true
	sign.TextColor3 = Color3.fromRGB(255, 250, 238)
	sign.TextStrokeTransparency = 0.4
	sign.Text = "Free island"
	sign.Parent = billboard

	-- garden plots in two rows of three on the far side of the island
	local plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = model
	local plots = {}
	for i = 1, DataSchema.PLOT_COUNT do
		local row = (i - 1) // 3
		local col = (i - 1) % 3 - 1
		local pos = surface + outward * (3 + row * 7) + right * (col * 7)
		local plot = part({
			Name = "Plot_" .. i,
			Size = Vector3.new(5.5, 0.5, 5.5),
			CFrame = CFrame.lookAt(pos + Vector3.new(0, 0.25, 0), pos + Vector3.new(0, 0.25, 0) - outward),
			Color = Color3.fromRGB(150, 105, 70),
			CanCollide = false,
			Parent = plotsFolder,
		})
		plot:SetAttribute("PlotIndex", i)
		plots[i] = plot
	end

	model.Parent = parent
	return {
		index = index,
		center = surface,
		front = -outward,
		spawn = spawnPos,
		model = model,
		plots = plots,
		sign = sign,
	}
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

	-- home islands in a ring that overlaps the shared island's edge, so players
	-- walk straight between home and the shared sky
	local homesFolder = Instance.new("Folder")
	homesFolder.Name = "Homes"
	homesFolder.Parent = folder
	for i = 1, GardenConfig.HomeCount do
		table.insert(homes, buildHome(i, homesFolder))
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

-- The player's home island, if they have one this session.
function WorldService.getHome(player: Player): Home?
	return owners[player]
end

function WorldService.getHomes(): { Home }
	return homes
end

-- Calls `listener(player, home)` each time a player is given a home island.
function WorldService.onHomeAssigned(listener: (Player, Home) -> ())
	table.insert(assignedListeners, listener)
end

local function sendHome(player: Player, character: Model)
	local home = owners[player]
	if not home then
		return -- no free island: the player stays at the shared spawn
	end
	character:WaitForChild("HumanoidRootPart", 5)
	if character.Parent then
		local at = home.spawn + Vector3.new(0, 3, 0)
		character:PivotTo(CFrame.lookAt(at, at + home.front))
	end
end

local function assign(player: Player)
	for _, home in homes do
		if home.model:GetAttribute("OwnerUserId") == 0 then
			owners[player] = home
			home.model:SetAttribute("OwnerUserId", player.UserId)
			home.model.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
			home.model:AddPersistentPlayer(player)
			home.sign.Text = player.DisplayName .. "'s island"
			for _, listener in assignedListeners do
				task.spawn(listener, player, home)
			end
			return
		end
	end
	warn("[WorldService] no free home island for " .. player.Name .. "; set Max Players to " .. #homes)
end

local function release(player: Player)
	local home = owners[player]
	if not home then
		return
	end
	owners[player] = nil
	home.model:SetAttribute("OwnerUserId", 0)
	home.model:RemovePersistentPlayer(player)
	home.model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	home.sign.Text = "Free island"
	for _, plot in home.plots do
		local visual = plot:FindFirstChild("Visual")
		if visual then
			visual:Destroy()
		end
	end
end

function WorldService.start()
	local function added(player: Player)
		assign(player)
		player.CharacterAdded:Connect(function(character)
			sendHome(player, character)
		end)
		if player.Character then
			task.spawn(sendHome, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(added)
	for _, player in Players:GetPlayers() do
		task.spawn(added, player)
	end
	Players.PlayerRemoving:Connect(release)
end

return WorldService

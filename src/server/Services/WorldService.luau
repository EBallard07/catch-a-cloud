--!strict
-- Places the world from the Studio-built models (D12): the shared island and
-- the personal home islands around it (D9). Hands one home island to each
-- player while they are in the server. Only the invisible fall reset is made
-- in code, because it is gameplay safety, not art.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local GardenConfig = require(Shared.Config:WaitForChild("GardenConfig"))
local Assets = require(script.Parent.Parent:WaitForChild("Assets"))

local WorldService = {}

export type Home = {
	index: number,
	center: Vector3, -- top surface centre
	front: Vector3, -- unit vector from the home toward the shared island
	spawn: Vector3,
	model: Model,
	plots: { BasePart },
	sign: TextLabel?,
}

local homes: { Home } = {}
local owners: { [Player]: Home } = {}
local assignedListeners: { (Player, Home) -> () } = {}

WorldService.IslandCenter = Vector3.new(0, 50, 0) -- the shared island's pivot (top part centre)
WorldService.IslandRadius = 70
-- where the shared spawn puts players; replaced by the real spawn's position in init
WorldService.SpawnPosition = WorldService.IslandCenter + Vector3.new(0, 5, 30)

local function placeHome(index: number, parent: Instance): Home?
	local model = Assets.clone("Islands/Home")
	if not model then
		return nil
	end
	local angle = (index - 1) / GardenConfig.HomeCount * math.pi * 2
	local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
	-- the template's origin is its top surface; sit it 0.05 above the shared
	-- island's surface so the overlapping edge doesn't flicker
	local surface = WorldService.IslandCenter
		+ outward * GardenConfig.HomeRingRadius
		+ Vector3.new(0, 2.05, 0)
	model:PivotTo(CFrame.lookAt(surface, surface - outward)) -- -Z faces the shared island
	model.Name = "Home_" .. index
	model:SetAttribute("HomeIndex", index)
	model:SetAttribute("OwnerUserId", 0)
	-- streams in as one piece; the owner's own island never streams out (see assign)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local plots = {}
	local plotsFolder = model:FindFirstChild("Plots") :: Instance
	for i = 1, DataSchema.PLOT_COUNT do
		local plot = plotsFolder:FindFirstChild("Plot_" .. i) :: BasePart
		plot:SetAttribute("PlotIndex", i)
		plots[i] = plot
	end
	local pad = model:FindFirstChild("SpawnPad") :: BasePart
	local sign = model:FindFirstChild("OwnerLabel", true)

	model.Parent = parent
	return {
		index = index,
		center = surface,
		front = -outward,
		spawn = pad.Position,
		model = model,
		plots = plots,
		sign = if sign and sign:IsA("TextLabel") then sign else nil,
	}
end

function WorldService.init()
	local folder = Instance.new("Folder")
	folder.Name = "World"
	folder.Parent = Workspace

	local problems = Assets.check()
	for _, problem in problems do
		warn("[Assets] " .. problem)
	end

	local shared = Assets.clone("Islands/Shared")
	if shared then
		shared:PivotTo(CFrame.new(WorldService.IslandCenter))
		shared.Parent = folder
		local spawn = shared:FindFirstChild("Spawn")
		if spawn and spawn:IsA("BasePart") then
			WorldService.SpawnPosition = spawn.Position + Vector3.new(0, 2.5, 0)
		end
	else
		warn("[WorldService] the shared island model is missing; the world is not built")
	end

	-- home islands in a ring that overlaps the shared island's edge, so players
	-- walk straight between home and the shared sky
	local homesFolder = Instance.new("Folder")
	homesFolder.Name = "Homes"
	homesFolder.Parent = folder
	for i = 1, GardenConfig.HomeCount do
		local home = placeHome(i, homesFolder)
		if home then
			table.insert(homes, home)
		end
	end

	-- safety net: anyone who falls off is respawned
	local killPlane = Instance.new("Part")
	killPlane.Name = "FallReset"
	killPlane.Anchored = true
	killPlane.Size = Vector3.new(2048, 1, 2048)
	killPlane.CFrame = CFrame.new(0, -40, 0)
	killPlane.Transparency = 1
	killPlane.CanCollide = false
	killPlane.Parent = folder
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
			if home.sign then
				home.sign.Text = player.DisplayName .. "'s island"
			end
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
	if home.sign then
		home.sign.Text = "Free island"
	end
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

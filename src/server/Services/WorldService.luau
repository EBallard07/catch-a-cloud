--!strict
-- Finds the hand-placed world (D18): the shared island and the personal home
-- islands in Workspace/World, built and edited in Studio (D9, D12). Hands one
-- home island to each player while they are in the server. Nothing here
-- places art; moving an island in Edit mode moves it in the game.
-- Falling off an island sends the player home without dying (D21).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local FallCheck = require(Shared:WaitForChild("FallCheck"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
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
local fellListeners: { (Player) -> () } = {}
local fallPlane: BasePart? = nil
local fallLimiter = RateLimiter.new(1, 1) -- one return home per second per player

-- read from the placed shared island in init (its pivot is its top part's centre)
WorldService.IslandCenter = Vector3.new(0, 50, 0)
WorldService.IslandRadius = 70
-- where the shared spawn puts players; replaced by the real spawn's position in init
WorldService.SpawnPosition = WorldService.IslandCenter + Vector3.new(0, 5, 30)

-- half a part's footprint along a world direction
local function halfExtent(part: BasePart, dir: Vector3): number
	local cf = part.CFrame
	local s = part.Size
	return (
		math.abs(cf.RightVector:Dot(dir)) * s.X
		+ math.abs(cf.UpVector:Dot(dir)) * s.Y
		+ math.abs(cf.LookVector:Dot(dir)) * s.Z
	) / 2
end

-- Reads one placed home island; nil (the check has already said why) if it
-- lacks a part the game needs.
local function readHome(index: number, model: Model): Home?
	local pad = model:FindFirstChild("SpawnPad")
	local plotsFolder = model:FindFirstChild("Plots")
	if not (model.PrimaryPart and pad and pad:IsA("BasePart") and plotsFolder) then
		return nil
	end
	local plots = {}
	for i = 1, DataSchema.PLOT_COUNT do
		local plot = plotsFolder:FindFirstChild("Plot_" .. i)
		if not (plot and plot:IsA("BasePart")) then
			return nil
		end
		plot:SetAttribute("PlotIndex", i)
		plots[i] = plot
	end
	local pivot = model:GetPivot()
	-- face the shared island from wherever the home was placed, so a moved or
	-- rotated home still works
	local toShared = WorldService.IslandCenter - pivot.Position
	local flat = Vector3.new(toShared.X, 0, toShared.Z)
	local front = if flat.Magnitude > 1e-3 then flat.Unit else pivot.LookVector
	model:SetAttribute("HomeIndex", index)
	model:SetAttribute("OwnerUserId", 0)
	-- streams in as one piece; the owner's own island never streams out (see assign)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local sign = model:FindFirstChild("OwnerLabel", true)
	return {
		index = index,
		center = pivot.Position,
		front = front,
		spawn = pad.Position,
		model = model,
		plots = plots,
		sign = if sign and sign:IsA("TextLabel") then sign else nil,
	}
end

-- the fall reset from the place, or the old invisible plane if it is missing
-- (fall safety never depends on art)
local function fallReset(world: Instance): BasePart
	local part = world:FindFirstChild("FallReset")
	if part and part:IsA("BasePart") then
		return part
	end
	local plane = Instance.new("Part")
	plane.Name = "FallReset"
	plane.Anchored = true
	plane.Size = Vector3.new(2048, 1, 2048)
	plane.CFrame = CFrame.new(0, -40, 0)
	plane.Transparency = 1
	plane.CanCollide = false
	plane.Parent = world
	return plane
end

function WorldService.init()
	for _, problem in Assets.check() do
		warn("[Assets] " .. problem)
	end

	local world = Workspace:FindFirstChild("World")
	if not world then
		warn("[WorldService] Workspace/World is missing; the world is not built")
		world = Instance.new("Folder")
		world.Name = "World"
		world.Parent = Workspace
	end
	local world_ = world :: Instance

	local shared = world_:FindFirstChild("Shared")
	if shared and shared:IsA("Model") and shared.PrimaryPart then
		WorldService.IslandCenter = shared:GetPivot().Position
		WorldService.IslandRadius = halfExtent(shared.PrimaryPart, Vector3.xAxis)
		local spawn = shared:FindFirstChild("Spawn")
		if spawn and spawn:IsA("BasePart") then
			WorldService.SpawnPosition = spawn.Position + Vector3.new(0, 2.5, 0)
		end
	end

	-- every home placed in World/Homes, in index order
	local homesFolder = world_:FindFirstChild("Homes")
	if not homesFolder then
		homesFolder = Instance.new("Folder")
		homesFolder.Name = "Homes"
		homesFolder.Parent = world_
	end
	local found: { { index: number, model: Model } } = {}
	for _, child in (homesFolder :: Instance):GetChildren() do
		local index = tonumber(string.match(child.Name, "^Home_(%d+)$"))
		if index and child:IsA("Model") then
			table.insert(found, { index = index, model = child })
		end
	end
	table.sort(found, function(a, b)
		return a.index < b.index
	end)
	for _, entry in found do
		local home = readHome(entry.index, entry.model)
		if home then
			table.insert(homes, home)
		end
	end

	-- falling no longer kills (D21): the plane, and a height check in start()
	-- for falls fast enough to skip Touched, send the player home
	local plane = fallReset(world_)
	fallPlane = plane
	plane.Touched:Connect(function(hit: BasePart)
		local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
		if player then
			WorldService.returnHome(player)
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

-- Calls `listener(player)` each time a fall sends a player home.
function WorldService.onFell(listener: (Player) -> ())
	table.insert(fellListeners, listener)
end

-- Where a player stands after spawning or falling: their home pad facing the
-- shared island, or the shared spawn facing the island centre if they have no home.
local function homeCFrame(player: Player): CFrame
	local home = owners[player]
	if home then
		local at = home.spawn + Vector3.new(0, 3, 0)
		return CFrame.lookAt(at, at + home.front)
	end
	local at = WorldService.SpawnPosition
	local flat = (WorldService.IslandCenter - at) * Vector3.new(1, 0, 1)
	return CFrame.lookAt(at, at + (if flat.Magnitude > 1e-3 then flat.Unit else -Vector3.zAxis))
end

-- Moves the character home and tells its client, which owns the character's
-- physics, to do the same (and to turn the camera; with `fell`, to fade too).
local function sendHome(player: Player, character: Model, fell: boolean)
	local root = character:WaitForChild("HumanoidRootPart", 5)
	if not (character.Parent and root and root:IsA("BasePart")) then
		return
	end
	local target = homeCFrame(player)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(target)
	local event = Remotes.get("SentHome") :: RemoteEvent
	event:FireClient(player, target, fell)
end

-- Sends a fallen player home without dying, at most once a second.
function WorldService.returnHome(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid and humanoid.Health > 0) then
		return
	end
	if not fallLimiter:allow(player, os.clock()) then
		return
	end
	for _, listener in fellListeners do
		task.spawn(listener, player)
	end
	sendHome(player, character, true)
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
			sendHome(player, character, false)
		end)
		if player.Character then
			task.spawn(sendHome, player, player.Character, false)
		end
	end
	Players.PlayerAdded:Connect(added)
	for _, player in Players:GetPlayers() do
		task.spawn(added, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		release(player)
		fallLimiter:forget(player)
	end)

	-- height check: catches a fall fast enough to pass the plane between frames
	local sinceCheck = 0
	RunService.Heartbeat:Connect(function(dt)
		sinceCheck += dt
		local plane = fallPlane
		if sinceCheck < 0.25 or not plane then
			return
		end
		sinceCheck = 0
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and FallCheck.isBelow(root.Position.Y, plane.Position.Y) then
				WorldService.returnHome(player)
			end
		end
	end)
end

return WorldService

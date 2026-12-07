--!strict
-- The garden (D16): plant, assign a cloud, grow, harvest, on the player's
-- home island (D9). Remotes carry intent only; every call is rate limited,
-- needs a loaded save and a home island, and must come from near that island.
-- The rules live in the pure Garden module; this service applies them in one
-- DataService.update each and draws the plots for everyone to see.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Garden = require(Shared:WaitForChild("Garden"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local GardenConfig = require(Shared.Config:WaitForChild("GardenConfig"))
local PlantTypes = require(Shared.Config:WaitForChild("PlantTypes"))
local UpgradeConfig = require(Shared.Config:WaitForChild("UpgradeConfig"))
local Economy = require(Shared:WaitForChild("Economy"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local GardenService = {}

type Result = { ok: boolean, reason: string?, reward: number? }

local limiter = RateLimiter.new(4, 8) -- garden actions per second per player, burst
local DIRT = Color3.fromRGB(150, 105, 70)
local LOCKED = Color3.fromRGB(125, 125, 130)

-- Growth speed for this player; the growth upgrade raises it (D17).
local function growthSpeed(data: any): number
	return Economy.upgradeEffect(UpgradeConfig.growth, data.upgrades.growth, 1)
end

local function plotLabel(plot: any): string
	if not plot.unlocked then
		return "Locked"
	end
	local plant = plot.seed and PlantTypes[plot.seed]
	if not plant then
		return "Empty plot"
	end
	local cloud = plot.cloudUid and plot.cloudType
	if plot.growth >= 1 then
		return plant.displayName .. " ready!"
	elseif cloud ~= plant.weather then
		return string.format("%s needs a %s cloud", plant.displayName, plant.weather)
	end
	return string.format("%s %d%%", plant.displayName, math.floor(plot.growth * 100))
end

local function ball(name: string, size: number, color: Color3, cframe: CFrame, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.CFrame = cframe
	p.Parent = parent
	return p
end

-- Redraws the player's plots from their save.
function GardenService.render(player: Player)
	local home = WorldService.getHome(player)
	local data = DataService.read(player)
	if not home or not data then
		return
	end
	for i, part in home.plots do
		local plot = data.plots[i]
		local old = part:FindFirstChild("Visual")
		if old then
			old:Destroy()
		end
		local visual = Instance.new("Folder")
		visual.Name = "Visual"
		part.Color = if plot.unlocked then DIRT else LOCKED
		part.Transparency = if plot.unlocked then 0 else 0.4

		local top = part.CFrame + Vector3.new(0, part.Size.Y / 2, 0)
		local plant = plot.seed and PlantTypes[plot.seed]
		local cloud = plot.cloudUid and data.clouds[plot.cloudUid]
		if plant then
			local def = CloudTypes[plant.weather]
			local size = 0.8 + plot.growth * 2.4
			local sprout = ball("Plant", size, def.accent or DIRT, top + Vector3.new(0, size / 2, 0), visual)
			if plot.growth >= 1 then
				sprout.Material = Enum.Material.Neon
			end
		end
		if cloud then
			local def = CloudTypes[cloud.type]
			ball("Cloud", 2.2, def.color or Color3.new(1, 1, 1), top + Vector3.new(0, 6, 0), visual)
		end

		local billboard = Instance.new("BillboardGui")
		billboard.Size = UDim2.fromOffset(160, 34)
		billboard.StudsOffset = Vector3.new(0, 3.2, 0)
		billboard.MaxDistance = 60
		billboard.Adornee = part
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.FredokaOne
		text.TextScaled = true
		text.TextColor3 = Color3.fromRGB(255, 250, 238)
		text.TextStrokeTransparency = 0.4
		text.Text = plotLabel({
			unlocked = plot.unlocked,
			seed = plot.seed,
			growth = plot.growth,
			cloudUid = plot.cloudUid,
			cloudType = cloud and cloud.type,
		})
		text.Parent = billboard
		billboard.Parent = visual
		visual.Parent = part
	end
end

-- Shared checks for every garden remote. Returns a reason if refused.
local function refuse(player: Player): string?
	if not limiter:allow(player, os.clock()) then
		return "cooldown"
	end
	if not DataService.isLoaded(player) then
		return "not_ready"
	end
	local home = WorldService.getHome(player)
	if not home then
		return "no_home"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return "too_far"
	end
	if (root.Position - home.center).Magnitude > GardenConfig.InteractRange then
		return "too_far"
	end
	return nil
end

-- Runs one garden action in a single save update, then redraws.
local function act(player: Player, action: (data: any) -> (any, string?)): Result
	local why = refuse(player)
	if why then
		return { ok = false, reason = why }
	end
	local value, reason
	local written = DataService.update(player, function(data)
		value, reason = action(data)
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	GardenService.render(player)
	if not value then
		return { ok = false, reason = reason }
	end
	return { ok = true, reward = if type(value) == "number" then value else nil }
end

local function onPlantSeed(player: Player, plotIndex: any, plantId: any): Result
	local spent = 0
	local result = act(player, function(data)
		local before = data.currency
		local ok, reason = Garden.plant(data, plotIndex, plantId, PlantTypes, GardenConfig.FreeSeedHarvests)
		spent = before - data.currency
		return ok, reason
	end)
	local data = DataService.read(player)
	if result.ok and data then
		Telemetry.economy(
			player,
			"Sink",
			"Sunbeams",
			spent,
			data.currency,
			"Shop",
			"Seed_" .. tostring(plantId)
		)
	end
	return result
end

local function onAssignCloud(player: Player, plotIndex: any, assign: any): Result
	return act(player, function(data)
		return Garden.assign(data, plotIndex, assign, PlantTypes)
	end)
end

local function onHarvest(player: Player, plotIndex: any): Result
	local result = act(player, function(data)
		return Garden.harvest(data, plotIndex, PlantTypes, EconomyConfig.MaxBalance)
	end)
	local data = DataService.read(player)
	if result.ok and result.reward and data then
		Telemetry.economy(player, "Source", "Sunbeams", result.reward, data.currency, "Gameplay", "Harvest")
	end
	return result
end

-- True if any plot could grow right now (so idle gardens send nothing).
local function anyGrowing(data: any): boolean
	for _, plot in data.plots do
		if plot.seed and plot.cloudUid and plot.growth < 1 then
			return true
		end
	end
	return false
end

local function grow(player: Player, seconds: number)
	local data = DataService.read(player)
	if not data or not anyGrowing(data) then
		return
	end
	DataService.update(player, function(live)
		Garden.grow(live, seconds, PlantTypes, growthSpeed(live))
	end)
	GardenService.render(player)
end

function GardenService.start()
	local plantSeed = Remotes.get("PlantSeed") :: RemoteFunction
	plantSeed.OnServerInvoke = onPlantSeed
	local assignCloud = Remotes.get("AssignCloud") :: RemoteFunction
	assignCloud.OnServerInvoke = onAssignCloud
	local harvest = Remotes.get("Harvest") :: RemoteFunction
	harvest.OnServerInvoke = onHarvest

	-- offline growth (already capped at 2 h by DataService), then draw the garden
	DataService.onLoaded(function(player, offlineSeconds)
		if offlineSeconds > 0 then
			grow(player, offlineSeconds)
		end
		GardenService.render(player)
	end)
	WorldService.onHomeAssigned(function(player)
		GardenService.render(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)

	local last = os.clock()
	while true do
		task.wait(GardenConfig.TickSeconds)
		local now = os.clock()
		local dt = now - last
		last = now
		for _, player in Players:GetPlayers() do
			grow(player, dt)
		end
	end
end

return GardenService

--!strict
-- The garden (D16): plant, assign a cloud, grow, harvest, on the player's
-- home island (D9). Remotes carry intent only; every call is rate limited,
-- needs a loaded save and a home island, and must come from near that island.
-- The rules live in the pure Garden module; this service applies them in one
-- DataService.update each and draws the plots for everyone to see, using the
-- Studio-built plant and cloud models.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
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
local Assets = require(script.Parent.Parent:WaitForChild("Assets"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local IntroService = require(script.Parent:WaitForChild("IntroService"))

local GardenService = {}

type Result = { ok: boolean, reason: string?, reward: number?, giant: boolean? }

local wateredAt: { [Player]: { [number]: number } } = {} -- last watering per plot (D27 S4b)
local giantRng = Random.new()

local limiter = RateLimiter.new(4, 8) -- garden actions per second per player, burst
local PLANT_MIN_SCALE = 0.35 -- a fresh seedling
local PLANT_MAX_SCALE = 1.3 -- fully grown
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
	if plot.growth >= 1 then
		return plant.displayName .. " ready!"
	end
	-- catches and taps grow every plant now (D27 S4b), so no "needs a cloud" line
	return string.format("%s %d%%", plant.displayName, math.floor(plot.growth * 100))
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
		-- keep the plot's own colour from its model; tint it only while locked
		if part:GetAttribute("BaseColor") == nil then
			part:SetAttribute("BaseColor", part.Color)
		end
		part.Color = if plot.unlocked then part:GetAttribute("BaseColor") :: Color3 else LOCKED
		part.Transparency = if plot.unlocked then 0 else 0.4

		local top = part.CFrame * CFrame.new(0, part.Size.Y / 2, 0)
		local plant = plot.seed and PlantTypes[plot.seed]
		-- visitors' clients read these to offer "Water" on a growing plot (D27 S6)
		part:SetAttribute("Growing", plant ~= nil and plot.growth < 1)
		part:SetAttribute("PlantName", if plant then plant.displayName else nil)
		local cloud = plot.cloudUid and data.clouds[plot.cloudUid]
		-- plants and the plot's cloud are Studio-built models (D12); each redraw
		-- starts from a fresh clone, so the growth scale is always absolute
		local sprout = plant and Assets.clone("Plants/" .. plant.id)
		if plant and sprout then
			sprout:ScaleTo(PLANT_MIN_SCALE + plot.growth * (PLANT_MAX_SCALE - PLANT_MIN_SCALE))
			sprout:PivotTo(top)
			if plot.growth >= 1 and sprout.PrimaryPart then
				local glow = Instance.new("PointLight")
				glow.Color = CloudTypes[plant.weather].accent or Color3.new(1, 1, 1)
				glow.Range = 8
				glow.Brightness = 2
				glow.Parent = sprout.PrimaryPart
			end
			sprout.Parent = visual
		end
		local badge = cloud and Assets.clone("Clouds/" .. cloud.type)
		if badge then
			badge:ScaleTo(0.35)
			badge:PivotTo(top * CFrame.new(0, 6, 0))
			badge.Parent = visual
		end

		-- a readable pill that the plant and fence never hide (D27 S2b)
		local billboard = UiKit.nameTag(
			part,
			plotLabel({
				unlocked = plot.unlocked,
				seed = plot.seed,
				growth = plot.growth,
				cloudUid = plot.cloudUid,
				cloudType = cloud and DataSchema.weatherOf(cloud.type), -- weather (D25)
			}),
			{
				name = "PlotTag",
				width = 170,
				height = 38,
				offset = Vector3.new(0, 3.4, 0),
				maxDistance = 60,
				color = UiKit.Colors.Mint,
				parent = visual,
			}
		)
		-- locked plots show no label (the prompt says "Locked"), which keeps the view clear
		billboard.Enabled = plot.unlocked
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
	if result.ok then
		QuestService.record(player, "plant", nil, 1) -- Sky Quests (D24)
		IntroService.record(player, "plant", 1) -- guided opening (D27 S4b)
	end
	return result
end

local function onAssignCloud(player: Player, plotIndex: any, assign: any): Result
	return act(player, function(data)
		return Garden.assign(data, plotIndex, assign, PlantTypes)
	end)
end

local function onHarvest(player: Player, plotIndex: any): Result
	-- 1 in 8 harvests is a Giant plant that pays triple (D27 S4b); a free roll, never sold
	local giant = giantRng:NextNumber() < GardenConfig.GiantChance
	local result = act(player, function(data)
		return Garden.harvest(
			data,
			plotIndex,
			PlantTypes,
			EconomyConfig.MaxBalance,
			giant,
			GardenConfig.GiantMultiplier
		)
	end)
	if result.ok then
		result.giant = giant
	end
	local data = DataService.read(player)
	if result.ok and result.reward and data then
		Telemetry.economy(player, "Source", "Sunbeams", result.reward, data.currency, "Gameplay", "Harvest")
	end
	if result.ok then
		QuestService.record(player, "harvest", nil, 1) -- Sky Quests (D24)
		IntroService.record(player, "harvest", 1) -- guided opening (D27 S4b)
	end
	return result
end

-- Tapping a growing plant waters it (D27 S4b): a little growth, once per plant
-- every few seconds.
local function onWaterPlant(player: Player, plotIndex: any): Result
	if type(plotIndex) ~= "number" then
		return { ok = false, reason = "bad_plot" }
	end
	local times = wateredAt[player]
	if not times then
		times = {}
		wateredAt[player] = times
	end
	local clock = os.clock()
	if clock - (times[plotIndex] or -math.huge) < GardenConfig.WaterCooldown then
		return { ok = false, reason = "watered" }
	end
	local result = act(player, function(data)
		return Garden.water(data, plotIndex, PlantTypes, GardenConfig.WaterBoost)
	end)
	if result.ok then
		times[plotIndex] = clock
	end
	return result
end

-- Every catch grows the catcher's planted plots (D27 S4b): more when the caught
-- cloud brings the plant's weather. No range check: the catch already passed its own.
function GardenService.boost(player: Player, cloudType: string)
	if not DataService.isLoaded(player) then
		return
	end
	local grew: { number } = {}
	DataService.update(player, function(data)
		grew = Garden.boost(
			data,
			DataSchema.weatherOf(cloudType),
			PlantTypes,
			GardenConfig.CatchBoost,
			GardenConfig.CatchBoostMatch
		)
	end)
	if #grew > 0 then
		GardenService.render(player)
		local remote = Remotes.get("GardenBoost") :: RemoteEvent
		remote:FireClient(player, grew)
	end
end

-- True if any plot could grow right now (so idle gardens send nothing).
local function anyGrowing(data: any): boolean
	for _, plot in data.plots do
		if plot.seed and plot.growth < 1 and (plot.cloudUid or data.stats.harvests == 0) then
			return true -- the first plant grows with no cloud (D27 S4b)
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
		Garden.grow(live, seconds, PlantTypes, growthSpeed(live), GardenConfig.FirstPlantSeconds)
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
	local water = Remotes.get("WaterPlant") :: RemoteFunction
	water.OnServerInvoke = onWaterPlant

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
		wateredAt[player] = nil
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

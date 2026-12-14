--!strict
-- Island buildings with a live effect (D37, Emile approved option A on
-- 2026-12-11): the Cloud Nursery's free cloud, the Lookout Telescope's early
-- tip, the Weather Vane's storm warning, the Fluff Pond and the Sky Palace's
-- daily chest. Each one works only for an island
-- owner whose level has built it (Island.has). The pen buildings live in
-- PenService and Pens; the Vane's bigger storm reward in StormService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buildings = require(Shared:WaitForChild("Buildings"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local Economy = require(Shared:WaitForChild("Economy"))
local Island = require(Shared:WaitForChild("Island"))
local Pens = require(Shared:WaitForChild("Pens"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local BuildingConfig = require(Shared.Config:WaitForChild("BuildingConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local CloudService = require(script.Parent:WaitForChild("CloudService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local BuildingService = {}

local cfg = BuildingConfig :: any
local rng = Random.new()
local limiter = RateLimiter.new(2, 4)

-- Has this player's island built `id`?
function BuildingService.has(player: Player, id: string): boolean
	local data = DataService.read(player)
	return data ~= nil and Island.has(IslandConfig, data.island.level, id)
end

local function feed(player: Player, kind: string, ...: any)
	(Remotes.get("IslandFeed") :: RemoteEvent):FireClient(player, kind, ...)
end

-- Cloud Nursery: every `everySeconds` each owner with a Nursery gets one
-- cloud over their own island (never more than one out at a time).
local function nurseryTick(nextAt: { [Player]: number })
	local t = Workspace:GetServerTimeNow()
	local n = cfg.Nursery
	for _, player in Players:GetPlayers() do
		local home = WorldService.getHome(player) :: any
		if home and BuildingService.has(player, "Nursery") then
			if not nextAt[player] then
				nextAt[player] = t + n.everySeconds
			elseif t >= nextAt[player] then
				nextAt[player] = t + n.everySeconds
				if CloudService.nurseryCount(player) == 0 then
					local cloudType = n.types[rng:NextInteger(1, #n.types)]
					local angle = rng:NextNumber(0, math.pi * 2)
					local at = home.center
						+ Vector3.new(math.cos(angle) * n.distance, n.height, math.sin(angle) * n.distance)
					if CloudService.spawnNursery(player, cloudType, at, n.staysSeconds) then
						feed(player, "nursery", cloudType)
					end
				end
			end
		else
			nextAt[player] = nil
		end
	end
	for player in nextAt do
		if player.Parent == nil then
			nextAt[player] = nil
		end
	end
end

-- Weather Vane: owners hear about the next storm `warnSeconds` before it starts.
local function vaneTick(warned: { [number]: boolean })
	local stormAt = Workspace:GetAttribute("StormNextAt")
	if type(stormAt) ~= "number" or warned[stormAt] then
		return
	end
	local left = stormAt - Workspace:GetServerTimeNow()
	if left > 0 and left <= cfg.WeatherVane.warnSeconds then
		warned[stormAt] = true
		for _, player in Players:GetPlayers() do
			if BuildingService.has(player, "WeatherVane") then
				feed(player, "vane", math.ceil(left))
			end
		end
	end
end

-- The Fluff Pond part on a player's island: since D51 the water of the
-- castle's Fountain Moat (KingdomBuilder, level 5).
local function pondPart(player: Player): BasePart?
	local home = WorldService.getHome(player) :: any
	local kingdom = home and home.model:FindFirstChild("Kingdom")
	local pond = kingdom and kingdom:FindFirstChild("Pond", true)
	return if pond and pond:IsA("BasePart") then pond else nil
end

-- Fluff Pond: starts its clock the first time the island has it, and tells
-- every client when it started (the pond's PondSince attribute) so the count
-- over it needs no messages.
local function pondTick(player: Player)
	if not BuildingService.has(player, "FluffPond") then
		return
	end
	local data = DataService.read(player)
	if data and data.buildings.pondSince == 0 then
		DataService.update(player, function(d)
			if d.buildings.pondSince == 0 then
				d.buildings.pondSince = os.time()
			end
		end)
		data = DataService.read(player)
	end
	local pond = pondPart(player)
	if pond and data and pond:GetAttribute("PondSince") ~= data.buildings.pondSince then
		pond:SetAttribute("PondSince", data.buildings.pondSince)
		pond:SetAttribute("PondOwner", player.UserId)
	end
end

local function onCollectPond(player: Player): { ok: boolean, reason: string?, fluff: number? }
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	if not BuildingService.has(player, "FluffPond") then
		return { ok = false, reason = "locked" }
	end
	local pond = pondPart(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (pond and root) then
		return { ok = false, reason = "too_far" }
	end
	local d = root.Position - pond.Position
	if Vector3.new(d.X, 0, d.Z).Magnitude > cfg.FluffPond.reach or math.abs(d.Y) > 12 then
		return { ok = false, reason = "too_far" }
	end
	local got = 0
	DataService.update(player, function(data)
		local fluff, since = Buildings.pondCollect(cfg.FluffPond, data.buildings.pondSince, os.time())
		local total = Economy.addToBalance(data.fluff, fluff, EconomyConfig.MaxBalance)
		if fluff > 0 and total then
			data.fluff = total
			data.buildings.pondSince = since
			got = fluff
		end
	end)
	if got <= 0 then
		return { ok = false, reason = "empty" }
	end
	local data = DataService.read(player)
	Telemetry.economy(player, "Source", "Fluff", got, data and data.fluff or 0, "Gameplay", "FluffPond")
	pondTick(player)
	return { ok = true, fluff = got }
end

-- Sky Palace: once a UTC day, when the save loads (or the palace is built)
local function palaceChest(player: Player)
	if not BuildingService.has(player, "SkyPalace") then
		return
	end
	local today = os.time() // 86400
	local gave: { sunbeams: number, fluff: number }? = nil
	DataService.update(player, function(data)
		local rate = Pens.totalRate(DataSchema.penCtx(), data)
		local sunbeams, fluff = Buildings.palaceChest(cfg.SkyPalace, data.buildings.palaceDay, today, rate)
		if not (sunbeams and fluff) then
			return
		end
		local currency = Economy.addToBalance(data.currency, sunbeams, EconomyConfig.MaxBalance)
		local fluffTotal = Economy.addToBalance(data.fluff, fluff, EconomyConfig.MaxBalance)
		data.currency = currency or data.currency
		data.fluff = fluffTotal or data.fluff
		data.buildings.palaceDay = today -- given, even if a full balance took less
		gave = { sunbeams = if currency then sunbeams else 0, fluff = if fluffTotal then fluff else 0 }
	end)
	if gave then
		feed(player, "palace", gave)
		local data = DataService.read(player)
		Telemetry.economy(
			player,
			"Source",
			"Sunbeams",
			gave.sunbeams,
			data and data.currency or 0,
			"Gameplay",
			"PalaceChest"
		)
	end
end

function BuildingService.start()
	Remotes.get("IslandFeed");
	(Remotes.get("CollectPond") :: RemoteFunction).OnServerInvoke = onCollectPond
	DataService.onLoaded(function(player)
		palaceChest(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
	-- Lookout Telescope: a cloud about to turn Golden or Rainbow is shown to
	-- the owners in its world first
	CloudService.onVariantSoon(function(record: any, variant: string, lead: number)
		for _, player in Players:GetPlayers() do
			if WorldService.worldOf(player) == record.world and BuildingService.has(player, "Telescope") then
				feed(player, "telescope", record.id, variant, lead)
			end
		end
	end)
	local nextAt: { [Player]: number } = {}
	local warned: { [number]: boolean } = {}
	while true do
		task.wait(1)
		nurseryTick(nextAt)
		vaneTick(warned)
		for _, player in Players:GetPlayers() do
			if DataService.isLoaded(player) then
				pondTick(player)
				-- a palace built mid-session (or a new UTC day) gives its chest
				local data = DataService.read(player)
				if data and data.buildings.palaceDay < os.time() // 86400 then
					palaceChest(player)
				end
			end
		end
	end
end

return BuildingService

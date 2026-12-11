--!strict
-- Island buildings with a live effect (D37, Emile approved option A on
-- 2026-12-11): the Cloud Nursery's free cloud, the Lookout Telescope's early
-- tip, the Weather Vane's storm warning. Each one works only for an island
-- owner whose level has built it (Island.has). The pen buildings live in
-- PenService and Pens; the Vane's bigger storm reward in StormService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Island = require(Shared:WaitForChild("Island"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local BuildingConfig = require(Shared.Config:WaitForChild("BuildingConfig"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local CloudService = require(script.Parent:WaitForChild("CloudService"))

local BuildingService = {}

local cfg = BuildingConfig :: any
local rng = Random.new()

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

function BuildingService.start()
	Remotes.get("IslandFeed")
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
	end
end

return BuildingService

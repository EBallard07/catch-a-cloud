--!strict
-- Fusing (D31 S6, PLAN.md section 26): three of the same free cloud fuse into
-- one of the next tier. Fuse.luau has the rules; this skips clouds being
-- towed home or out on loan, saves, and answers with what was made so the
-- client can show the reveal card.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fuse = require(Shared:WaitForChild("Fuse"))
local Island = require(Shared:WaitForChild("Island"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local BuildingConfig = require(Shared.Config:WaitForChild("BuildingConfig"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))
local RarityConfig = require(Shared.Config:WaitForChild("RarityConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local TowService = require(script.Parent:WaitForChild("TowService"))
local SnatchService = require(script.Parent:WaitForChild("SnatchService"))
local InventoryService = require(script.Parent:WaitForChild("InventoryService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local FuseService = {}

local limiter = RateLimiter.new(2, 4)
local rng = Random.new()

type Result = { ok: boolean, reason: string?, type: string?, variant: string?, tier: string? }

local function onFuse(player: Player, stack: any): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local exclude: { [string]: boolean } = {}
	for _, uid in TowService.list(player) do
		exclude[uid] = true
	end
	local away = SnatchService.awayUid(player)
	if away then
		exclude[away] = true
	end
	local made: string?, why: string? = nil, nil
	local entry: any = nil
	local gaveBack = false
	local written = DataService.update(player, function(data)
		-- D37 Cloud Workshop: now and then one of the three comes back
		gaveBack = Island.has(IslandConfig, data.island.level, "Workshop")
			and rng:NextNumber() < (BuildingConfig :: any).Workshop.refundChance
		made, why = Fuse.fuse(RarityConfig :: any, data, stack, os.time(), exclude, gaveBack)
		entry = made and data.clouds[made]
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if not made then
		return { ok = false, reason = why }
	end
	InventoryService.refresh(player)
	Telemetry.event(player, "Fuse_" .. tostring(entry.tier))
	return {
		ok = true,
		type = entry.type,
		variant = entry.variant,
		tier = entry.tier,
		size = entry.size, -- D52
		gaveBack = gaveBack or nil,
	}
end

function FuseService.start()
	(Remotes.get("FuseClouds") :: RemoteFunction).OnServerInvoke = onFuse
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return FuseService

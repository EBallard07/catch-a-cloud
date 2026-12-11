--!strict
-- D43 companion pets (Emile approved 2026-12-11). Every few seconds the
-- server checks each player's goals (Companions.tick) and grants any
-- companion they have earned; the player attribute "Companion" tells every
-- client which one to draw. Looks only, never sold, never traded.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Companions = require(Shared:WaitForChild("Companions"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CompanionConfig = require(Shared.Config:WaitForChild("CompanionConfig"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local CompanionService = {}

local cfg = CompanionConfig :: any
local limiter = RateLimiter.new(2, 4)

type Result = { ok: boolean, reason: string? }

local function show(player: Player)
	local data = DataService.read(player)
	player:SetAttribute("Companion", if data then data.companions.equipped else nil)
end

local function check(player: Player, feed: RemoteEvent)
	local data = DataService.read(player)
	if not (data and DataService.isLoaded(player)) then
		return
	end
	if not Companions.pending(cfg, data, os.time(), CloudTypes :: any) then
		return
	end
	local earned: { string } = {}
	DataService.update(player, function(d)
		earned = Companions.tick(cfg, d, os.time(), CloudTypes :: any)
	end)
	for _, id in earned do
		feed:FireClient(player, "earned", id)
		Telemetry.event(player, "Companion_" .. id)
	end
end

local function onSet(player: Player, id: any): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local ok, why = false, nil
	DataService.update(player, function(d)
		ok, why = Companions.equip(cfg, d, id)
	end)
	if ok then
		show(player)
	end
	return { ok = ok, reason = why }
end

function CompanionService.start()
	(Remotes.get("SetCompanion") :: RemoteFunction).OnServerInvoke = onSet
	local feed = Remotes.get("CompanionFeed") :: RemoteEvent
	DataService.onLoaded(function(player)
		show(player)
		check(player, feed)
	end)
	for _, player in Players:GetPlayers() do
		if DataService.isLoaded(player) then
			show(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
	task.spawn(function()
		while true do
			task.wait(cfg.CheckEvery)
			for _, player in Players:GetPlayers() do
				task.spawn(check, player, feed)
			end
		end
	end)
end

return CompanionService

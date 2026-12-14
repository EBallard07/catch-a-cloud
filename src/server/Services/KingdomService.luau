--!strict
-- The Cloud Kingdom (D46 to D51, Emile approved "all as written" on
-- 2026-12-14). Players pick a style for each castle piece, or one for every
-- piece, buy Sunbeam styles and pick the castle's colours; the server checks
-- each ask against the save (Kingdom.luau) and rebuilds the castle. Styles
-- earned by play are noticed here and announced once per session.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Kingdom = require(Shared:WaitForChild("Kingdom"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local KingdomConfig = require(Shared.Config:WaitForChild("KingdomConfig"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local IslandService = require(script.Parent:WaitForChild("IslandService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local KingdomService = {}

local cfg = KingdomConfig :: any
local types = CloudTypes :: any
local limiter = RateLimiter.new(4, 8)
-- the styles each player had when last checked, so a newly earned one is announced once
local lastHad: { [Player]: { [string]: boolean } } = {}

type Result = { ok: boolean, reason: string? }

local function onAct(player: Player, action: any, a: any, b: any): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local done, why = false, "bad_action"
	local written = DataService.update(player, function(data)
		if action == "style" then
			done, why = Kingdom.setStyle(cfg, data, a, b, types)
		elseif action == "all" then
			done, why = Kingdom.setAll(cfg, data, a, types)
		elseif action == "buy" then
			done, why = Kingdom.buy(cfg, data, a)
		elseif action == "colour" then
			done, why = Kingdom.setColour(cfg, data, a, b)
		end
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if not done then
		return { ok = false, reason = why }
	end
	if action == "buy" then
		local data = DataService.read(player)
		local style = Kingdom.style(cfg, a)
		if data and style then
			Telemetry.economy(
				player,
				"Sink",
				"Sunbeams",
				style.unlock.price,
				data.currency,
				"Shop",
				"Kingdom_" .. style.id
			)
			lastHad[player] = Kingdom.had(cfg, data, types) -- bought, not earned: no announcement
		end
		IslandService.refreshSign(player)
	else
		IslandService.buildKingdom(player)
	end
	return { ok = true }
end

-- Announces styles earned by play since the last check (the first check only records).
local function checkEarned(player: Player)
	local data = DataService.read(player)
	if not data then
		return
	end
	local now = Kingdom.had(cfg, data, types)
	local before = lastHad[player]
	lastHad[player] = now
	if not before then
		return
	end
	for id in now do
		if not before[id] then
			(Remotes.get("IslandFeed") :: RemoteEvent):FireClient(player, "style", id)
			IslandService.refreshSign(player)
		end
	end
end

function KingdomService.start()
	(Remotes.get("KingdomAct") :: RemoteFunction).OnServerInvoke = onAct
	DataService.onLoaded(checkEarned)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
		lastHad[player] = nil
	end)
	while true do
		task.wait(5)
		for _, player in Players:GetPlayers() do
			checkEarned(player)
		end
	end
end

return KingdomService

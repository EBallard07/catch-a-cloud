--!strict
-- Upgrades (D17). The client asks to buy the next tier of an upgrade; the
-- server checks the save and the price with Economy.buyUpgrade and applies it
-- in one DataService.update. Rate limited like every remote.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UpgradeConfig = require(Shared.Config:WaitForChild("UpgradeConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local PenService = require(script.Parent:WaitForChild("PenService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local UpgradeService = {}

local limiter = RateLimiter.new(2, 4) -- purchases per second per player, burst

local function onBuyUpgrade(player: Player, upgradeId: any): { ok: boolean, reason: string? }
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local before = DataService.read(player)
	if not before then
		return { ok = false, reason = "not_ready" }
	end
	local sunbeamsBefore, fluffBefore = before.currency, before.fluff

	local ok, reason = false, nil
	local written = DataService.update(player, function(data)
		ok, reason = Economy.buyUpgrade(data, upgradeId, UpgradeConfig)
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if not ok then
		return { ok = false, reason = reason }
	end

	-- D53: Pen Polish changes pen income from now on, never backwards
	if upgradeId == "polish" then
		PenService.settlePolish(player)
	end
	local data = DataService.read(player)
	if data then
		local level = data.upgrades[upgradeId]
		local sku = string.format("Upgrade_%s_%d", upgradeId, level)
		Telemetry.economy(
			player,
			"Sink",
			"Sunbeams",
			sunbeamsBefore - data.currency,
			data.currency,
			"Shop",
			sku
		)
		Telemetry.economy(player, "Sink", "Fluff", fluffBefore - data.fluff, data.fluff, "Shop", sku)
	end
	return { ok = true }
end

function UpgradeService.start()
	local remote = Remotes.get("BuyUpgrade") :: RemoteFunction
	remote.OnServerInvoke = onBuyUpgrade
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return UpgradeService

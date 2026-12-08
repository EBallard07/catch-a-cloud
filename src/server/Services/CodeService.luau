--!strict
-- Limited-time codes (D28b, PLAN.md section 23). A player types a code in the
-- Codes box; the server looks it up in ServerStorage/CodeList (a ModuleScript
-- only the place holds, never the public repo; see tools/CodeList.example.luau),
-- checks it with Codes.luau and pays the reward in one save update. Five tries
-- a minute per player, so codes can't be guessed by brute force. The secret
-- developer code goes through the same box and limit (DevService.tryCode).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Codes = require(Shared:WaitForChild("Codes"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Collectables = require(Shared:WaitForChild("Collectables"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local CollectableConfig = require(Shared.Config:WaitForChild("CollectableConfig"))
local DataConfig = require(Shared.Config:WaitForChild("DataConfig"))
local DecorConfig = require(Shared.Config:WaitForChild("DecorConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local DevService = require(script.Parent:WaitForChild("DevService"))
local IslandService = require(script.Parent:WaitForChild("IslandService"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local CodeService = {}

local limiter = RateLimiter.new(5 / 60, 5)
local warned = false

type Result = { ok: boolean, reason: string?, reward: Codes.Reward?, dev: boolean? }

local function codeList(): { Codes.Code }
	local module = ServerStorage:FindFirstChild("CodeList")
	if not (module and module:IsA("ModuleScript")) then
		return {}
	end
	local ok, list = pcall(require, module)
	if not (ok and type(list) == "table") then
		if not warned then
			warned = true
			warn("[CodeService] ServerStorage/CodeList failed to load: " .. tostring(list))
		end
		return {}
	end
	return list :: { Codes.Code }
end

-- Gives a code's collectable reward (never a Robux-only one).
local function grantItem(d: any, id: string, count: number)
	local item = (CollectableConfig :: any).Items[id]
	if item and not item.robuxProduct then
		Collectables.grant(
			d,
			item,
			count,
			CollectableConfig,
			DataSchema.addCloud,
			os.time(),
			DataConfig.CollectionCap
		)
	end
end

local function onRedeem(player: Player, typed: any): Result
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local data = DataService.read(player)
	if not data then
		return { ok = false, reason = "not_ready" }
	end
	-- the secret developer code is checked first; a wrong guess looks like any unknown code
	if DevService.tryCode(player, typed) then
		return { ok = true, dev = true }
	end
	local list = codeList()
	local now = os.time()
	local code, why = Codes.check(data, list, typed, now)
	if not code then
		return { ok = false, reason = why }
	end
	local paid = false
	local written = DataService.update(player, function(d)
		-- check again inside the update: nothing can slip in between
		if Codes.check(d, list, typed, now) then
			Codes.redeem(
				d,
				code,
				EconomyConfig.MaxBalance,
				DecorConfig.Items,
				DecorConfig.MaxOwned,
				grantItem
			)
			paid = true
		end
	end)
	if not (written and paid) then
		return { ok = false, reason = "not_ready" }
	end
	IslandService.refreshSign(player)
	if code.reward.items then
		ShopService.apply(player)
	end
	Telemetry.event(player, "CodeRedeemed")
	local r = code.reward
	if r.sunbeams and r.sunbeams > 0 then
		local d = DataService.read(player)
		Telemetry.economy(player, "Source", "Sunbeams", r.sunbeams, d and d.currency or 0, "Gameplay", "Code")
	end
	return { ok = true, reward = r }
end

function CodeService.start()
	local remote = Remotes.get("RedeemCode") :: RemoteFunction
	remote.OnServerInvoke = onRedeem
	local problems = Codes.audit(codeList(), DecorConfig.Items, (CollectableConfig :: any).Items)
	for _, p in problems do
		warn("[CodeService] CodeList: " .. p)
	end
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return CodeService

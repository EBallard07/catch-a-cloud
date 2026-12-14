--!strict
-- Visits, cheers and Hearts (D27 S6, PLAN.md section 22): ways to be kind to
-- other players' islands. A visit takes you to someone's island; there you can
-- cheer each pen with a cloud once a day (D31, replaces watering: the pen gets
-- a minute of its earnings, you get a few Sunbeams) and give the island one
-- Heart a day (it counts in their Island Score). The owner hears about it.
-- Daily caps live in the visitor's save (Social.luau). A cheer writes the
-- owner's save first and then pays the visitor; nothing moves between the two
-- saves, so no hand-off is needed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local Pens = require(Shared:WaitForChild("Pens"))
local Transfer = require(Shared:WaitForChild("Transfer"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Social = require(Shared:WaitForChild("Social"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local SocialConfig = require(Shared.Config:WaitForChild("SocialConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local PenService = require(script.Parent:WaitForChild("PenService"))
local IslandService = require(script.Parent:WaitForChild("IslandService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local SocialService = {}

local limiter = RateLimiter.new(4, 4)
local cfg = SocialConfig :: any

type Result = { ok: boolean, reason: string?, reward: number? }

local function today(): number
	return Social.today(os.time())
end

-- The other player and their home, if both are here and the visitor is close
-- enough to it. Returns them, or nil and why.
local function target(visitor: Player, ownerId: any, needNear: boolean): (Player?, any, string?)
	if type(ownerId) ~= "number" then
		return nil, nil, "bad_player"
	end
	local owner = Players:GetPlayerByUserId(ownerId)
	local home = owner and WorldService.getHome(owner)
	if not owner or not home or not DataService.isLoaded(owner) then
		return nil, nil, "gone"
	end
	if needNear then
		local character = visitor.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			not (root and root:IsA("BasePart"))
			or (root.Position - home.center).Magnitude > cfg.VisitRange
		then
			return nil, nil, "too_far"
		end
	end
	return owner, home, nil
end

local function tell(player: Player, kind: string, fromName: string, detail: string?)
	local feed = Remotes.get("SocialFeed") :: RemoteEvent
	feed:FireClient(player, kind, fromName, detail)
end

-- Go to someone's island (or your own, to go home).
local function onVisit(player: Player, ownerId: any): Result
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local _, home, why = target(player, ownerId, false)
	if not home then
		return { ok = false, reason = why }
	end
	local ok, reason = WorldService.visit(player, home)
	if ok and ownerId ~= player.UserId then
		Telemetry.event(player, "Visit")
	end
	return { ok = ok, reason = reason }
end

-- Go to the plaza, the big shared island (D36).
local function onVisitPlaza(player: Player): Result
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local ok, reason = WorldService.toPlaza(player, false)
	if ok then
		Telemetry.event(player, "VisitPlaza")
	end
	return { ok = ok, reason = reason }
end

-- D41: the Teleport home button (My Island panel, Visit panel's Go home).
local function onGoHome(player: Player): Result
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local ok, reason = WorldService.goHome(player)
	if ok then
		Telemetry.event(player, "TeleportHome")
	end
	return { ok = ok, reason = reason }
end

local function onWater(player: Player, ownerId: any, plotIndex: any): Result
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	if type(plotIndex) ~= "number" or plotIndex ~= math.floor(plotIndex) then
		return { ok = false, reason = "bad_plot" }
	end
	local mine = DataService.read(player)
	if not mine then
		return { ok = false, reason = "not_ready" }
	end
	local owner, _, why = target(player, ownerId, true)
	if not owner then
		return { ok = false, reason = why }
	end
	if PenService.isPaused(owner, tostring(plotIndex)) then
		return { ok = false, reason = "borrowed" } -- away on loan: nothing to cheer (Codex)
	end
	local day = today()
	local allowed, notWhy = Social.canWater(mine.social, day, player.UserId, ownerId, plotIndex, cfg)
	if not allowed then
		return { ok = false, reason = notWhy }
	end
	-- the owner's pen gets its cheer first; only then is the visitor counted and paid
	local watered, waterWhy, plantName = false, nil :: string?, nil :: string?
	local written = DataService.update(owner, function(data)
		watered, waterWhy = Pens.cheer(DataSchema.penCtx(), data, plotIndex, cfg.CheerSeconds, os.time())
		local pen = data.pens[tostring(plotIndex)]
		local cloud = pen and data.clouds[pen.uid]
		plantName = cloud and Transfer.stackKey(cloud)
	end)
	if not written then
		return { ok = false, reason = "gone" }
	end
	if not watered then
		return { ok = false, reason = waterWhy }
	end
	PenService.build(owner)
	local paid = 0
	DataService.update(player, function(data)
		Social.recordWater(data.social, day, ownerId, plotIndex)
		local balance = Economy.addToBalance(data.currency, cfg.VisitWaterReward, EconomyConfig.MaxBalance)
		if balance then
			data.currency = balance
			paid = cfg.VisitWaterReward
		end
	end)
	tell(owner, "cheer", player.DisplayName, plantName)
	local data = DataService.read(player)
	if data and paid > 0 then
		Telemetry.economy(player, "Source", "Sunbeams", paid, data.currency, "Gameplay", "VisitCheer")
	end
	return { ok = true, reward = paid }
end

local function onHeart(player: Player, ownerId: any): Result
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local mine = DataService.read(player)
	if not mine then
		return { ok = false, reason = "not_ready" }
	end
	local owner, _, why = target(player, ownerId, true)
	if not owner then
		return { ok = false, reason = why }
	end
	local day = today()
	local allowed, notWhy = Social.canHeart(mine.social, day, player.UserId, ownerId, cfg)
	if not allowed then
		return { ok = false, reason = notWhy }
	end
	local written = DataService.update(owner, function(data)
		data.island.hearts = math.min(cfg.MaxHearts, data.island.hearts + 1)
	end)
	if not written then
		return { ok = false, reason = "gone" }
	end
	DataService.update(player, function(data)
		Social.recordHeart(data.social, day, ownerId)
	end)
	IslandService.refreshSign(owner)
	tell(owner, "heart", player.DisplayName, nil)
	Telemetry.event(player, "HeartGiven")
	return { ok = true }
end

function SocialService.start()
	local visit = Remotes.get("VisitIsland") :: RemoteFunction
	visit.OnServerInvoke = onVisit
	local goHome = Remotes.get("GoHome") :: RemoteFunction
	goHome.OnServerInvoke = onGoHome
	local plaza = Remotes.get("VisitPlaza") :: RemoteFunction
	plaza.OnServerInvoke = onVisitPlaza
	local water = Remotes.get("CheerPen") :: RemoteFunction
	water.OnServerInvoke = onWater
	local heart = Remotes.get("GiveHeart") :: RemoteFunction
	heart.OnServerInvoke = onHeart
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return SocialService

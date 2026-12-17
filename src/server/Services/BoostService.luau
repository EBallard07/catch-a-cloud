--!strict
-- Paid boosts (D7, Robux war room 2026-12-10): which passes each player owns,
-- what Roblox's PolicyService allows them, and the server's Server Luck clock.
-- The rules themselves are pure (shared/Boosts.luau); this service only does
-- the Roblox calls. Every pass and product is off (id 0) until Emile creates
-- it on Roblox, so no ownership call is made for it.
--
-- Until a player's policy answer arrives (or if the call fails) the player is
-- treated by the strictest rule: no paid luck, no moving lucky clouds.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boosts = require(Shared:WaitForChild("Boosts"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local Economy = require(Shared:WaitForChild("Economy"))
local Pens = require(Shared:WaitForChild("Pens"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local RobuxConfig = require(Shared.Config:WaitForChild("RobuxConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local BoostService = {}

local cfg = RobuxConfig :: any
local policies: { [Player]: Boosts.Policy } = {}
local owned: { [Player]: { [string]: boolean } } = {}
local serverLuckUntil: number? = nil
local serverLuckBy: string? = nil -- the last buyer's display name (the buyer is named)
local changedHandlers: { (Player?) -> () } = {}

local function send(player: Player)
	local feed = Remotes.get("BoostFeed") :: RemoteEvent
	feed:FireClient(player, {
		paidLuck = BoostService.paidLuck(player),
		serverLuckUntil = BoostService.serverLuckUntil(),
		serverLuckBy = if BoostService.serverLuckUntil() then serverLuckBy else nil,
		owned = table.clone(BoostService.owned(player)),
		-- players Roblox restricts from paid random items are never offered paid luck
		luckOffered = not BoostService.policy(player).randomRestricted,
	})
end

local function changed(player: Player?)
	-- the client shows the odds with paid luck in them, so it hears every change
	if player then
		send(player)
	else
		for _, p in Players:GetPlayers() do
			send(p)
		end
	end
	for _, fn in changedHandlers do
		task.spawn(fn, player)
	end
end

-- Called when a player's boosts change (nil: everyone's, e.g. Server Luck).
function BoostService.onChanged(fn: (Player?) -> ())
	table.insert(changedHandlers, fn)
end

function BoostService.policy(player: Player): Boosts.Policy
	return policies[player] or Boosts.STRICT_POLICY
end

function BoostService.owned(player: Player): { [string]: boolean }
	return owned[player] or {}
end

function BoostService.paidLuck(player: Player): number
	return Boosts.paidLuck(
		cfg,
		BoostService.owned(player),
		serverLuckUntil,
		os.time(),
		BoostService.policy(player)
	)
end

function BoostService.sunbeamMultiplier(player: Player): number
	return Boosts.sunbeamMultiplier(cfg, BoostService.owned(player))
end

function BoostService.penRate(player: Player): number
	return Boosts.penRate(cfg, BoostService.owned(player))
end

function BoostService.penBoost(player: Player): number
	return Boosts.penBoost(cfg, BoostService.owned(player))
end

-- `amount` Sunbeams after the 2x Sunbeams pass.
function BoostService.sunbeams(player: Player, amount: number): number
	return Boosts.sunbeams(cfg, BoostService.owned(player), amount)
end

-- Is this a switched-on Robux product of ours (not a shop collectable)?
function BoostService.productFor(productId: number): string?
	for id, product in cfg.Products do
		if Boosts.isOn(product) and product.id == productId then
			return id
		end
	end
	return nil
end

function BoostService.extraPens(player: Player): number
	return Boosts.extraPens(cfg, BoostService.owned(player))
end

-- May clouds caught with paid luck move between these two players?
function BoostService.luckyMayMove(a: Player, b: Player): boolean
	return Boosts.luckyMayMove(BoostService.policy(a), BoostService.policy(b))
end

-- When Server Luck ends (os.time()), or nil when it isn't running.
function BoostService.serverLuckUntil(): number?
	if serverLuckUntil and os.time() < serverLuckUntil then
		return serverLuckUntil
	end
	return nil
end

-- Adds one Server Luck buy (called by the receipt handler once it is saved).
function BoostService.addServerLuck(byName: string)
	serverLuckBy = byName
	local ends = Boosts.extendServerLuck(cfg, BoostService.serverLuckUntil(), os.time())
	serverLuckUntil = ends
	changed(nil)
	-- tell everyone again once it ends, so the odds shown drop back
	task.delay(ends - os.time() + 1, function()
		if serverLuckUntil == ends then
			changed(nil)
		end
	end)
end

local function loadPolicy(player: Player)
	local ok, info = pcall(function()
		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)
	if not player.Parent then
		return
	end
	if ok and type(info) == "table" then
		policies[player] = {
			randomRestricted = info.ArePaidRandomItemsRestricted ~= false,
			paidTradingAllowed = info.IsPaidItemTradingAllowed == true,
		}
	else
		warn("[BoostService] policy unavailable for " .. player.Name .. "; using the strictest rules")
		policies[player] = Boosts.STRICT_POLICY
	end
	changed(player)
end

local function loadPasses(player: Player)
	local set = owned[player] or {}
	for id, pass in cfg.Passes do
		if Boosts.isOn(pass) and not set[id] then
			local ok, has = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
			end)
			if ok and has then
				set[id] = true
			end
		end
	end
	if player.Parent then
		owned[player] = set
		changed(player)
	end
end

-- The VIP daily chest: given once a UTC day when a VIP's save is loaded (no
-- button, no prompt). The day is kept in the save's `purchases` record.
local function giveChest(player: Player)
	if not DataService.isLoaded(player) then
		return
	end
	local today = os.time() // 86400
	local gave: { sunbeams: number, fluff: number }? = nil
	DataService.update(player, function(data)
		local rate = Pens.totalRate(DataSchema.penCtx(), data)
		local sunbeams, fluff =
			Boosts.vipChest(cfg, BoostService.owned(player), data.purchases.vipChestDay, today, rate)
		if not (sunbeams and fluff) then
			return
		end
		local currency = Economy.addToBalance(data.currency, sunbeams, EconomyConfig.MaxBalance)
		local fluffTotal = Economy.addToBalance(data.fluff, fluff, EconomyConfig.MaxBalance)
		data.currency = currency or data.currency
		data.fluff = fluffTotal or data.fluff
		data.purchases.vipChestDay = today -- given, even if a full balance took less
		gave = { sunbeams = if currency then sunbeams else 0, fluff = if fluffTotal then fluff else 0 }
	end)
	if gave then
		local feed = Remotes.get("BoostFeed") :: RemoteEvent
		feed:FireClient(player, { chest = gave })
		local data = DataService.read(player)
		local balance = if data then data.currency else 0
		Telemetry.economy(player, "Source", "Sunbeams", gave.sunbeams, balance, "Gameplay", "VipChest")
	end
end

-- The VIP and Supporter tag, over the head (everyone sees it) and as an
-- attribute the chat reads for the name colour.
local function showTag(player: Player)
	local tag = Boosts.tagFor(cfg, BoostService.owned(player))
	player:SetAttribute("BoostTag", tag)
	-- W5: closed-alpha testers wear "Alpha" over the head too (the chat reads
	-- the Alpha attribute itself)
	if player:GetAttribute("Alpha") == true then
		tag = if tag then "Alpha · " .. tag else "Alpha Tester"
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return
	end
	local old = head:FindFirstChild("BoostTag")
	if old then
		old:Destroy()
	end
	if not tag then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "BoostTag"
	board.Adornee = head
	board.Size = UDim2.fromOffset(140, 26)
	board.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	board.MaxDistance = 70
	board.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = 0.3
	label.Text = tag
	label.Parent = board
	board.Parent = head
end

function BoostService.start()
	DataService.onLoaded(function(player)
		giveChest(player)
		-- W5 (Emile approved 2026-12-17): the saved closed-alpha flag
		local data = DataService.read(player)
		player:SetAttribute("Alpha", if data and data.alpha == true then true else nil)
		showTag(player)
	end)
	BoostService.onChanged(function(player)
		if player then
			giveChest(player)
			showTag(player)
		end
	end)
	local function add(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head", 10)
			showTag(player)
		end)
		owned[player] = owned[player] or {}
		task.spawn(loadPolicy, player)
		task.spawn(loadPasses, player)
	end
	Players.PlayerAdded:Connect(add)
	for _, player in Players:GetPlayers() do
		add(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		policies[player] = nil
		owned[player] = nil
	end)
	-- a pass bought in game counts at once (Roblox can be slow to report it)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, bought)
		if not bought then
			return
		end
		for id, pass in cfg.Passes do
			if Boosts.isOn(pass) and pass.id == passId then
				local set = owned[player]
				if set then
					set[id] = true
					changed(player)
				end
			end
		end
	end)
end

return BoostService

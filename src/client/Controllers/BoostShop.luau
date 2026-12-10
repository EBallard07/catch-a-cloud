--!strict
-- The Boosts tab of the Sky Shop (D7, D8 A, Robux war room 2026-12-10): the
-- Robux passes and Server Luck. Opened only by the player (the Shop button or
-- a plaza stall); no pop-ups, timers or "only today". Prices are read live
-- from Roblox (managed pricing may change them), never typed in code. A luck
-- item shows the odds without and with it before the Roblox prompt opens
-- (Roblox's paid random items policy), and players Roblox restricts from paid
-- random items are not offered luck at all. Display only: the server grants.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boosts = require(Shared:WaitForChild("Boosts"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local RarityConfig = require(Shared.Config:WaitForChild("RarityConfig"))
local RobuxConfig = require(Shared.Config:WaitForChild("RobuxConfig"))
local UpgradeConfig = require(Shared.Config:WaitForChild("UpgradeConfig"))

local BoostStore = require(script.Parent:WaitForChild("BoostStore"))
local HudController = require(script.Parent:WaitForChild("HudController"))
local ViewStore = require(script.Parent:WaitForChild("ViewStore"))

local BoostShop = {}

local C = UiKit.Colors
local cfg = RobuxConfig :: any
local player = Players.LocalPlayer

type Entry = { key: string, def: any, isPass: boolean }
type Row = { entry: Entry, note: TextLabel, buy: TextButton }

local rows: { Row } = {}
local prices: { [string]: number } = {}
local confirm: Frame
local confirmText: TextLabel
local confirmBuy: TextButton
local pending: Entry? = nil

-- Every pass, then every product, each in its config order.
local function entries(): { Entry }
	local list: { Entry } = {}
	for key, def in cfg.Passes do
		table.insert(list, { key = key, def = def, isPass = true })
	end
	for key, def in cfg.Products do
		table.insert(list, { key = key, def = def, isPass = false })
	end
	table.sort(list, function(a, b)
		if a.isPass ~= b.isPass then
			return a.isPass
		end
		return a.def.order < b.def.order
	end)
	return list
end

local function isLuck(entry: Entry): boolean
	return type(entry.def.luck) == "number" and entry.def.luck > 1
end

-- The live Roblox price, fetched once per item; nil until it arrives.
local function fetchPrice(entry: Entry)
	if not Boosts.isOn(entry.def) or prices[entry.key] then
		return
	end
	task.spawn(function()
		local infoType = if entry.isPass then Enum.InfoType.GamePass else Enum.InfoType.Product
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(entry.def.id, infoType)
		end)
		if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
			prices[entry.key] = info.PriceInRobux
			BoostShop.draw()
		end
	end)
end

local function netLuck(): number
	local view = ViewStore.get()
	local tier = UpgradeConfig.net.tiers[if view and view.upgrades then view.upgrades.net else 0]
	return if tier and tier.luck then tier.luck else 1
end

-- The odds now and with this item, in numbers (shown before the prompt).
local function oddsWith(entry: Entry): string
	local state = BoostStore.get()
	local now = netLuck() * state.paidLuck
	local paidWith = math.min(cfg.MaxPaidLuck, state.paidLuck * entry.def.luck)
	local with = netLuck() * math.max(state.paidLuck, paidWith)
	return "Your catch odds now:\n"
		.. Boosts.oddsLine(RarityConfig :: any, now)
		.. "\n\nWith "
		.. entry.def.displayName
		.. ":\n"
		.. Boosts.oddsLine(RarityConfig :: any, with)
		.. "\n\n(Rounded. Paid luck is capped at x"
		.. tostring(cfg.MaxPaidLuck)
		.. " in total.)"
end

local function prompt(entry: Entry)
	if entry.isPass then
		MarketplaceService:PromptGamePassPurchase(player, entry.def.id)
	else
		MarketplaceService:PromptProductPurchase(player, entry.def.id)
	end
end

local function tryBuy(entry: Entry)
	if not Boosts.isOn(entry.def) then
		HudController.showFeedback("Coming soon!", C.Lilac)
		return
	end
	local state = BoostStore.get()
	if entry.isPass and state.owned[entry.key] then
		HudController.showFeedback("You already have " .. entry.def.displayName .. "!", C.Mint)
		return
	end
	if isLuck(entry) then
		if not state.luckOffered then
			HudController.showFeedback("Luck boosts aren't available for your account.", C.Lilac)
			return
		end
		-- odds first, then the Roblox prompt only if the player says so
		pending = entry
		confirmText.Text = oddsWith(entry)
		local price = prices[entry.key]
		confirmBuy.Text = if price then "Buy for R$ " .. tostring(price) else "Buy"
		confirm.Visible = true
		return
	end
	prompt(entry)
end

function BoostShop.draw()
	local state = BoostStore.get()
	for _, row in rows do
		local entry = row.entry
		local on = Boosts.isOn(entry.def)
		local owned = entry.isPass and state.owned[entry.key] == true
		local blocked = isLuck(entry) and not state.luckOffered
		local price = prices[entry.key]
		row.buy.Text = if not on
			then "Soon"
			elseif owned then "Owned"
			elseif blocked then UiKit.Icons.Lock
			elseif price then "R$ " .. tostring(price)
			else "…"
		row.note.Text = if blocked then "Not available for your account" else entry.def.blurb
		if on then
			fetchPrice(entry)
		end
	end
end

-- Builds the Boosts page in `parent` (a ScrollingFrame, like the other tabs)
-- and the odds sheet over `panel` (the panel must already be on the screen).
function BoostShop.build(scroll: ScrollingFrame, panel: Frame)
	for _, entry in entries() do
		local row = Instance.new("Frame")
		row.Name = entry.key
		row.LayoutOrder = (if entry.isPass then 0 else 100) + entry.def.order
		row.Size = UDim2.new(1, -12, 0, 60)
		row.BackgroundColor3 = C.White
		row.BackgroundTransparency = 0.2
		row.Parent = scroll
		UiKit.corner(row, UDim.new(0, 14))
		local icon = UiKit.iconBubble(row, entry.def.icon, C.Sun, 48)
		icon.Position = UDim2.fromOffset(6, 6)
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Position = UDim2.fromOffset(62, 6)
		name.Size = UDim2.new(1, -182, 0, 26)
		name.TextScaled = true
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Text = entry.def.displayName
		name.Parent = row
		UiKit.styleText(name, C.Ink)
		local note = Instance.new("TextLabel")
		note.BackgroundTransparency = 1
		note.Position = UDim2.fromOffset(62, 34)
		note.Size = UDim2.new(1, -182, 0, 18)
		note.TextScaled = true
		note.TextXAlignment = Enum.TextXAlignment.Left
		note.Parent = row
		UiKit.styleText(note, Color3.fromRGB(120, 110, 150))
		local buy = Instance.new("TextButton")
		buy.Name = "Buy"
		buy.AnchorPoint = Vector2.new(1, 0.5)
		buy.Position = UDim2.new(1, -6, 0.5, 0)
		buy.Size = UDim2.fromOffset(106, 44)
		buy.TextScaled = true
		buy.Parent = row
		UiKit.skinButton(buy, C.Sun)
		buy.Activated:Connect(function()
			tryBuy(entry)
		end)
		table.insert(rows, { entry = entry, note = note, buy = buy })
	end

	-- private servers (D7): Roblox sells them on the game's page, not in game,
	-- so this row only says where; no button, no prompt
	local ps = cfg.PrivateServer
	if ps and ps.on then
		local row = Instance.new("Frame")
		row.Name = "PrivateServer"
		row.LayoutOrder = 200
		row.Size = UDim2.new(1, -12, 0, 60)
		row.BackgroundColor3 = C.White
		row.BackgroundTransparency = 0.2
		row.Parent = scroll
		UiKit.corner(row, UDim.new(0, 14))
		local icon = UiKit.iconBubble(row, ps.icon, C.Sun, 48)
		icon.Position = UDim2.fromOffset(6, 6)
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Position = UDim2.fromOffset(62, 6)
		name.Size = UDim2.new(1, -70, 0, 26)
		name.TextScaled = true
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Text = ps.displayName
		name.Parent = row
		UiKit.styleText(name, C.Ink)
		local note = Instance.new("TextLabel")
		note.BackgroundTransparency = 1
		note.Position = UDim2.fromOffset(62, 34)
		note.Size = UDim2.new(1, -70, 0, 18)
		note.TextScaled = true
		note.TextXAlignment = Enum.TextXAlignment.Left
		note.Text = ps.blurb
		note.Parent = row
		UiKit.styleText(note, Color3.fromRGB(120, 110, 150))
	end

	-- the odds sheet: shown before any luck purchase, closed by the player
	confirm = Instance.new("Frame")
	confirm.Name = "LuckOdds"
	confirm.AnchorPoint = Vector2.new(0.5, 0.5)
	confirm.Position = UDim2.fromScale(0.5, 0.5)
	confirm.Size = UDim2.new(0.92, 0, 0, 260)
	confirm.BackgroundColor3 = C.Cream
	confirm.Visible = false
	confirm.ZIndex = 20
	-- on the screen, not in the panel: the panel's list layout would place it
	confirm.Parent = panel.Parent
	UiKit.corner(confirm, UDim.new(0, 16))
	UiKit.stroke(confirm, C.Sun, 3)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(520, math.huge)
	limit.Parent = confirm
	confirmText = Instance.new("TextLabel")
	confirmText.BackgroundTransparency = 1
	confirmText.Position = UDim2.fromOffset(12, 10)
	confirmText.Size = UDim2.new(1, -24, 1, -74)
	confirmText.TextScaled = true
	confirmText.TextWrapped = true
	confirmText.ZIndex = 21
	confirmText.Parent = confirm
	UiKit.styleText(confirmText, C.Ink)
	local back = Instance.new("TextButton")
	back.AnchorPoint = Vector2.new(0, 1)
	back.Position = UDim2.new(0, 12, 1, -10)
	back.Size = UDim2.new(0.5, -18, 0, 44)
	back.Text = "Not now"
	back.TextScaled = true
	back.ZIndex = 21
	back.Parent = confirm
	UiKit.skinButton(back, C.Lilac)
	confirmBuy = Instance.new("TextButton")
	confirmBuy.AnchorPoint = Vector2.new(1, 1)
	confirmBuy.Position = UDim2.new(1, -12, 1, -10)
	confirmBuy.Size = UDim2.new(0.5, -18, 0, 44)
	confirmBuy.TextScaled = true
	confirmBuy.ZIndex = 21
	confirmBuy.Parent = confirm
	UiKit.skinButton(confirmBuy, C.Sun)
	back.Activated:Connect(function()
		confirm.Visible = false
		pending = nil
	end)
	confirmBuy.Activated:Connect(function()
		local entry = pending
		confirm.Visible = false
		pending = nil
		if entry then
			prompt(entry)
		end
	end)
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if not panel.Visible then
			confirm.Visible = false
			pending = nil
		end
	end)

	BoostStore.onChanged(function()
		BoostShop.draw()
	end)
	BoostStore.onChest(function(sunbeams, fluff)
		HudController.showFeedback(
			string.format(
				"VIP daily chest: +%d %s  +%d %s",
				sunbeams,
				UiKit.Icons.Sunbeams,
				fluff,
				UiKit.Icons.Fluff
			),
			C.Sun
		)
	end)
	ViewStore.onChanged(function()
		if confirm.Visible and pending then
			confirmText.Text = oddsWith(pending)
		end
	end)
	BoostShop.draw()
end

return BoostShop

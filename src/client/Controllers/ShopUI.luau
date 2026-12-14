--!strict
-- The Shop window (D28c): four tabs (Coils, Movement, Pets, Looks), each item
-- with Buy and Wear. Opens from the dock or from a plaza ShopStall (a part
-- tagged "ShopStall" with attribute Shop = Coils, Movement, Pets or
-- Cosmetics; Codex places them). The server decides everything (ShopService).
-- Plain on purpose: Codex designs the UI look.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Collectables = require(Shared:WaitForChild("Collectables"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ViewStore = require(script.Parent:WaitForChild("ViewStore"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local CollectableConfig = require(Shared.Config:WaitForChild("CollectableConfig"))

local Controllers = script.Parent
local BoostShop = require(Controllers:WaitForChild("BoostShop"))
local HudController = require(Controllers:WaitForChild("HudController"))

local ShopUI = {}

local C = UiKit.Colors
local cfg = CollectableConfig :: any
local player = Players.LocalPlayer
local STALL_KIND =
	{ Coils = "Movement", Movement = "Movement", Pets = "Pet", Cosmetics = "Cosmetic", Boosts = "Boost" }
local BOOST = "Boost" -- D7: the Robux passes and Server Luck (BoostShop)
local REASONS = {
	sunbeams = "Not enough Sunbeams yet. Catch more clouds!",
	fluff = "Not enough fluff yet. Catch more clouds!",
	max = "You have as many as you can carry.",
	full = "Your cloud collection is full.",
	robux = "That one is sold for Robux.",
	cooldown = "One moment...",
	not_owned = "Buy it first!",
}

type Row = { item: any, owned: TextLabel, buy: TextButton, wear: TextButton? }

local gui: ScreenGui
local panel: Frame
local view: any = {}
local rows: { Row } = {}
local pages: { [string]: Frame } = {}
local tabs: { [string]: TextButton } = {}
local current = "Movement"

local function commas(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function effectText(item: any): string
	local e = item.effect
	if item.kind == "Pet" then
		return "A pet cloud for your collection"
	elseif e and e.jump then
		return string.format("Jump slot: jump %d%% higher", math.floor(e.jump * 100 + 0.5))
	elseif e and e.walkSpeed then
		return string.format("Speed slot: walk faster (%d)", e.walkSpeed)
	elseif e and e.glideFall then
		return "Glide slot: tap jump in the air to glide"
	elseif item.theme then
		return "Your home island in new colours"
	elseif item.slot and cfg.SlotNames[item.slot] then
		return cfg.SlotNames[item.slot] .. " slot: looks only"
	end
	return "Looks only"
end

local function priceText(item: any): string
	if item.sunbeams then
		local t = UiKit.Icons.Sunbeams .. commas(item.sunbeams)
		if item.fluff then
			t ..= " " .. UiKit.Icons.Fluff .. commas(item.fluff)
		end
		return t
	end
	if item.stormOnly then
		return "Storm prize"
	end
	if item.prize then
		return item.prize
	end
	if item.supporterOnly then
		return "Supporter"
	end
	return if (item.robuxProduct or 0) > 0 then "Robux" else "Soon"
end

local function smallButton(
	parent: Instance,
	name: string,
	text: string,
	width: number,
	color: Color3
): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = UDim2.fromOffset(width, 44)
	b.TextSize = 18
	b.Text = text
	b.Parent = parent
	UiKit.skinButton(b, color)
	return b
end

local function draw()
	local owned = view.owned or {}
	local equipped = view.equipped or {}
	for _, row in rows do
		local item = row.item
		if item.kind == "Pet" then
			local key = item.cloud.type .. ":" .. (item.cloud.variant or "Normal")
			row.owned.Text = string.format("You have %d", (view.cloudKinds or {})[key] or 0)
		else
			row.owned.Text = effectText(item) .. (if (owned[item.id] or 0) > 0 then "  (owned)" else "")
		end
		if row.wear then
			local have = (owned[item.id] or 0) > 0
			row.wear.Visible = have
			local on = equipped[item.slot] == item.id
			if item.slot == "theme" then
				-- an island theme repaints your home island, it isn't worn
				row.wear.Text = if on then "Plain island" else "Use"
			else
				row.wear.Text = if on then "Take off" else "Wear"
			end
			row.buy.Visible = not have
				or (
					item.robuxProduct == nil
					and not item.stormOnly
					and not item.supporterOnly
					and not item.prize
				)
		end
	end
	for kind, tab in tabs do
		tab.BackgroundTransparency = if kind == current then 0 else 0.45
	end
	for kind, page in pages do
		page.Visible = kind == current
	end
end

local function buy(item: any)
	if item.stormOnly then
		HudController.showFeedback("Win it by driving off the Storm King at the plaza!", C.Lilac)
		return
	end
	if item.prize then
		HudController.showFeedback("Earn it at the Grand Sky Plaza: the obby and the Easter eggs!", C.Lilac)
		return
	end
	if item.supporterOnly then
		HudController.showFeedback("It comes with the Supporter Pack (Boosts tab).", C.Lilac)
		return
	end
	if not item.sunbeams then
		if (item.robuxProduct or 0) > 0 then
			MarketplaceService:PromptProductPurchase(player, item.robuxProduct)
		else
			HudController.showFeedback("Coming soon!", C.Lilac)
		end
		return
	end
	local remote = Remotes.get("BuyItem") :: RemoteFunction
	local ok, answer = pcall(remote.InvokeServer, remote, item.id)
	if ok and type(answer) == "table" and answer.ok then
		HudController.showFeedback("You got " .. item.displayName .. "!", C.Mint)
	else
		local why = if ok and type(answer) == "table" then answer.reason else nil
		HudController.showFeedback(REASONS[why or ""] or "That didn't work. Try again.", C.Pink)
	end
end

local function wear(item: any)
	local equipped = view.equipped or {}
	local arg: any = if equipped[item.slot] == item.id then { unequip = item.slot } else item.id
	local remote = Remotes.get("EquipItem") :: RemoteFunction
	local ok, answer = pcall(remote.InvokeServer, remote, arg)
	if not (ok and type(answer) == "table" and answer.ok) then
		local why = if ok and type(answer) == "table" then answer.reason else nil
		HudController.showFeedback(REASONS[why or ""] or "That didn't work. Try again.", C.Pink)
	end
end

local function buildPage(kind: string, parent: Instance): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = kind .. "Page"
	scroll.LayoutOrder = 3
	scroll.Size = UDim2.new(1, 0, 0, 300)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = C.Lilac
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.Parent = parent
	pages[kind] = scroll :: any
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = scroll
	for _, item in Collectables.ofKind(cfg, kind) do
		local row = Instance.new("Frame")
		row.Name = item.id
		row.LayoutOrder = item.order
		row.Size = UDim2.new(1, -12, 0, 60)
		row.BackgroundColor3 = C.White
		row.BackgroundTransparency = 0.2
		row.Parent = scroll
		UiKit.corner(row, UDim.new(0, 14))
		local icon = UiKit.iconBubble(row, item.icon, C.Sky, 48)
		icon.Position = UDim2.fromOffset(6, 6)
		if item.image then
			-- fitted inside the bubble's padding; the emoji stays until it loads
			local pic = Instance.new("ImageLabel")
			pic.Name = "Picture"
			pic.BackgroundTransparency = 1
			pic.Size = UDim2.fromScale(1, 1)
			pic.ScaleType = Enum.ScaleType.Fit
			pic.Image = item.image
			pic.Visible = false
			pic.Parent = icon
			-- the fetch status decides, as for stickers: IsLoaded can stay false
			-- until the row is on screen, and fires no change signal
			task.spawn(function()
				pcall(ContentProvider.PreloadAsync, ContentProvider, { pic }, function(_, status)
					if status == Enum.AssetFetchStatus.Success then
						pic.Visible = true
						icon.TextTransparency = 1
					end
				end)
			end)
		end
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Position = UDim2.fromOffset(62, 6)
		name.Size = UDim2.new(1, -262, 0, 26)
		name.TextScaled = true
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Text = item.displayName
		name.Parent = row
		UiKit.styleText(name, C.Ink)
		local owned = Instance.new("TextLabel")
		owned.BackgroundTransparency = 1
		owned.Position = UDim2.fromOffset(62, 34)
		owned.Size = UDim2.new(1, -262, 0, 18)
		owned.TextScaled = true
		owned.TextXAlignment = Enum.TextXAlignment.Left
		owned.Parent = row
		UiKit.styleText(owned, Color3.fromRGB(120, 110, 150))
		local buttons = Instance.new("Frame")
		buttons.BackgroundTransparency = 1
		buttons.AnchorPoint = Vector2.new(1, 0.5)
		buttons.Position = UDim2.new(1, -6, 0.5, 0)
		buttons.Size = UDim2.fromOffset(196, 48)
		buttons.Parent = row
		local h = Instance.new("UIListLayout")
		h.FillDirection = Enum.FillDirection.Horizontal
		h.HorizontalAlignment = Enum.HorizontalAlignment.Right
		h.VerticalAlignment = Enum.VerticalAlignment.Center
		h.Padding = UDim.new(0, 6)
		h.SortOrder = Enum.SortOrder.LayoutOrder
		h.Parent = buttons
		local wearButton: TextButton? = nil
		if item.slot then
			local w = smallButton(buttons, "Wear", "Wear", 84, C.Mint)
			w.LayoutOrder = 1
			w.Activated:Connect(function()
				wear(item)
			end)
			wearButton = w
		end
		local buyButton = smallButton(buttons, "Buy", priceText(item), 106, C.Sun)
		buyButton.LayoutOrder = 2
		buyButton.TextScaled = true
		if (item.robuxProduct or 0) > 0 then
			-- D8: the Robux price is read live from Roblox, never typed in code
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(item.robuxProduct, Enum.InfoType.Product)
				end)
				if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
					buyButton.Text = "R$ " .. tostring(info.PriceInRobux)
				end
			end)
		end
		buyButton.Activated:Connect(function()
			buy(item)
		end)
		table.insert(rows, { item = item, owned = owned, buy = buyButton, wear = wearButton })
	end
	return scroll
end

local function build()
	gui = HudController.getGui()
	local open = Instance.new("TextButton")
	open.Name = "ShopButton"
	open.Text = "Shop"
	HudController.addMenuButton(open, UiKit.Icons.Shop, C.Peach, 0)

	panel = Instance.new("Frame")
	panel.Name = "ShopPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.94, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = C.Cream
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(560, math.huge)
	limit.Parent = panel
	local pad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[side] = UDim.new(0, 12)
	end
	pad.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 32)
	title.TextScaled = true
	title.Text = "Sky Shop " .. UiKit.Icons.Shop
	title.LayoutOrder = 0
	title.Parent = panel
	UiKit.styleText(title, C.Ink)
	UiKit.skinPanel(panel, C.Peach, title)

	local tabRow = Instance.new("Frame")
	tabRow.Name = "Tabs"
	tabRow.BackgroundTransparency = 1
	tabRow.LayoutOrder = 1
	tabRow.Size = UDim2.new(1, 0, 0, 44)
	tabRow.Parent = panel
	local grid = Instance.new("UIGridLayout")
	-- three item tabs plus Boosts (D7; D45 folded Coils into Movement)
	grid.CellSize = UDim2.fromScale(0.24, 1)
	grid.CellPadding = UDim2.fromScale(0.0133, 0)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = tabRow
	for i, kind in cfg.Kinds do
		local t = Instance.new("TextButton")
		t.Name = kind
		t.LayoutOrder = i
		t.TextScaled = true
		t.Text = cfg.KindNames[kind]
		t.Parent = tabRow
		UiKit.skinButton(t, C.Lilac)
		t.Activated:Connect(function()
			current = kind
			draw()
		end)
		tabs[kind] = t
		buildPage(kind, panel)
	end
	local boostTab = Instance.new("TextButton")
	boostTab.Name = BOOST
	boostTab.LayoutOrder = #cfg.Kinds + 1
	boostTab.TextScaled = true
	boostTab.Text = "Boosts"
	boostTab.Parent = tabRow
	UiKit.skinButton(boostTab, C.Sun)
	boostTab.Activated:Connect(function()
		current = BOOST
		draw()
	end)
	tabs[BOOST] = boostTab
	BoostShop.build(buildPage(BOOST, panel), panel)

	local close = Instance.new("TextButton")
	close.LayoutOrder = 9
	close.Size = UDim2.new(1, 0, 0, 40)
	close.TextSize = 18
	close.Text = "Close"
	close.Parent = panel
	UiKit.skinButton(close, C.Pink)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	open.Activated:Connect(function()
		if panel.Visible then
			panel.Visible = false
		else
			ShopUI.open(current)
		end
	end)
end

-- Opens the shop on the tab for `kind` (Coil, Movement, Pet, Cosmetic or Boost).
function ShopUI.open(kind: string?)
	for _, other in gui:GetChildren() do
		if other ~= panel and other:IsA("Frame") and other.Name:match("Panel$") then
			other.Visible = false
		end
	end
	if kind and pages[kind] then
		current = kind
	end
	draw()
	panel.Visible = true
end

-- A Shop prompt on each plaza stall, made on this client only.
local function stall(part: Instance)
	if not part:IsA("BasePart") or part:FindFirstChild("ShopPrompt") then
		return
	end
	local kind = STALL_KIND[part:GetAttribute("Shop") or ""] or "Movement"
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Shop"
	-- the Boosts stall has no KindNames entry (its tab is not an item kind)
	prompt.ObjectText = cfg.KindNames[kind] or (if kind == BOOST then "Boosts" else kind)
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function()
		ShopUI.open(kind)
	end)
end

function ShopUI.start()
	build()
	ViewStore.onChanged(function(newView)
		if type(newView) == "table" then
			view = newView
			draw()
		end
	end)
	for _, part in CollectionService:GetTagged("ShopStall") do
		stall(part)
	end
	CollectionService:GetInstanceAddedSignal("ShopStall"):Connect(stall)
end

return ShopUI

--!strict
-- D44 (Emile approved 2026-12-11): one Inventory window for everything you
-- own. Tabs: Wearables (hat, face, back, neck), Movement (jump, speed,
-- glide), Pets (companions, D43), Looks (trails, auras, pet and island
-- colours) and Boutique. Wear and Take off go through the same EquipItem
-- remote as the shop; the server checks ownership (ShopService).
-- The Boutique tab only says it is coming: Roblox catalog items for Robux need
-- Emile's own yes on the item list and on going live.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Collectables = require(Shared:WaitForChild("Collectables"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local CollectableConfig = require(Shared.Config:WaitForChild("CollectableConfig"))

local Controllers = script.Parent
local ViewStore = require(Controllers:WaitForChild("ViewStore"))
local HudController = require(Controllers:WaitForChild("HudController"))
local ShopUI = require(Controllers:WaitForChild("ShopUI"))

local InventoryUI = {}

local C = UiKit.Colors
local cfg = CollectableConfig :: any
local _player = Players.LocalPlayer
local TABS = { "Wearables", "Movement", "Pets", "Looks", "Boutique" }
local EMPTY = {
	Wearables = "No wearables yet. Hats, glasses, wings and scarves are in the Sky Shop.",
	Movement = "No movement items yet. Coils, shoes and the glider are in the Sky Shop.",
	Pets = "No companion pets yet. Some come from events and the plaza.",
	Looks = "No looks yet. Trails, auras and colours are in the Sky Shop.",
}
local REASONS = {
	cooldown = "One moment...",
	not_owned = "You don't have that one.",
}

local gui: ScreenGui
local panel: Frame
local view: any = {}
local current = "Wearables"
local tabs: { [string]: TextButton } = {}
local pages: { [string]: ScrollingFrame } = {}
local petsPage: ((ScrollingFrame, any) -> ())? = nil

local function label(parent: Instance, text: string, height: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, -12, 0, height)
	l.TextWrapped = true
	l.TextSize = 18
	l.Text = text
	l.Parent = parent
	UiKit.styleText(l, color)
	return l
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

local function itemRow(parent: Instance, item: any, order: number)
	local equipped = view.equipped or {}
	local on = equipped[item.slot] == item.id
	local row = Instance.new("Frame")
	row.Name = item.id
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -12, 0, 60)
	row.BackgroundColor3 = if on then C.Mint else C.White
	row.BackgroundTransparency = if on then 0.35 else 0.2
	row.Parent = parent
	UiKit.corner(row, UDim.new(0, 14))
	local icon = UiKit.iconBubble(row, item.icon, C.Sky, 48)
	icon.Position = UDim2.fromOffset(6, 6)
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Position = UDim2.fromOffset(62, 6)
	name.Size = UDim2.new(1, -170, 0, 26)
	name.TextScaled = true
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Text = item.displayName
	name.Parent = row
	UiKit.styleText(name, C.Ink)
	local slot = Instance.new("TextLabel")
	slot.BackgroundTransparency = 1
	slot.Position = UDim2.fromOffset(62, 34)
	slot.Size = UDim2.new(1, -170, 0, 18)
	slot.TextScaled = true
	slot.TextXAlignment = Enum.TextXAlignment.Left
	slot.Text = (cfg.SlotNames[item.slot] or item.slot) .. (if on then "  (wearing)" else "")
	slot.Parent = row
	UiKit.styleText(slot, Color3.fromRGB(120, 110, 150))
	local b = Instance.new("TextButton")
	b.Name = "Wear"
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, -6, 0.5, 0)
	b.Size = UDim2.fromOffset(96, 44)
	b.TextSize = 18
	if item.slot == "theme" then
		b.Text = if on then "Plain" else "Use"
	else
		b.Text = if on then "Take off" else "Wear"
	end
	b.Parent = row
	UiKit.skinButton(b, if on then C.Pink else C.Mint)
	b.Activated:Connect(function()
		wear(item)
	end)
end

local function clear(page: ScrollingFrame)
	for _, child in page:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

local function shopButton(page: ScrollingFrame, kind: string)
	local b = Instance.new("TextButton")
	b.Name = "ToShop"
	b.LayoutOrder = 999
	b.Size = UDim2.new(1, -12, 0, 44)
	b.TextSize = 18
	b.Text = "Visit the Sky Shop " .. UiKit.Icons.Shop
	b.Parent = page
	UiKit.skinButton(b, C.Peach)
	b.Activated:Connect(function()
		ShopUI.open(kind)
	end)
end

local function fill(tab: string)
	local page = pages[tab]
	clear(page)
	if tab == "Boutique" then
		label(
			page,
			"The Sky Boutique is coming: real Roblox items you can wear everywhere. It isn't open yet.",
			80,
			C.Ink
		)
		return
	end
	if tab == "Pets" then
		if petsPage then
			petsPage(page, view)
		else
			label(page, EMPTY.Pets, 60, C.Ink)
		end
		return
	end
	local list = Collectables.ownedIn(cfg, view.owned, cfg.SlotGroups[tab])
	for i, item in list do
		itemRow(page, item, i)
	end
	if #list == 0 then
		label(page, EMPTY[tab], 60, C.Ink).LayoutOrder = 0
	end
	shopButton(page, if tab == "Movement" then "Movement" else "Cosmetic")
end

local function draw()
	if not (panel :: Frame?) or not panel.Visible then
		return
	end
	for name, tab in tabs do
		tab.BackgroundTransparency = if name == current then 0 else 0.45
	end
	for name, page in pages do
		page.Visible = name == current
	end
	fill(current)
end

-- Opens the Inventory on `tab` (Wearables, Movement, Pets, Looks, Boutique),
-- closing any other window first.
function InventoryUI.open(tab: string?)
	for _, other in gui:GetChildren() do
		if other ~= panel and other:IsA("Frame") and other.Name:match("Panel$") then
			other.Visible = false
		end
	end
	if tab and pages[tab] then
		current = tab
	end
	panel.Visible = true
	draw()
end

-- D43: the companion pets controller fills the Pets tab. `fn(page, view)`
-- adds rows to the page each time it is drawn.
function InventoryUI.setPetsPage(fn: (ScrollingFrame, any) -> ())
	petsPage = fn
	draw()
end

-- Redraws the open tab (after a change the view doesn't carry).
function InventoryUI.refresh()
	draw()
end

local function build()
	gui = HudController.getGui()
	local open = Instance.new("TextButton")
	open.Name = "InventoryButton"
	open.Text = "Inventory"
	HudController.addMenuButton(open, UiKit.Icons.Inventory, C.Lilac, 0)

	panel = Instance.new("Frame")
	panel.Name = "InventoryPanel"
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
	title.Text = "Inventory " .. UiKit.Icons.Inventory
	title.LayoutOrder = 0
	title.Parent = panel
	UiKit.styleText(title, C.Ink)
	UiKit.skinPanel(panel, C.Lilac, title)

	local tabRow = Instance.new("Frame")
	tabRow.Name = "Tabs"
	tabRow.BackgroundTransparency = 1
	tabRow.LayoutOrder = 1
	tabRow.Size = UDim2.new(1, 0, 0, 44)
	tabRow.Parent = panel
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromScale(0.192, 1)
	grid.CellPadding = UDim2.fromScale(0.01, 0)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = tabRow
	for i, name in TABS do
		local t = Instance.new("TextButton")
		t.Name = name
		t.LayoutOrder = i
		t.TextScaled = true
		t.Text = name
		t.Parent = tabRow
		UiKit.skinButton(t, if name == "Boutique" then C.Sun else C.Lilac)
		t.Activated:Connect(function()
			current = name
			draw()
		end)
		tabs[name] = t
		local scroll = Instance.new("ScrollingFrame")
		scroll.Name = name .. "Page"
		scroll.LayoutOrder = 3
		scroll.Size = UDim2.new(1, 0, 0, 300)
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.ScrollBarThickness = 8
		scroll.ScrollBarImageColor3 = C.Lilac
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.CanvasSize = UDim2.new()
		scroll.Visible = false
		scroll.Parent = panel
		local list = Instance.new("UIListLayout")
		list.Padding = UDim.new(0, 8)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = scroll
		pages[name] = scroll
	end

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
			InventoryUI.open(current)
		end
	end)
end

function InventoryUI.start()
	build()
	ViewStore.onChanged(function(newView)
		if type(newView) == "table" then
			view = newView
			draw()
		end
	end)
end

return InventoryUI

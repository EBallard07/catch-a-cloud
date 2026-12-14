--!strict
-- Upgrade panel (D17). Opened only when the player taps the Upgrades button;
-- never pops up by itself. Shows each upgrade's level, next effect and price,
-- and sends a buy request. The server decides; the next view redraws.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiMath = require(Shared:WaitForChild("UiMath"))
local UpgradeConfig = require(Shared.Config:WaitForChild("UpgradeConfig"))

local ViewStore = require(script.Parent:WaitForChild("ViewStore"))
local PenController = require(script.Parent:WaitForChild("PenController"))
local HudController = require(script.Parent:WaitForChild("HudController"))

local UpgradeUI = {}

local _player = Players.LocalPlayer
local view: any = nil
local panel: Frame
local rows: Frame
local busy = false

local CREAM = Color3.fromRGB(255, 250, 238)
local INK = Color3.fromRGB(60, 64, 90)
local SUN = Color3.fromRGB(255, 196, 70)
local GREY = Color3.fromRGB(225, 222, 214)
local GOOD = Color3.fromRGB(255, 226, 120)
local SOFT = Color3.fromRGB(220, 230, 255)

local REASON_TEXT = {
	cooldown = "One moment...",
	not_ready = "Loading your save, one moment...",
	cant_afford = "Not enough Sunbeams or fluff yet.",
	maxed = "That upgrade is maxed out.",
}

local function sortedUpgrades(): { any }
	local list = {}
	for _, upgrade in UpgradeConfig do
		table.insert(list, upgrade)
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end
local UPGRADES = sortedUpgrades()

local function round(inst: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = inst
end

local function text(parent: Instance, value: string, height: number, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, height)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextColor3 = color or INK
	l.Text = value
	l.Parent = parent
	return l
end

local function buy(id: string)
	if busy then
		return
	end
	busy = true
	local remote = Remotes.get("BuyUpgrade") :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, id)
	busy = false
	if ok and type(result) == "table" and result.ok then
		HudController.showFeedback("Upgraded!", GOOD, 2)
	else
		local reason = if ok and type(result) == "table" then result.reason else nil
		HudController.showFeedback(REASON_TEXT[reason or ""] or "Couldn't buy that.", SOFT)
	end
end

local function draw()
	if not panel.Visible or not view then
		return
	end
	for _, child in rows:GetChildren() do
		if child:IsA("Frame") then -- the rows; the list layout stays
			child:Destroy()
		end
	end
	for i, upgrade in UPGRADES do
		local level = view.upgrades[upgrade.id] or 0
		local tier = upgrade.tiers[level + 1]
		-- D53: five upgrades now, so each is one compact row (name and effect
		-- on the left, the buy button on the right) in a scrolling list
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -8, 0, 52)
		row.BackgroundTransparency = 1
		row.Parent = rows

		local words = Instance.new("Frame")
		words.BackgroundTransparency = 1
		words.Size = UDim2.fromScale(0.56, 1)
		words.Parent = row
		local name =
			text(words, string.format("%s  ·  %d/%d", upgrade.displayName, level, #upgrade.tiers), 26)
		name.Position = UDim2.fromOffset(0, 0)
		if tier then
			local detail = text(
				words,
				string.format(upgrade.describe, tier.shown or tostring(tier.effect)),
				20,
				Color3.fromRGB(110, 112, 130)
			)
			detail.Position = UDim2.fromOffset(0, 28)
		end

		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.fromScale(1, 0.5)
		button.Size = UDim2.new(0.42, 0, 0, 46)
		button.Font = Enum.Font.FredokaOne
		button.TextScaled = true
		button.TextColor3 = INK
		round(button, 12)
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 6)
		padding.PaddingRight = UDim.new(0, 6)
		padding.PaddingTop = UDim.new(0, 4)
		padding.PaddingBottom = UDim.new(0, 4)
		padding.Parent = button
		if tier then
			local affordable = view.currency >= tier.sunbeams and view.fluff >= tier.fluff
			button.Text =
				string.format("%s Sunbeams\n+ %d Fluff", UiMath.shortPrice(tier.sunbeams), tier.fluff)
			button.BackgroundColor3 = if affordable then SUN else GREY
			button.AutoButtonColor = affordable
			if affordable then
				button.Activated:Connect(function()
					buy(upgrade.id)
				end)
			end
		else
			button.Text = "Maxed out"
			button.BackgroundColor3 = GREY
			button.AutoButtonColor = false
		end
		button.Parent = row
	end
end

local function build()
	local gui = HudController.getGui()

	local open = Instance.new("TextButton")
	open.Name = "UpgradesButton"
	open.Text = "Upgrades"
	HudController.addMenuButton(open, UiKit.Icons.Upgrades, UiKit.Colors.Mint, 1) -- D27 S2b dock

	panel = Instance.new("Frame")
	panel.Name = "UpgradePanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.9, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = CREAM
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	round(panel, 16)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(440, math.huge)
	limit.Parent = panel
	local pad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[side] = UDim.new(0, 14)
	end
	pad.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	local title = text(panel, "Upgrades", 32)
	title.LayoutOrder = 1
	UiKit.skinPanel(panel, UiKit.Colors.Mint, title, UiKit.Icons.Upgrades)
	title.TextXAlignment = Enum.TextXAlignment.Center

	-- D53: a scrolling list, so five upgrades fit a 381-pixel-tall phone (D34)
	local scroller = Instance.new("ScrollingFrame")
	scroller.LayoutOrder = 2
	scroller.Size = UDim2.new(1, 0, 0, 220)
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.ScrollBarThickness = 6
	scroller.ScrollingDirection = Enum.ScrollingDirection.Y
	scroller.CanvasSize = UDim2.new()
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.Parent = panel
	rows = scroller :: any
	local rowList = Instance.new("UIListLayout")
	rowList.Padding = UDim.new(0, 8)
	rowList.SortOrder = Enum.SortOrder.LayoutOrder
	rowList.Parent = rows

	local close = Instance.new("TextButton")
	close.LayoutOrder = 3
	close.Size = UDim2.new(1, 0, 0, 40)
	close.Font = Enum.Font.FredokaOne
	close.TextSize = 18
	close.TextColor3 = INK
	close.Text = "Close"
	close.Parent = panel
	UiKit.skinButton(close, UiKit.Colors.Pink)

	open.Activated:Connect(function()
		PenController.closePanel() -- one panel at a time
		panel.Visible = not panel.Visible
		draw()
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
end

function UpgradeUI.start()
	build()
	ViewStore.onChanged(function(newView)
		if type(newView) == "table" then
			view = newView
			draw()
		end
	end)
end

return UpgradeUI

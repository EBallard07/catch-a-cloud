--!strict
-- My Island (D27 S5): the game's goal on one panel, in three tabs.
--   Grow: the island level, the Island Score, what the next level needs
--   (Sunbeams, fluff and catches, each ticked when there is enough) and a big
--   Grow button. When the island grows: toast, fanfare, confetti and Nimbus.
--   Decor (S5c): the decor shop. Buy an item with Sunbeams, then Place it in
--   the next empty spot, or in the spot picked by tapping a glowing ring on the
--   island (IslandUI.openDecor). Each placed item adds Island Score.
--   Castle (D46 to D51): castle styles and colours, drawn by KingdomUI.
-- Display only: the server checks and pays for everything.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Island = require(Shared:WaitForChild("Island"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiMath = require(Shared:WaitForChild("UiMath"))

local ViewStore = require(script.Parent:WaitForChild("ViewStore"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local DecorConfig = require(Shared.Config:WaitForChild("DecorConfig"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local PenController = require(Controllers:WaitForChild("PenController"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))
local SoundController = require(Controllers:WaitForChild("SoundController"))
local NimbusController = require(Controllers:WaitForChild("NimbusController"))
local KingdomUI = require(Controllers:WaitForChild("KingdomUI"))

local IslandUI = {}

local C = UiKit.Colors
local GREY = Color3.fromRGB(190, 188, 200)
local cfg = IslandConfig :: any
local decor = DecorConfig :: any
local view: any = nil
local lastLevel: number? = nil
local busy = false
local tab = "Grow"
local targetSlot: number? = nil -- a spot picked on the island, or nil for the next empty one

local gui: ScreenGui
local panel: Frame
local pages: { [string]: Frame } = {}
local tabButtons: { [string]: TextButton } = {}
local levelText: TextLabel
local scoreText: TextLabel
local needRows: { TextLabel } = {}
local growButton: TextButton
local nextText: TextLabel -- D37: the building the next level builds
local builtText: TextLabel -- D37: what this island has built
local slotsText: TextLabel
type Row = { item: any, owned: TextLabel, buy: TextButton, place: TextButton }
local shopRows: { Row } = {}

local REASON_TEXT = {
	catches = "Catch a few more clouds first!",
	sunbeams = "Not enough Sunbeams yet.",
	fluff = "Not enough fluff yet.",
	max_level = "Your island is fully grown!",
	cooldown = "One moment...",
	not_ready = "Loading your save, one moment...",
	too_many = "You have lots of those already!",
	none_left = "Buy another one first!",
	same = "That's already there!",
	bad_slot = "That spot isn't open yet.",
	empty = "That spot is already empty.",
}
for reason, text in KingdomUI.REASON_TEXT do
	REASON_TEXT[reason] = text
end

local function commas(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local function label(parent: Instance, value: string, height: number, order: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, height)
	l.TextScaled = true
	l.Text = value
	l.LayoutOrder = order
	l.Parent = parent
	UiKit.styleText(l, C.Ink)
	return l
end

local function column(parent: Instance, order: number): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 0)
	f.AutomaticSize = Enum.AutomaticSize.Y
	f.LayoutOrder = order
	f.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = f
	return f
end

local function drawGrow()
	local level = view.island.level
	levelText.Text = string.format("Level %d of %d", level, cfg.MaxLevel)
	scoreText.Text = string.format("Island Score: %s", commas(view.islandScore or 0))
	local built = Island.buildings(cfg, level)
	local names = {}
	for _, b in built do
		table.insert(names, b.icon)
	end
	builtText.Visible = #built > 0
	builtText.Text = "Built: " .. table.concat(names, " ")
	local coming = Island.buildingAt(cfg, level + 1)
	nextText.Visible = coming ~= nil
	if coming then
		nextText.Text = string.format("Next: %s %s. %s", coming.icon, coming.name, coming.text)
	end
	local nextDef = Island.nextLevel(cfg, level)
	if not nextDef then
		for i, row in needRows do
			row.Visible = i == 1
		end
		needRows[1].Text = "Your island is fully grown! 🏰"
		growButton.Visible = false
		return
	end
	local have = { view.currency or 0, view.fluff or 0, view.catchTotal or 0 }
	local need = { nextDef.sunbeams, nextDef.fluff, nextDef.catches }
	names = {
		UiKit.Icons.Sunbeams .. " Sunbeams",
		UiKit.Icons.Fluff .. " fluff",
		UiKit.Icons.Quest .. " catches",
	}
	local ready = true
	for i, row in needRows do
		row.Visible = need[i] > 0 -- a level that needs no fluff does not list it
		local enough = have[i] >= need[i]
		ready = ready and enough
		row.Text = if enough
			then string.format("✅ %s %s", UiMath.shortPrice(need[i]), names[i])
			else string.format(
				"%s / %s %s",
				UiMath.shortPrice(have[i]),
				UiMath.shortPrice(need[i]),
				names[i]
			)
	end
	growButton.Visible = true
	growButton.Text = string.format("Grow to level %d!", level + 1)
	UiKit.tintButton(growButton, if ready then C.Mint else GREY)
end

local function drawDecor()
	local island = view.island
	local slots = Island.slots(cfg, island.level)
	local used = 0
	for n = 1, slots do
		if island.decor[tostring(n)] then
			used += 1
		end
	end
	slotsText.Text = if targetSlot
		then string.format("Pick something for spot %d!", targetSlot)
		else string.format("Spots used: %d of %d", used, slots)
	for _, row in shopRows do
		local id = row.item.id
		local owned = island.items[id] or 0
		local spare = owned - Island.placedCount(island, id)
		row.owned.Text = string.format("+%d points · you have %d", row.item.points, owned)
		UiKit.tintButton(row.buy, if (view.currency or 0) >= row.item.price then C.Sun else GREY)
		row.place.Visible = spare > 0
	end
end

local function draw()
	if not panel or not view or type(view.island) ~= "table" then
		return
	end
	for name, page in pages do
		page.Visible = name == tab
		UiKit.tintButton(tabButtons[name], if name == tab then C.Sun else GREY)
	end
	if tab == "Grow" then
		drawGrow()
	elseif tab == "Castle" then
		KingdomUI.draw(view)
	else
		drawDecor()
	end
end

-- Calls a RemoteFunction once at a time; returns the result table, or nil after
-- showing why it failed.
local function ask(remoteName: string, ...: any): any
	if busy then
		return nil
	end
	busy = true
	local remote = Remotes.get(remoteName) :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, ...)
	busy = false
	if not (ok and type(result) == "table") then
		HudController.showFeedback("Something went wrong. Try again.")
		return nil
	elseif not result.ok then
		HudController.showFeedback(REASON_TEXT[result.reason or ""] or "Not yet!")
		return nil
	end
	return result
end

local function grow()
	ask("GrowIsland") -- success is cheered when the new view arrives (celebrate below)
end

local function buy(item: any)
	if ask("BuyDecor", item.id) then
		SoundController.play("coin")
		HudController.showFeedback(string.format("You got a %s! Now tap Place.", item.displayName), C.Sun)
	end
end

local function place(item: any)
	if not view then
		return
	end
	local slot = targetSlot or Island.firstEmptySlot(view.island, cfg)
	if not slot then
		HudController.showFeedback("Every spot is full! Grow your island for more spots.", C.Sky, 3)
		return
	end
	if ask("PlaceDecor", slot, item.id) then
		targetSlot = nil
		SoundController.play("star")
		NimbusController.cheer(true)
		HudController.showFeedback(
			string.format("%s placed on your island! %s", item.displayName, item.icon),
			C.Mint
		)
	end
end

local function celebrate(level: number)
	local b = Island.buildingAt(cfg, level)
	HudController.showFeedback(
		if b
			then string.format("Level %d! You built the %s %s: %s", level, b.name, b.icon, b.text)
			else string.format("Your island grew to level %d! 🏝️", level),
		C.Sun,
		if b then 5 else 3
	)
	SoundController.play("levelUp")
	NimbusController.tip("levelUp")
	NimbusController.cheer(false)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		EffectsController.burst(root.Position + Vector3.new(0, 3, 0), C.Sun, 60)
	end
end

local function buildGrowPage(parent: Frame)
	local page = column(parent, 3)
	page.Name = "GrowPage"
	pages.Grow = page
	levelText = label(page, "Level 1", 34, 1)
	scoreText = label(page, "Island Score: 0", 24, 2)
	local goal = label(page, "Grow the best sky island!", 22, 3)
	goal.TextColor3 = Color3.fromRGB(120, 110, 150)
	for i = 1, 3 do
		needRows[i] = label(page, "", 26, 3 + i)
	end
	nextText = label(page, "", 44, 7)
	nextText.TextColor3 = Color3.fromRGB(110, 90, 170)
	builtText = label(page, "", 28, 8)
	growButton = Instance.new("TextButton")
	growButton.Name = "Grow"
	growButton.LayoutOrder = 9
	growButton.Size = UDim2.new(1, 0, 0, 56)
	growButton.TextSize = 24
	growButton.Text = "Grow!"
	growButton.Parent = page
	UiKit.skinButton(growButton, C.Mint, UiKit.Icons.Island)
	growButton.Activated:Connect(grow)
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
	b.TextSize = 20
	b.Text = text
	b.Parent = parent
	UiKit.skinButton(b, color)
	return b
end

local function buildDecorPage(parent: Frame)
	local page = column(parent, 4)
	page.Name = "DecorPage"
	pages.Decor = page
	slotsText = label(page, "", 26, 1)
	local hint = label(page, "Tap a glowing ring on your island to pick a spot.", 18, 2)
	hint.TextColor3 = Color3.fromRGB(120, 110, 150)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Shop"
	scroll.LayoutOrder = 3
	scroll.Size = UDim2.new(1, 0, 0, 290)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = C.Lilac
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.Parent = page
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = scroll

	local items = {}
	for _, item in decor.Items do
		table.insert(items, item)
	end
	table.sort(items, function(a, b)
		return a.order < b.order
	end)
	for _, item in items do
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
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Position = UDim2.fromOffset(62, 6)
		name.Size = UDim2.new(1, -250, 0, 26)
		name.TextScaled = true
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Text = item.displayName
		name.Parent = row
		UiKit.styleText(name, C.Ink)
		local owned = Instance.new("TextLabel")
		owned.BackgroundTransparency = 1
		owned.Position = UDim2.fromOffset(62, 34)
		owned.Size = UDim2.new(1, -250, 0, 18)
		owned.TextScaled = true
		owned.TextXAlignment = Enum.TextXAlignment.Left
		owned.Parent = row
		UiKit.styleText(owned, Color3.fromRGB(120, 110, 150))
		local buttons = Instance.new("Frame")
		buttons.BackgroundTransparency = 1
		buttons.AnchorPoint = Vector2.new(1, 0.5)
		buttons.Position = UDim2.new(1, -6, 0.5, 0)
		buttons.Size = UDim2.fromOffset(180, 48)
		buttons.Parent = row
		local h = Instance.new("UIListLayout")
		h.FillDirection = Enum.FillDirection.Horizontal
		h.HorizontalAlignment = Enum.HorizontalAlignment.Right
		h.VerticalAlignment = Enum.VerticalAlignment.Center
		h.Padding = UDim.new(0, 6)
		h.SortOrder = Enum.SortOrder.LayoutOrder
		h.Parent = buttons
		local placeButton = smallButton(buttons, "Place", "Place", 78, C.Mint)
		placeButton.LayoutOrder = 1
		local buyButton = smallButton(buttons, "Buy", UiKit.Icons.Sunbeams .. commas(item.price), 94, C.Sun)
		buyButton.LayoutOrder = 2
		buyButton.Activated:Connect(function()
			buy(item)
		end)
		placeButton.Activated:Connect(function()
			place(item)
		end)
		table.insert(shopRows, { item = item, owned = owned, buy = buyButton, place = placeButton })
	end
end

local function show(which: string)
	PenController.closePanel() -- one panel at a time
	for _, other in gui:GetChildren() do
		if other ~= panel and other:IsA("Frame") and other.Name:match("Panel$") then
			other.Visible = false
		end
	end
	tab = which
	panel.Visible = true
	draw()
end

local function build()
	gui = HudController.getGui()
	local open = Instance.new("TextButton")
	open.Name = "IslandButton"
	open.Text = "My Island"
	HudController.addMenuButton(open, UiKit.Icons.Island, C.Sun, -2) -- the goal comes first, then Visit

	panel = Instance.new("Frame")
	panel.Name = "IslandPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.9, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = C.Cream
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(460, math.huge)
	limit.Parent = panel
	local pad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[side] = UDim.new(0, 14)
	end
	pad.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = panel

	local title = label(panel, "My Island", 32, 1)
	UiKit.skinPanel(panel, C.Sun, title, UiKit.Icons.Island)

	-- the two tabs
	local tabs = Instance.new("Frame")
	tabs.BackgroundTransparency = 1
	tabs.LayoutOrder = 2
	tabs.Size = UDim2.new(1, 0, 0, 48)
	tabs.Parent = panel
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.HorizontalAlignment = Enum.HorizontalAlignment.Center
	row.Padding = UDim.new(0, 10)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Parent = tabs
	-- D41 (Emile approved 2026-12-11): My Island takes you home in one tap
	local goHome = Instance.new("TextButton")
	goHome.Name = "TeleportHome"
	goHome.LayoutOrder = 0
	goHome.Size = UDim2.new(0.23, 0, 0, 44)
	goHome.TextSize = 20
	goHome.Text = "Home"
	goHome.Parent = tabs
	UiKit.skinButton(goHome, C.Mint, UiKit.Icons.Island)
	goHome.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		local remote = Remotes.get("GoHome") :: RemoteFunction
		local ok, result = pcall(remote.InvokeServer, remote)
		busy = false
		if ok and type(result) == "table" and result.ok then
			panel.Visible = false
		elseif ok and type(result) == "table" and result.reason == "cooldown" then
			HudController.showFeedback("One moment...")
		else
			HudController.showFeedback("Can't go home right now. Try again.")
		end
	end)
	for i, name in { "Grow", "Decor", "Castle" } do
		local b = Instance.new("TextButton")
		b.Name = name .. "Tab"
		b.LayoutOrder = i
		b.Size = UDim2.new(0.23, 0, 0, 44)
		b.TextSize = 20
		b.Text = name
		b.Parent = tabs
		UiKit.skinButton(b, C.Sun)
		b.Activated:Connect(function()
			tab = name
			if name == "Grow" then
				targetSlot = nil
			end
			draw()
		end)
		tabButtons[name] = b
	end

	buildGrowPage(panel)
	buildDecorPage(panel)
	pages.Castle = KingdomUI.build(panel, {
		ask = ask,
		label = label,
		commas = commas,
		toast = HudController.showFeedback,
	}, 5)

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.LayoutOrder = 10
	close.Size = UDim2.new(1, 0, 0, 44)
	close.TextSize = 20
	close.Text = "Close"
	close.Parent = panel
	UiKit.skinButton(close, C.Pink)
	close.Activated:Connect(function()
		panel.Visible = false
		targetSlot = nil
	end)

	open.Activated:Connect(function()
		if panel.Visible then
			panel.Visible = false
		else
			targetSlot = nil
			show("Grow")
		end
	end)
end

-- Opens the Decor tab, aimed at spot `slot` if given (a glowing ring tapped on the island).
function IslandUI.openDecor(slot: number?)
	targetSlot = slot
	show("Decor")
end

-- Opens the Grow tab (the HUD's "next level" line, 2026-12-16).
function IslandUI.openGrow()
	targetSlot = nil
	show("Grow")
end

function IslandUI.start()
	build();
	(Remotes.get("IslandFeed") :: RemoteEvent).OnClientEvent:Connect(function(kind: any, ...)
		if kind == "style" then
			KingdomUI.onFeed((...))
		end
	end)
	ViewStore.onChanged(function(newView)
		if type(newView) ~= "table" then
			return
		end
		view = newView
		local level = if type(view.island) == "table" then view.island.level else nil
		if type(level) == "number" then
			if lastLevel and level > lastLevel then
				celebrate(level)
			end
			lastLevel = level
		end
		draw()
	end)
end

return IslandUI

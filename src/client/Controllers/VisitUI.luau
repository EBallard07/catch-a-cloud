--!strict
-- Visiting other islands (D27 S6, PLAN.md section 22).
--   Visit panel (dock): everyone else in the server with their island level
--   and score, best first, each with a Visit button, plus Go home.
--   At someone else's island: a "Cheer" prompt on each pen with a cloud (D31) and a
--   "Give a Heart" prompt on their sign. The server checks everything (range,
--   once a day, daily caps) and tells the owner, who sees a friendly toast.
-- Prompts appear only on islands owned by someone else.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local Worlds = require(Shared:WaitForChild("Worlds"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local PenController = require(Controllers:WaitForChild("PenController"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))
local ViewStore = require(Controllers:WaitForChild("ViewStore"))
local SoundController = require(Controllers:WaitForChild("SoundController"))
local NimbusController = require(Controllers:WaitForChild("NimbusController"))

local VisitUI = {}

local C = UiKit.Colors
local player = Players.LocalPlayer
local gui: ScreenGui
local panel: Frame
local list: ScrollingFrame
local emptyText: TextLabel
local worldRow: ScrollingFrame
local view: any = nil
local busy = false

local REASON_TEXT = {
	cooldown = "One moment...",
	gone = "They just left the game.",
	too_far = "Walk a little closer!",
	watered = "You already cheered this one today!",
	tired = "That's lots of kindness today! Come back tomorrow.",
	given = "You already gave this island a Heart today!",
	ready = "It's ready to pick! Only its owner can pick it.",
	empty = "That pen is empty.",
	borrowed = "That cloud is out on loan. Cheer it when it's home!",
	self = "That's your own island!",
	no_home = "Your island is still getting ready, one moment...",
	not_ready = "Loading your save, one moment...",
	locked = "That world isn't open yet. Finish its goals first!",
	already_here = "You're already there!",
	no_world = "That world isn't ready yet.",
}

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
		HudController.showFeedback(REASON_TEXT[result.reason or ""] or "Not right now!")
		return nil
	end
	return result
end

local function ownerName(userId: number): string
	local owner = Players:GetPlayerByUserId(userId)
	return if owner then owner.DisplayName else "Someone"
end

-- the visit list ---------------------------------------------------------

local function rowFor(other: Player, order: number)
	local row = Instance.new("Frame")
	row.Name = "Row_" .. other.UserId
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -12, 0, 60)
	row.BackgroundColor3 = C.White
	row.BackgroundTransparency = 0.2
	row.Parent = list
	UiKit.corner(row, UDim.new(0, 14))
	local icon = UiKit.iconBubble(row, UiKit.Icons.Island, C.Mint, 48)
	icon.Position = UDim2.fromOffset(6, 6)
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Position = UDim2.fromOffset(62, 6)
	name.Size = UDim2.new(1, -300, 0, 26)
	name.TextScaled = true
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Text = other.DisplayName
	name.Parent = row
	UiKit.styleText(name, C.Ink)
	local info = Instance.new("TextLabel")
	info.BackgroundTransparency = 1
	info.Position = UDim2.fromOffset(62, 34)
	info.Size = UDim2.new(1, -300, 0, 18)
	info.TextScaled = true
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.Text = string.format(
		"Level %d · %d points",
		other:GetAttribute("IslandLevel") or 1,
		other:GetAttribute("IslandScore") or 0
	)
	info.Parent = row
	UiKit.styleText(info, Color3.fromRGB(120, 110, 150))
	local go = Instance.new("TextButton")
	go.Name = "Visit"
	go.AnchorPoint = Vector2.new(1, 0.5)
	go.Position = UDim2.new(1, -6, 0.5, 0)
	go.Size = UDim2.fromOffset(80, 44)
	go.TextSize = 18
	go.Text = "Visit"
	go.Parent = row
	UiKit.skinButton(go, C.Mint)
	-- D28d: give a gift anywhere; trade in the plaza Trade Circle
	for i, info in { { "Gift", C.Peach }, { "Trade", C.Sun } } do
		local b = Instance.new("TextButton")
		b.Name = info[1]
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, -6 - 86 - (i - 1) * 76, 0.5, 0)
		b.Size = UDim2.fromOffset(70, 44)
		b.TextSize = 18
		b.Text = info[1]
		b.Parent = row
		UiKit.skinButton(b, info[2] :: Color3)
		b.Activated:Connect(function()
			local TradeUI = require(Controllers:WaitForChild("TradeUI")) :: any
			panel.Visible = false
			if i == 1 then
				TradeUI.openGift(other)
			else
				TradeUI.request(other)
			end
		end)
	end
	go.Activated:Connect(function()
		if ask("VisitIsland", other.UserId) then
			panel.Visible = false
			SoundController.play("swish")
			HudController.showFeedback(
				string.format("Welcome to %s's island! %s", other.DisplayName, UiKit.Icons.Island),
				C.Mint
			)
		end
	end)
end

local function drawList()
	if not panel or not panel.Visible then
		return
	end
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local others = {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			table.insert(others, other)
		end
	end
	table.sort(others, function(a, b)
		local sa, sb = a:GetAttribute("IslandScore") or 0, b:GetAttribute("IslandScore") or 0
		if sa ~= sb then
			return sa > sb
		end
		return a.UserId < b.UserId
	end)
	for i, other in others do
		rowFor(other, i)
	end
	emptyText.Visible = #others == 0
	list.Visible = #others > 0
end

-- W4 (Emile approved 2026-12-17): a Travel button for every opened Sky World,
-- so the walk to its gate is optional. The server checks it is open.
local function drawWorlds()
	if not worldRow then
		return
	end
	for _, child in worldRow:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	local cfg = WorldConfig :: any
	local shown = 0
	for i, id in cfg.Order do
		local def = cfg.Worlds[id]
		if id ~= cfg.Hub and def and view and Worlds.isOpen(cfg, view, id) then
			shown += 1
			local b = Instance.new("TextButton")
			b.Name = "Travel_" .. id
			b.LayoutOrder = i
			b.Size = UDim2.fromOffset(150, 44)
			b.TextSize = 17
			b.Text = def.displayName
			b.Parent = worldRow
			UiKit.skinButton(b, def.accent or C.Sky)
			b.Activated:Connect(function()
				if ask("TravelToWorld", id) then
					panel.Visible = false
					SoundController.play("swish")
					HudController.showFeedback("Welcome to " .. def.displayName .. "!", C.Mint, 2.5)
				end
			end)
		end
	end
	local holder = worldRow.Parent :: GuiObject
	holder.Visible = shown > 0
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

local function build()
	gui = HudController.getGui()
	local open = Instance.new("TextButton")
	open.Name = "VisitButton"
	open.Text = "Visit"
	HudController.addMenuButton(open, UiKit.Icons.Visit, C.Mint, -1)

	panel = Instance.new("Frame")
	panel.Name = "VisitPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.9, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = C.Cream
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(440, math.huge)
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

	local title = label(panel, "Visit Islands", 32, 1)
	UiKit.skinPanel(panel, C.Mint, title, UiKit.Icons.Visit)
	local hint = label(panel, "Cheer their clouds and give a Heart!", 20, 2)
	hint.TextColor3 = Color3.fromRGB(120, 110, 150)
	emptyText = label(panel, "No one else is here yet. Invite a friend!", 24, 3)

	list = Instance.new("ScrollingFrame")
	list.Name = "Islands"
	list.LayoutOrder = 4
	list.Size = UDim2.new(1, 0, 0, 260)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = C.Mint
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel
	local rows = Instance.new("UIListLayout")
	rows.Padding = UDim.new(0, 8)
	rows.SortOrder = Enum.SortOrder.LayoutOrder
	rows.Parent = list

	-- D36: Go home and Plaza share one row, so the panel keeps its D34 phone height
	local trips = Instance.new("Frame")
	trips.Name = "Trips"
	trips.LayoutOrder = 9
	trips.Size = UDim2.new(1, 0, 0, 48)
	trips.BackgroundTransparency = 1
	trips.Parent = panel
	local tripRow = Instance.new("UIListLayout")
	tripRow.FillDirection = Enum.FillDirection.Horizontal
	tripRow.Padding = UDim.new(0, 8)
	tripRow.SortOrder = Enum.SortOrder.LayoutOrder
	tripRow.Parent = trips

	local home = Instance.new("TextButton")
	home.Name = "GoHome"
	home.LayoutOrder = 1
	home.Size = UDim2.new(0.5, -4, 1, 0)
	home.TextSize = 22
	home.Text = "Go home"
	home.Parent = trips
	UiKit.skinButton(home, C.Sun, UiKit.Icons.Island)
	home.Activated:Connect(function()
		if ask("GoHome") then
			panel.Visible = false
		end
	end)

	local plaza = Instance.new("TextButton")
	plaza.Name = "GoPlaza"
	plaza.LayoutOrder = 2
	plaza.Size = UDim2.new(0.5, -4, 1, 0)
	plaza.TextSize = 22
	plaza.Text = "Plaza"
	plaza.Parent = trips
	UiKit.skinButton(plaza, C.Mint, UiKit.Icons.Visit)
	plaza.Activated:Connect(function()
		if ask("VisitPlaza") then
			panel.Visible = false
		end
	end)

	-- W4: Travel to an opened Sky World
	local travel = Instance.new("Frame")
	travel.Name = "Travel"
	travel.LayoutOrder = 8
	travel.Size = UDim2.new(1, 0, 0, 78)
	travel.BackgroundTransparency = 1
	travel.Visible = false
	travel.Parent = panel
	local travelTitle = label(travel, "Travel to a Sky World", 22, 1)
	travelTitle.TextColor3 = Color3.fromRGB(120, 110, 150)
	worldRow = Instance.new("ScrollingFrame")
	worldRow.Name = "Worlds"
	worldRow.Position = UDim2.fromOffset(0, 26)
	worldRow.Size = UDim2.new(1, 0, 0, 52)
	worldRow.BackgroundTransparency = 1
	worldRow.BorderSizePixel = 0
	worldRow.ScrollBarThickness = 4
	worldRow.ScrollingDirection = Enum.ScrollingDirection.X
	worldRow.AutomaticCanvasSize = Enum.AutomaticSize.X
	worldRow.CanvasSize = UDim2.new()
	worldRow.Parent = travel
	local worldLayout = Instance.new("UIListLayout")
	worldLayout.FillDirection = Enum.FillDirection.Horizontal
	worldLayout.Padding = UDim.new(0, 8)
	worldLayout.SortOrder = Enum.SortOrder.LayoutOrder
	worldLayout.Parent = worldRow
	ViewStore.onChanged(function(newView: any)
		if type(newView) == "table" then
			view = newView
			drawWorlds()
		end
	end)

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
	end)

	open.Activated:Connect(function()
		if panel.Visible then
			panel.Visible = false
			return
		end
		VisitUI.open()
	end)
end

-- Goes to someone's island, with the usual messages (the plaza showcase, D36).
function VisitUI.visit(userId: number): boolean
	return ask("VisitIsland", userId) ~= nil
end

-- Shows the Visit list (its button, or the plaza's Gift Post, D36).
function VisitUI.open()
	if not panel then
		return
	end
	PenController.closePanel()
	for _, other in gui:GetChildren() do
		if other ~= panel and other:IsA("Frame") and other.Name:match("Panel$") then
			other.Visible = false
		end
	end
	panel.Visible = true
	drawList()
	NimbusController.tip("visit")
end

-- prompts on other players' islands ---------------------------------------

local function newPrompt(parent: Instance, action: string, object: string): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "VisitPrompt"
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 10
	prompt.HoldDuration = 0
	prompt.Parent = parent
	return prompt
end

local homeConnections: { [Model]: { RBXScriptConnection } } = {}

local function clearHome(home: Model)
	for _, c in homeConnections[home] or {} do
		c:Disconnect()
	end
	homeConnections[home] = nil
	for _, d in home:GetDescendants() do
		if d:IsA("ProximityPrompt") and d.Name == "VisitPrompt" then
			d:Destroy()
		end
	end
end

local function setupHome(home: Model)
	clearHome(home)
	local ownerId = home:GetAttribute("OwnerUserId")
	if type(ownerId) ~= "number" or ownerId == 0 or ownerId == player.UserId then
		return
	end
	local connections = {}
	homeConnections[home] = connections
	-- D31: cheer each pen that holds a cloud (pens are redrawn, so hook new pads too)
	local function hookPad(pad: Instance)
		local index = pad:GetAttribute("Slot")
		if not pad:IsA("BasePart") or type(index) ~= "number" or pad:GetAttribute("Rate") == nil then
			return
		end
		local prompt = newPrompt(pad, "Cheer " .. UiKit.Icons.Heart, "Pen " .. index)
		prompt.Triggered:Connect(function()
			local result = ask("CheerPen", ownerId, index)
			if result then
				SoundController.play("coin")
				EffectsController.burst(pad.Position + Vector3.new(0, 2, 0), C.Pink, 20)
				HudController.showFeedback(
					string.format(
						"You cheered %s's cloud! +%d %s",
						ownerName(ownerId),
						result.reward or 0,
						UiKit.Icons.Sunbeams
					),
					C.Pink
				)
			end
		end)
	end
	local pens = home:FindFirstChild("Pens")
	if pens then
		for _, d in pens:GetDescendants() do
			if d.Name == "Pad" then
				hookPad(d)
			end
		end
		table.insert(
			connections,
			pens.DescendantAdded:Connect(function(d)
				if d.Name == "Pad" then
					task.defer(hookPad, d)
				end
			end)
		)
	end
	local sign = home:FindFirstChild("Sign")
	local board = sign and (sign:FindFirstChild("Board") or sign:FindFirstChildWhichIsA("BasePart"))
	if board and board:IsA("BasePart") then
		local prompt =
			newPrompt(board, "Give a Heart " .. UiKit.Icons.Heart, ownerName(ownerId) .. "'s island")
		prompt.Triggered:Connect(function()
			if ask("GiveHeart", ownerId) then
				SoundController.play("star")
				EffectsController.burst(board.Position + Vector3.new(0, 2, 0), C.Pink, 30)
				HudController.showFeedback(
					string.format("You gave %s's island a Heart! %s", ownerName(ownerId), UiKit.Icons.Heart),
					C.Pink
				)
			end
		end)
	end
end

local function watchHomes(homes: Instance)
	local function add(home: Instance)
		if home:IsA("Model") then
			setupHome(home)
			home:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
				setupHome(home)
			end)
		end
	end
	homes.ChildAdded:Connect(add)
	-- a home streams out, or goes away with its owner (D36)
	homes.ChildRemoved:Connect(function(home)
		if home:IsA("Model") then
			clearHome(home)
		end
	end)
	for _, home in homes:GetChildren() do
		add(home)
	end
end

function VisitUI.start()
	build()
	Players.PlayerAdded:Connect(drawList)
	Players.PlayerRemoving:Connect(function()
		task.defer(drawList)
	end)
	-- the island owner hears about kindness
	local feed = Remotes.get("SocialFeed") :: RemoteEvent
	feed.OnClientEvent:Connect(function(kind: any, fromName: any, _detail: any)
		if type(fromName) ~= "string" then
			return
		end
		if kind == "cheer" then
			HudController.showFeedback(
				string.format(
					"%s cheered your cloud! It made extra Sunbeams %s",
					fromName,
					UiKit.Icons.Sunbeams
				),
				C.Pink,
				3
			)
			SoundController.play("giggle")
		elseif kind == "heart" then
			HudController.showFeedback(
				string.format("%s gave your island a Heart! %s", fromName, UiKit.Icons.Heart),
				C.Pink,
				3
			)
			SoundController.play("star")
			NimbusController.cheer(true)
		end
	end)
	task.spawn(function()
		local world = Workspace:WaitForChild("World")
		watchHomes(world:WaitForChild("Homes"))
	end)
end

return VisitUI

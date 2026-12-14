--!strict
-- The Dev panel (D28a): developer tools. Shown only when the server sets the
-- player's IsDeveloper attribute (after the secret developer code was typed); every button calls
-- DevCommand, which the server checks again, so showing the panel grants
-- nothing by itself. Plain on purpose: Codex designs the game's UI look.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameEvents = require(Shared:WaitForChild("GameEvents"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))

local DevUI = {}

local C = UiKit.Colors
local player = Players.LocalPlayer
local built = false

local function run(name: string, arg: any?)
	local remote = Remotes.get("DevCommand") :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, name, arg)
	if ok and type(result) == "table" and result.ok then
		HudController.showFeedback("Dev: " .. tostring(result.message or name), C.Lilac)
	else
		local why = if ok and type(result) == "table" then result.reason else nil
		HudController.showFeedback(
			"Dev: " .. name .. " failed (" .. tostring(why or "refused") .. ")",
			C.Pink
		)
	end
end

local function button(
	parent: Instance,
	text: string,
	order: number,
	color: Color3,
	onTap: () -> ()
): TextButton
	local b = Instance.new("TextButton")
	b.Name = (string.gsub(text, "[^%w]", ""))
	b.LayoutOrder = order
	b.Size = UDim2.new(1, 0, 0, 40)
	b.TextSize = 18
	b.Text = text
	b.Parent = parent
	UiKit.skinButton(b, color)
	b.Activated:Connect(onTap)
	return b
end

local function build()
	if built then
		return
	end
	built = true
	local gui = HudController.getGui()
	local open = Instance.new("TextButton")
	open.Name = "DevButton"
	open.Text = "Dev"
	HudController.addMenuButton(open, "🛠️", C.Ink, 99)

	-- the tools outgrew a phone screen (2026-12-14 events section), so the
	-- panel has a fixed height and its body scrolls
	local panel = Instance.new("Frame")
	panel.Name = "DevPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.9, 0.85)
	panel.BackgroundColor3 = C.Cream
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(420, 640)
	limit.Parent = panel
	local outerPad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(outerPad :: any)[side] = UDim.new(0, 12)
	end
	outerPad.Parent = panel
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 30)
	title.TextScaled = true
	title.Text = "Developer tools"
	title.Parent = panel
	UiKit.styleText(title, C.Ink)
	UiKit.skinPanel(panel, C.Lilac, title)
	local body = Instance.new("ScrollingFrame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.Position = UDim2.fromOffset(0, 36)
	body.Size = UDim2.new(1, 0, 1, -36)
	body.CanvasSize = UDim2.new()
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.ScrollingDirection = Enum.ScrollingDirection.Y
	body.ScrollBarThickness = 6
	body.ZIndex = 5
	body.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = body
	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, 10) -- room for the scroll bar
	pad.Parent = body

	button(body, "Max Sunbeams and fluff", 1, C.Sun, function()
		run("money")
	end)
	button(body, "Unlock everything", 2, C.Mint, function()
		run("unlock")
	end)

	-- island level: tap to step through 1..MaxLevel
	local level = 1
	local islandButton: TextButton
	islandButton = button(body, "Island level: set to 2", 4, C.Peach, function()
		level = level % IslandConfig.MaxLevel + 1
		run("island", level)
		islandButton.Text = string.format("Island level: set to %d", level % IslandConfig.MaxLevel + 1)
	end)

	-- one teleport button per world, hub first
	local ids = {}
	for id in WorldConfig.Worlds do
		if id ~= WorldConfig.Hub then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	table.insert(ids, 1, WorldConfig.Hub)
	local grid = Instance.new("Frame")
	grid.Name = "Teleports"
	grid.BackgroundTransparency = 1
	grid.LayoutOrder = 10
	grid.Size = UDim2.fromScale(1, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.Parent = body
	local cells = Instance.new("UIGridLayout")
	cells.CellSize = UDim2.new(0.48, 0, 0, 40)
	cells.CellPadding = UDim2.new(0.04, 0, 0, 6)
	cells.SortOrder = Enum.SortOrder.LayoutOrder
	cells.Parent = grid
	for i, id in ids do
		button(grid, id, i, C.Lilac, function()
			run("travel", id)
			panel.Visible = false
		end)
	end
	-- timed events (Emile, 2026-12-14: "a dev command that controls all
	-- in-game events"): start or stop each one now, and switch its schedule
	local heading = Instance.new("TextLabel")
	heading.BackgroundTransparency = 1
	heading.Size = UDim2.new(1, 0, 0, 26)
	heading.TextScaled = true
	heading.Text = "Events"
	heading.LayoutOrder = 20
	heading.Parent = body
	UiKit.styleText(heading, C.Ink)

	local function row(order: number): Frame
		local r = Instance.new("Frame")
		r.BackgroundTransparency = 1
		r.Size = UDim2.new(1, 0, 0, 36)
		r.LayoutOrder = order
		r.Parent = body
		local cells = Instance.new("UIListLayout")
		cells.FillDirection = Enum.FillDirection.Horizontal
		cells.Padding = UDim.new(0, 4)
		cells.SortOrder = Enum.SortOrder.LayoutOrder
		cells.VerticalAlignment = Enum.VerticalAlignment.Center
		cells.Parent = r
		return r
	end
	local function small(
		parent: Instance,
		text: string,
		order: number,
		width: number,
		color: Color3,
		onTap: () -> ()
	)
		local b = button(parent, text, order, color, onTap)
		b.Size = UDim2.new(width, -4, 1, 0)
		b.TextSize = 14
		return b
	end

	for i, e in GameEvents.List do
		local r = row(20 + i)
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Size = UDim2.new(0.34, -4, 1, 0)
		name.TextScaled = true
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Text = e.label
		name.LayoutOrder = 0
		name.Parent = r
		UiKit.styleText(name, C.Ink)
		small(r, "Start", 1, 0.2, C.Mint, function()
			run("event", { id = e.id, action = "start" })
		end)
		small(r, "Stop", 2, 0.2, C.Peach, function()
			run("event", { id = e.id, action = "stop" })
		end)
		local attr = GameEvents.attribute(e.id)
		local auto: TextButton
		auto = small(r, "", 3, 0.26, C.Sky, function()
			local on = Workspace:GetAttribute(attr) ~= false
			run("event", { id = e.id, action = if on then "off" else "on" })
		end)
		local function show()
			local on = Workspace:GetAttribute(attr) ~= false
			auto.Text = if on then "Auto: on" else "Auto: off"
		end
		show()
		Workspace:GetAttributeChangedSignal(attr):Connect(show)
	end
	local all = row(30)
	small(all, "All events off", 1, 0.5, C.Pink, function()
		run("event", { id = GameEvents.All, action = "off" })
	end)
	small(all, "All events on", 2, 0.5, C.Mint, function()
		run("event", { id = GameEvents.All, action = "on" })
	end)

	button(body, "Close", 50, C.Pink, function()
		panel.Visible = false
	end)

	open.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
end

function DevUI.start()
	if player:GetAttribute("IsDeveloper") == true then
		build()
	end
	player:GetAttributeChangedSignal("IsDeveloper"):Connect(function()
		if player:GetAttribute("IsDeveloper") == true then
			build()
		end
	end)
end

return DevUI

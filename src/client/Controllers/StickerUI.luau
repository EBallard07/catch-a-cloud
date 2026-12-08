--!strict
-- The Sticker Page (D25 slice B, PLAN.md section 20): one row of six stickers
-- per island. Found critters show their sticker and name; the rest show "?".
-- Opened only with its button, never by itself. Display only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Critters = require(Shared:WaitForChild("Critters"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CritterConfig = require(Shared.Config:WaitForChild("CritterConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local HudController = require(script.Parent:WaitForChild("HudController"))

local StickerUI = {}

local CREAM = Color3.fromRGB(255, 250, 238)
local INK = Color3.fromRGB(60, 64, 90)
local GREY = Color3.fromRGB(225, 222, 214)
local MUTED = Color3.fromRGB(150, 148, 160)
local FOUND = Color3.fromRGB(255, 236, 200)

local cfg = CritterConfig :: any
local found: { [string]: boolean } = {}
local panel: Frame
local title: TextLabel
local heads: { [string]: TextLabel } = {}
local cells: { [string]: { frame: Frame, face: TextLabel, name: TextLabel } } = {}

local function round(inst: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = inst
end

local function label(parent: Instance, value: string, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = color or INK
	l.Text = value
	l.Parent = parent
	return l
end

local function draw()
	if not panel then
		return
	end
	local all, total = 0, 0
	for _, worldId in WorldConfig.Order do
		local n, count = Critters.count(cfg, found, worldId)
		all += n
		total += count
		local head = heads[worldId]
		if head then
			head.Text = string.format("%s  ·  %d/%d", WorldConfig.Worlds[worldId].displayName, n, count)
		end
	end
	for _, def in cfg.List do
		local cell = cells[def.id]
		if cell then
			local isFound = found[def.id] == true
			cell.frame.BackgroundColor3 = if isFound then FOUND else GREY
			cell.face.Text = if isFound then def.emoji else "?"
			cell.face.TextColor3 = if isFound then INK else MUTED
			cell.name.Text = if isFound then def.displayName else ""
		end
	end
	title.Text = string.format("Sticker Page  ·  %d/%d", all, total)
end

local function otherPanels(gui: Instance): { GuiObject }
	local others = {}
	for _, child in gui:GetChildren() do
		if child:IsA("GuiObject") and child ~= panel and string.match(child.Name, "Panel$") then
			table.insert(others, child)
		end
	end
	return others
end

local function build()
	local gui = HudController.getGui()

	local open = Instance.new("TextButton")
	open.Name = "StickerButton"
	open.AnchorPoint = Vector2.new(1, 1)
	open.Position = UDim2.new(1, -38, 1, -460) -- above the Pet button
	open.Size = UDim2.fromOffset(120, 44)
	open.BackgroundColor3 = CREAM
	open.Font = Enum.Font.FredokaOne
	open.TextSize = 20
	open.TextColor3 = INK
	open.Text = "Stickers"
	open.Parent = gui
	round(open, 14)

	panel = Instance.new("Frame")
	panel.Name = "StickerPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	-- a fixed share of the screen with the worlds scrolling inside (D26: six
	-- worlds of stickers don't fit a phone screen at once)
	panel.Size = UDim2.fromScale(0.9, 0.86)
	panel.BackgroundColor3 = CREAM
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	round(panel, 16)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(440, 560)
	limit.Parent = panel
	local pad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[side] = UDim.new(0, 14)
	end
	pad.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	title = label(panel, "Sticker Page", INK)
	title.Size = UDim2.new(1, 0, 0, 32)
	title.LayoutOrder = 1
	local hint =
		label(panel, "Little sky friends are hiding on every island. Walk up to one to say hi!", MUTED)
	hint.Size = UDim2.new(1, 0, 0, 34)
	hint.TextWrapped = true
	hint.LayoutOrder = 2

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Worlds"
	scroll.LayoutOrder = 3
	scroll.Size = UDim2.new(1, 0, 1, -(32 + 34 + 36 + 3 * 6))
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = MUTED
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = panel
	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.Padding = UDim.new(0, 6)
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scrollLayout.Parent = scroll
	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingRight = UDim.new(0, 10) -- room for the scroll bar
	scrollPad.Parent = scroll

	local PER_ROW, CELL = 4, 62
	local order = 0
	for _, worldId in WorldConfig.Order do
		order += 1
		local head = label(scroll, "", INK)
		head.Size = UDim2.new(1, 0, 0, 22)
		head.TextXAlignment = Enum.TextXAlignment.Left
		head.LayoutOrder = order
		heads[worldId] = head

		order += 1
		local ids = Critters.inWorld(cfg, worldId)
		local lines = math.max(1, math.ceil(#ids / PER_ROW))
		local row = Instance.new("Frame")
		row.Name = "Row_" .. worldId
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, lines * CELL + (lines - 1) * 5)
		row.BackgroundTransparency = 1
		row.Parent = scroll
		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.new(1 / PER_ROW, -5, 0, CELL)
		grid.CellPadding = UDim2.fromOffset(5, 5)
		grid.SortOrder = Enum.SortOrder.LayoutOrder
		grid.Parent = row
		for i, id in ids do
			local frame = Instance.new("Frame")
			frame.Name = id
			frame.LayoutOrder = i
			frame.BackgroundColor3 = GREY
			frame.Parent = row
			round(frame, 10)
			local face = label(frame, "?", MUTED)
			face.Size = UDim2.fromScale(1, 0.66)
			face.Position = UDim2.fromScale(0, 0.04)
			local name = label(frame, "", INK)
			name.Size = UDim2.new(1, -4, 0.28, 0)
			name.Position = UDim2.new(0, 2, 0.68, 0)
			cells[id] = { frame = frame, face = face, name = name }
		end
	end

	local close = Instance.new("TextButton")
	close.LayoutOrder = 4
	close.Size = UDim2.new(1, 0, 0, 36)
	close.BackgroundTransparency = 1
	close.Font = Enum.Font.FredokaOne
	close.TextSize = 18
	close.TextColor3 = INK
	close.Text = "Close"
	close.Parent = panel

	open.Activated:Connect(function()
		local show = not panel.Visible
		if show then
			for _, other in otherPanels(gui) do
				other.Visible = false
			end
		end
		panel.Visible = show
		draw()
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	local function watch(child: Instance)
		if child ~= panel and child:IsA("GuiObject") and string.match(child.Name, "Panel$") then
			child:GetPropertyChangedSignal("Visible"):Connect(function()
				if child.Visible then
					panel.Visible = false
				end
			end)
		end
	end
	for _, child in gui:GetChildren() do
		watch(child)
	end
	gui.ChildAdded:Connect(watch)
end

function StickerUI.start()
	build()
	draw()
	local dataChanged = Remotes.get("DataChanged") :: RemoteEvent
	dataChanged.OnClientEvent:Connect(function(view)
		if type(view) == "table" and type(view.critters) == "table" then
			found = view.critters
			draw()
		end
	end)
end

return StickerUI

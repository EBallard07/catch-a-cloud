--!strict
-- The Cloud Book (D23, PLAN.md section 18): every cloud type in Normal, Golden
-- and Rainbow, one page per Sky World (D25). Caught entries show how many; the
-- rest show a "?" and the Sunbeams the first catch gives. Opened only with its
-- button, never by itself. Display only: the server keeps the book and pays.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Variants = require(Shared:WaitForChild("Variants"))
local Worlds = require(Shared:WaitForChild("Worlds"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local HudController = require(script.Parent:WaitForChild("HudController"))

local BookUI = {}

local CREAM = Color3.fromRGB(255, 250, 238)
local INK = Color3.fromRGB(60, 64, 90)
local GREY = Color3.fromRGB(225, 222, 214)
local MUTED = Color3.fromRGB(150, 148, 160)

local SUN = Color3.fromRGB(255, 226, 120)

-- one page per world (D25): its cloud types, easiest first, in every column
local PAGE_TYPES: { [string]: { string } } = {}
local PAGE_ENTRIES: { [string]: { string } } = {}
for _, worldId in WorldConfig.Order do
	local list = Worlds.cloudTypesIn(CloudTypes :: any, worldId)
	table.sort(list, function(a, b)
		return CloudTypes[a].fluff < CloudTypes[b].fluff
	end)
	PAGE_TYPES[worldId] = list
	PAGE_ENTRIES[worldId] = Variants.bookEntries(VariantConfig :: any, list)
end

local book: { [string]: number } = {}
local view: any = nil
local page = WorldConfig.Hub
local panel: Frame
local title: TextLabel
local hint: TextLabel
local grid: Frame
local tabs: { [string]: TextButton } = {}
local cells: { [string]: TextLabel } = {}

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

local function cellColour(cloudType: string, variant: string): Color3
	local rare = VariantConfig.Variants[variant]
	if rare and rare.color then
		return rare.color
	end
	local def = CloudTypes[cloudType]
	return (def and def.color) or CREAM
end

local function draw()
	if not panel then
		return
	end
	local entries = PAGE_ENTRIES[page]
	local caught = 0
	for _, key in entries do
		local count = book[key] or 0
		local cell = cells[key]
		local cloudType, variant = string.match(key, "^(%w+):(%w+)$")
		if count > 0 then
			caught += 1
		end
		if cell and cloudType and variant then
			if count > 0 then
				cell.Text = "x" .. count
				cell.BackgroundColor3 = cellColour(cloudType, variant)
				cell.TextColor3 = INK
			else
				cell.Text = string.format("?  +%d", Variants.bookBonus(VariantConfig :: any, key))
				cell.BackgroundColor3 = GREY
				cell.TextColor3 = MUTED
			end
		end
	end
	local def = WorldConfig.Worlds[page]
	title.Text = string.format("%s  ·  %d/%d", def.displayName, caught, #entries)
	local open = view == nil or Worlds.isOpen(WorldConfig :: any, view, page)
	hint.Text = if open
		then "Catch every cloud! New ones give Sunbeams. Fill a page for a big bonus."
		else "Find this world's rainbow portal on the Meadow to visit it."
	for worldId, tab in tabs do
		local done = view ~= nil and type(view.bookPages) == "table" and view.bookPages[worldId] == true
		tab.Text = WorldConfig.Worlds[worldId].displayName .. (if done then " ✓" else "")
		tab.BackgroundColor3 = if worldId == page then SUN else GREY
	end
end

-- the grid for one page: a header row, then one row per cloud type
local function buildGrid()
	for _, child in grid:GetChildren() do
		if not child:IsA("UIGridLayout") then
			child:Destroy()
		end
	end
	table.clear(cells)
	local types = PAGE_TYPES[page]
	grid.Size = UDim2.new(1, 0, 0, (#types + 1) * 50)
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	label(grid, "").LayoutOrder = nextOrder()
	for _, variant in VariantConfig.Order do
		local head = label(grid, variant, INK)
		head.LayoutOrder = nextOrder()
	end
	for _, cloudType in types do
		local def = CloudTypes[cloudType]
		local name = label(grid, def and def.displayName or cloudType, INK)
		name.LayoutOrder = nextOrder()
		for _, variant in VariantConfig.Order do
			local cell = label(grid, "?", MUTED)
			cell.BackgroundTransparency = 0
			cell.BackgroundColor3 = GREY
			cell.LayoutOrder = nextOrder()
			round(cell, 10)
			local textPad = Instance.new("UIPadding")
			textPad.PaddingTop = UDim.new(0, 8)
			textPad.PaddingBottom = UDim.new(0, 8)
			textPad.Parent = cell
			cells[cloudType .. ":" .. variant] = cell
		end
	end
end

local function showPage(worldId: string)
	page = worldId
	buildGrid()
	draw()
end

-- only one panel open at a time: hide the others when this opens, and hide this
-- when another opens (no requires between panels, so no loops)
local function otherPanels(gui: Instance): { GuiObject }
	local list = {}
	for _, child in gui:GetChildren() do
		if child:IsA("GuiObject") and child ~= panel and string.match(child.Name, "Panel$") then
			table.insert(list, child)
		end
	end
	return list
end

local function build()
	local gui = HudController.getGui()

	local open = Instance.new("TextButton")
	open.Name = "BookButton"
	open.AnchorPoint = Vector2.new(1, 1)
	open.Position = UDim2.new(1, -38, 1, -356) -- just above the Upgrades button
	open.Size = UDim2.fromOffset(120, 44)
	open.BackgroundColor3 = CREAM
	open.Font = Enum.Font.FredokaOne
	open.TextSize = 20
	open.TextColor3 = INK
	open.Text = "Cloud Book"
	open.Parent = gui
	round(open, 14)

	panel = Instance.new("Frame")
	panel.Name = "BookPanel"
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
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	title = label(panel, "Cloud Book", INK)
	title.Size = UDim2.new(1, 0, 0, 32)
	title.LayoutOrder = 1

	-- one tab per world page, three to a row (D26: six worlds make two rows)
	local count = #WorldConfig.Order
	local columns = math.min(count, 3)
	local rows = math.ceil(count / columns)
	local tabRow = Instance.new("Frame")
	tabRow.Name = "PageTabs"
	tabRow.LayoutOrder = 2
	tabRow.Size = UDim2.new(1, 0, 0, rows * 36 + (rows - 1) * 6)
	tabRow.BackgroundTransparency = 1
	tabRow.Parent = panel
	local tabLayout = Instance.new("UIGridLayout")
	tabLayout.CellPadding = UDim2.fromOffset(6, 6)
	tabLayout.CellSize = UDim2.new(1 / columns, -6 * (columns - 1) / columns, 0, 36)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabRow
	for i, worldId in WorldConfig.Order do
		local tab = Instance.new("TextButton")
		tab.Name = "Page_" .. worldId
		tab.LayoutOrder = i
		tab.BackgroundColor3 = GREY
		tab.Font = Enum.Font.FredokaOne
		tab.TextScaled = true
		tab.TextColor3 = INK
		tab.Text = WorldConfig.Worlds[worldId].displayName
		tab.Parent = tabRow
		round(tab, 10)
		local tabPad = Instance.new("UIPadding")
		tabPad.PaddingTop = UDim.new(0, 6)
		tabPad.PaddingBottom = UDim.new(0, 6)
		tabPad.Parent = tab
		tab.Activated:Connect(function()
			showPage(worldId)
		end)
		tabs[worldId] = tab
	end

	hint = label(panel, "", MUTED)
	hint.Size = UDim2.new(1, 0, 0, 34)
	hint.TextWrapped = true
	hint.LayoutOrder = 3

	grid = Instance.new("Frame")
	grid.Name = "PageGrid"
	grid.LayoutOrder = 4
	grid.BackgroundTransparency = 1
	grid.Parent = panel
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.25, -6, 0, 44)
	gridLayout.CellPadding = UDim2.fromOffset(6, 6)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid
	buildGrid()

	local close = Instance.new("TextButton")
	close.LayoutOrder = 5
	close.Size = UDim2.new(1, 0, 0, 40)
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
			-- open on the page of the world the player stands in
			local here = Players.LocalPlayer:GetAttribute("World")
			if type(here) == "string" and PAGE_TYPES[here] and here ~= page then
				page = here
				buildGrid()
			end
		end
		panel.Visible = show
		draw()
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	-- another panel opening closes this one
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

function BookUI.start()
	build()
	draw()
	local dataChanged = Remotes.get("DataChanged") :: RemoteEvent
	dataChanged.OnClientEvent:Connect(function(newView)
		if type(newView) == "table" and type(newView.book) == "table" then
			view = newView
			book = newView.book
			draw()
		end
	end)
end

return BookUI

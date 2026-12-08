--!strict
-- The Pet panel (D25 slice B, PLAN.md section 20): pick a kind of cloud you
-- own to float beside you, or "No pet". Opened only with its button, never by
-- itself. Display only: the server checks you own the cloud.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pets = require(Shared:WaitForChild("Pets"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local HudController = require(script.Parent:WaitForChild("HudController"))

local PetUI = {}

local CREAM = Color3.fromRGB(255, 250, 238)
local INK = Color3.fromRGB(60, 64, 90)
local GREY = Color3.fromRGB(225, 222, 214)
local MUTED = Color3.fromRGB(150, 148, 160)
local SUN = Color3.fromRGB(255, 196, 70)
local SOFT = Color3.fromRGB(220, 230, 255)

local REASON_TEXT = {
	not_owned = "You don't have that cloud yet.",
	cooldown = "One moment...",
	not_ready = "Loading your save, one moment...",
}

local view: any = nil
local panel: Frame
local list: ScrollingFrame
local empty: TextLabel
local noPet: TextButton
local busy = false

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

-- every kind in a steady order: world, then easiest cloud first, then Normal, Golden, Rainbow
local function orderedKinds(): { string }
	local kinds = {}
	for _, worldId in WorldConfig.Order do
		local types = {}
		for id, def in CloudTypes do
			if def.world == worldId and def.enabled then
				table.insert(types, id)
			end
		end
		table.sort(types, function(a, b)
			return CloudTypes[a].fluff < CloudTypes[b].fluff
		end)
		for _, cloudType in types do
			for _, variant in VariantConfig.Order do
				table.insert(kinds, cloudType .. ":" .. variant)
			end
		end
	end
	return kinds
end
local KINDS = orderedKinds()

local function choose(kind: string?)
	if busy then
		return
	end
	busy = true
	local remote = Remotes.get("SetPet") :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, kind)
	busy = false
	if ok and type(result) == "table" and result.ok then
		HudController.showFeedback(if kind then "Your pet cloud is here!" else "Pet put away.", SUN, 2)
	else
		local reason = if ok and type(result) == "table" then result.reason else nil
		HudController.showFeedback(REASON_TEXT[reason or ""] or "Couldn't do that yet.", SOFT)
	end
end

local function draw()
	if not panel then
		return
	end
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local owned = if view and type(view.cloudKinds) == "table" then view.cloudKinds else {}
	local current = if view then view.pet else nil
	local n = 0
	for _, kind in KINDS do
		if (owned[kind] or 0) > 0 then
			n += 1
			local cloudType, variant = Pets.split(kind)
			local def = CloudTypes[cloudType :: string]
			local rare = VariantConfig.Variants[variant :: string]
			local cell = Instance.new("TextButton")
			cell.Name = "Pet_" .. (kind:gsub(":", "_"))
			cell.LayoutOrder = n
			cell.BackgroundColor3 = (rare and rare.color) or (def and def.color) or CREAM
			cell.Font = Enum.Font.FredokaOne
			cell.TextScaled = true
			cell.TextColor3 = INK
			cell.Text = def.displayName .. (if variant ~= Pets.NORMAL then "\n" .. variant else "")
			cell.Parent = list
			round(cell, 10)
			local pad = Instance.new("UIPadding")
			pad.PaddingTop = UDim.new(0, 4)
			pad.PaddingBottom = UDim.new(0, 4)
			pad.PaddingLeft = UDim.new(0, 4)
			pad.PaddingRight = UDim.new(0, 4)
			pad.Parent = cell
			-- a soft outline so pale clouds stand out from the panel; the chosen pet's is thick and gold
			local ring = Instance.new("UIStroke")
			ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			ring.Color = if kind == current then SUN else GREY
			ring.Thickness = if kind == current then 4 else 2
			ring.Parent = cell
			cell.Activated:Connect(function()
				choose(kind)
			end)
		end
	end
	empty.Visible = n == 0
	list.Visible = n > 0
	noPet.BackgroundColor3 = if current == nil then SUN else GREY
end

-- only one panel open at a time, as in BookUI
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
	open.Name = "PetButton"
	open.AnchorPoint = Vector2.new(1, 1)
	open.Position = UDim2.new(1, -38, 1, -408) -- just above the Cloud Book button
	open.Size = UDim2.fromOffset(120, 44)
	open.BackgroundColor3 = CREAM
	open.Font = Enum.Font.FredokaOne
	open.TextSize = 20
	open.TextColor3 = INK
	open.Text = "Pet"
	open.Parent = gui
	round(open, 14)

	panel = Instance.new("Frame")
	panel.Name = "PetPanel"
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

	local title = label(panel, "Cloud Pet", INK)
	title.Size = UDim2.new(1, 0, 0, 32)
	title.LayoutOrder = 1
	local hint = label(panel, "Pick a cloud you caught to float beside you. Just for fun!", MUTED)
	hint.Size = UDim2.new(1, 0, 0, 34)
	hint.TextWrapped = true
	hint.LayoutOrder = 2

	empty = label(panel, "Catch a cloud first, then it can be your pet!", INK)
	empty.Size = UDim2.new(1, 0, 0, 40)
	empty.TextWrapped = true
	empty.LayoutOrder = 3

	list = Instance.new("ScrollingFrame")
	list.Name = "PetList"
	list.LayoutOrder = 4
	list.Size = UDim2.new(1, 0, 0, 200)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = panel
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(1 / 3, -8, 0, 56)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list

	noPet = Instance.new("TextButton")
	noPet.Name = "NoPetButton"
	noPet.LayoutOrder = 5
	noPet.Size = UDim2.new(1, 0, 0, 40)
	noPet.BackgroundColor3 = GREY
	noPet.Font = Enum.Font.FredokaOne
	noPet.TextSize = 18
	noPet.TextColor3 = INK
	noPet.Text = "No pet"
	noPet.Parent = panel
	round(noPet, 12)
	noPet.Activated:Connect(function()
		choose(nil)
	end)

	local close = Instance.new("TextButton")
	close.LayoutOrder = 6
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

function PetUI.start()
	build()
	draw()
	local dataChanged = Remotes.get("DataChanged") :: RemoteEvent
	dataChanged.OnClientEvent:Connect(function(newView)
		if type(newView) == "table" then
			view = newView
			if panel.Visible then
				draw()
			end
		end
	end)
end

return PetUI

--!strict
-- The Dev panel (D28a): developer tools. Shown only when the server sets the
-- player's IsDeveloper attribute (after the secret developer code was typed); every button calls
-- DevCommand, which the server checks again, so showing the panel grants
-- nothing by itself. Plain on purpose: Codex designs the game's UI look.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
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

	local panel = Instance.new("Frame")
	panel.Name = "DevPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.9, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = C.Cream
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(420, math.huge)
	limit.Parent = panel
	local pad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[side] = UDim.new(0, 12)
	end
	pad.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 30)
	title.TextScaled = true
	title.Text = "Developer tools"
	title.LayoutOrder = 0
	title.Parent = panel
	UiKit.styleText(title, C.Ink)
	UiKit.skinPanel(panel, C.Lilac, title)

	button(panel, "Max Sunbeams and fluff", 1, C.Sun, function()
		run("money")
	end)
	button(panel, "Unlock everything", 2, C.Mint, function()
		run("unlock")
	end)
	button(panel, "Start a storm", 3, C.Sky, function()
		run("storm")
	end)

	-- island level: tap to step through 1..MaxLevel
	local level = 1
	local islandButton: TextButton
	islandButton = button(panel, "Island level: set to 2", 4, C.Peach, function()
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
	grid.Parent = panel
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
	button(panel, "Close", 50, C.Pink, function()
		panel.Visible = false
	end)

	open.Activated:Connect(function()
		for _, other in gui:GetChildren() do
			if other ~= panel and other:IsA("Frame") and other.Name:match("Panel$") then
				other.Visible = false
			end
		end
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

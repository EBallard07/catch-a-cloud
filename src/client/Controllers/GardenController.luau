--!strict
-- Garden UI on the player's own home island: a prompt on each plot and a
-- small panel with the actions that plot allows. Only intent is sent; the
-- server checks everything and the next DataChanged view redraws the panel.
-- Also keeps the HUD wallet in step with the save view.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local Garden = require(Shared:WaitForChild("Garden"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local GardenConfig = require(Shared.Config:WaitForChild("GardenConfig"))
local PlantTypes = require(Shared.Config:WaitForChild("PlantTypes"))

local HudController = require(script.Parent:WaitForChild("HudController"))
local EffectsController = require(script.Parent:WaitForChild("EffectsController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local GardenController = {}

local player = Players.LocalPlayer
local view: any = nil
local prompts: { [number]: ProximityPrompt } = {}
local openPlot: number? = nil
local busy = false
local homeModel: Model? = nil

local panel: Frame
local title: TextLabel
local status: TextLabel
local buttons: Frame

local CREAM = Color3.fromRGB(255, 250, 238)
local INK = Color3.fromRGB(60, 64, 90)
local SUN = Color3.fromRGB(255, 196, 70)
local GOOD = Color3.fromRGB(255, 226, 120)
local SOFT = Color3.fromRGB(220, 230, 255)

local REASON_TEXT = {
	cooldown = "One moment...",
	not_ready = "Loading your save, one moment...",
	no_home = "No free island on this server.",
	too_far = "Walk back to your island first.",
	locked = "That plot is locked.",
	plot_busy = "Something is already growing there.",
	cant_afford = "Not enough Sunbeams yet.",
	no_free_cloud = "Catch a cloud of that weather first.",
	has_cloud = "That plot already has its cloud.",
	not_ready_plant = "Not ready yet.",
}

-- The top of a plot on the player's own island, for effects.
local function plotTop(index: number): Vector3?
	local home = homeModel
	local plots = home and home:FindFirstChild("Plots")
	local part = plots and plots:FindFirstChild("Plot_" .. index)
	if part and part:IsA("BasePart") then
		return part.Position + Vector3.new(0, part.Size.Y / 2 + 1.5, 0)
	end
	return nil
end

-- A catch grew these plots (D27 S4b): a little cloud puff flies from the
-- player to each one and pops into sparkles there.
local function flyPuffs(indices: { number })
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	for n, index in indices do
		local goal = plotTop(index)
		if goal then
			task.delay(n * 0.12, function()
				local puff = Instance.new("Part")
				puff.Shape = Enum.PartType.Ball
				puff.Size = Vector3.one * 1.4
				puff.Color = Color3.fromRGB(255, 255, 255)
				puff.Material = Enum.Material.SmoothPlastic
				puff.Anchored = true
				puff.CanCollide = false
				puff.CanQuery = false
				puff.CanTouch = false
				puff.CastShadow = false
				puff.Position = root.Position + Vector3.new(0, 3, 0)
				puff.Parent = Workspace
				local fly = TweenService:Create(
					puff,
					TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
					{ Position = goal, Size = Vector3.one * 0.6 }
				)
				fly.Completed:Once(function()
					puff:Destroy()
					EffectsController.burst(goal, Color3.fromRGB(150, 230, 170), 12)
				end)
				fly:Play()
			end)
		end
	end
	SoundController.play("swish", 0.7)
end

local function sortedPlants(): { any }
	local list = {}
	for _, plant in PlantTypes do
		table.insert(list, plant)
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end
local PLANTS = sortedPlants()

local function round(inst: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = inst
end

local function newLabel(name: string, height: number, parent: Instance): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, height)
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = INK
	l.TextScaled = true
	l.Parent = parent
	return l
end

local function seedPrice(plant: any): number
	local planted = false
	for _, plot in view.plots do
		if plot.seed then
			planted = true
		end
	end
	return Garden.seedPrice(plant, view.harvests, view.currency, planted, GardenConfig.FreeSeedHarvests)
end

local function closePanel()
	openPlot = nil
	panel.Visible = false
end
GardenController.closePanel = closePanel

local function call(remoteName: string, ...: any)
	if busy then
		return
	end
	busy = true
	local remote = Remotes.get(remoteName) :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, ...)
	busy = false
	if not ok or type(result) ~= "table" then
		HudController.showFeedback("Something went wrong. Try again.", SOFT)
	elseif result.ok then
		local index = select(1, ...)
		local top = if type(index) == "number" then plotTop(index) else nil
		if remoteName == "Harvest" and result.reward then
			-- harvest is a moment (D27 S4b): coins burst out; a Giant plant bounces bigger
			if result.giant then
				HudController.showFeedback(string.format("GIANT plant! +%d Sunbeams", result.reward), GOOD, 3)
				SoundController.play("levelUp")
			else
				HudController.showFeedback(string.format("Harvested! +%d Sunbeams", result.reward), GOOD, 2.5)
			end
			if top then
				EffectsController.burst(top, Color3.fromRGB(255, 210, 80), if result.giant then 60 else 28)
				EffectsController.floatText(top, string.format("+%d", result.reward), GOOD)
			end
			closePanel()
		elseif remoteName == "WaterPlant" and top then
			EffectsController.burst(top, Color3.fromRGB(120, 200, 255), 10)
			SoundController.play("giggle", 0.6)
		end
	elseif remoteName == "WaterPlant" and result.reason == "watered" then
		return -- tapping again too soon just does nothing
	else
		local reason = if remoteName == "Harvest" and result.reason == "not_ready"
			then "not_ready_plant"
			else result.reason
		HudController.showFeedback(REASON_TEXT[reason or ""] or "Couldn't do that.", SOFT)
	end
end

local function addButton(text: string, enabled: boolean, onClick: () -> ())
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 48)
	b.BackgroundColor3 = if enabled then SUN else Color3.fromRGB(225, 222, 214)
	b.AutoButtonColor = enabled
	b.Font = Enum.Font.FredokaOne
	b.TextSize = 20
	b.TextColor3 = INK
	b.Text = text
	b.LayoutOrder = #buttons:GetChildren() -- keep the order buttons were added in
	b.Parent = buttons
	round(b, 12)
	-- chunky buttons; a greyed one stays flat so it reads as "not yet" (D27 S2b)
	UiKit.skinButton(b, if enabled then UiKit.Colors.Sun else Color3.fromRGB(190, 188, 200))
	if enabled then
		b.Activated:Connect(onClick)
	end
end

-- Rebuilds the open panel for the current view.
local function drawPanel()
	local index = openPlot
	if not index or not view then
		return
	end
	local plot = view.plots[index]
	for _, child in buttons:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local plant = plot.seed and PlantTypes[plot.seed]
	title.Text = if plant then plant.displayName else "Plot " .. index

	if not plot.unlocked then
		status.Text = "Locked. More plots open with upgrades."
	elseif not plant then
		status.Text = "Pick a seed. Each one needs a cloud of its weather."
		for _, p in PLANTS do
			local price = seedPrice(p)
			local priceText = if price == 0 then "Free" else price .. " Sunbeams"
			addButton(
				string.format("%s  ·  %s  ·  %s", p.displayName, p.weather, priceText),
				view.currency >= price,
				function()
					call("PlantSeed", index, p.id)
				end
			)
		end
	elseif plot.growth >= 1 then
		status.Text = "Ready to harvest!"
		addButton(string.format("Harvest  +%d Sunbeams", plant.reward), true, function()
			call("Harvest", index)
		end)
	else
		-- growing by playing (D27 S4b): catches and taps grow it; a cloud on the plot
		-- also grows it slowly while the player is away
		status.Text = string.format("Growing: %d%%. Catch clouds or water it!", math.floor(plot.growth * 100))
		addButton("Water it", true, function()
			call("WaterPlant", index)
		end)
		if plot.cloudType ~= plant.weather then
			local free = view.freeClouds[plant.weather] or 0
			if free > 0 then
				addButton("Add a " .. plant.weather .. " cloud", true, function()
					call("AssignCloud", index, true)
				end)
			end
		else
			addButton("Take the cloud off", true, function()
				call("AssignCloud", index, false)
			end)
		end
	end
	panel.Visible = true
end

local function promptText(plot: any): string
	if not plot.unlocked then
		return "Locked"
	end
	local plant = plot.seed and PlantTypes[plot.seed]
	if not plant then
		return "Plant"
	elseif plot.growth >= 1 then
		return "Harvest"
	end
	return "Water"
end

local function refreshPrompts()
	if not view then
		return
	end
	for index, prompt in prompts do
		local plot = view.plots[index]
		if plot then
			prompt.ActionText = promptText(plot)
		end
	end
end

local function findHome(): Model?
	local homes = Workspace:WaitForChild("World"):WaitForChild("Homes")
	for _, home in homes:GetChildren() do
		if home:GetAttribute("OwnerUserId") == player.UserId then
			return home :: Model
		end
	end
	return nil
end

local function setupPrompts(home: Model)
	for _, prompt in prompts do
		prompt:Destroy()
	end
	table.clear(prompts)
	local plots = home:WaitForChild("Plots")
	for i = 1, DataSchema.PLOT_COUNT do
		local part = plots:WaitForChild("Plot_" .. i, 10)
		local index = part and part:GetAttribute("PlotIndex")
		if part and type(index) == "number" and part:IsA("BasePart") then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ObjectText = "Plot " .. index
			prompt.ActionText = "Plant"
			prompt.KeyboardKeyCode = Enum.KeyCode.F -- E is the Catch shortcut
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 9
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
			prompt.Triggered:Connect(function()
				local plot = view and view.plots[index]
				if plot and plot.seed and plot.growth >= 1 then
					call("Harvest", index) -- one tap to harvest, no panel
				else
					if plot and plot.seed then
						task.spawn(call, "WaterPlant", index) -- a tap waters a growing plant (D27 S4b)
					end
					local upgrades = HudController.getGui():FindFirstChild("UpgradePanel")
					if upgrades and upgrades:IsA("GuiObject") then
						upgrades.Visible = false -- one panel at a time
					end
					openPlot = index
					drawPanel()
				end
			end)
			prompt.PromptHidden:Connect(function()
				if openPlot == index then
					closePanel()
				end
			end)
			prompts[index] = prompt
		end
	end
	refreshPrompts()
end

local function buildPanel()
	local gui = HudController.getGui()
	panel = Instance.new("Frame")
	panel.Name = "GardenPanel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -16)
	panel.Size = UDim2.fromScale(0.92, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = CREAM
	panel.Visible = false
	panel.Parent = gui
	round(panel, 16)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(440, math.huge)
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

	title = newLabel("Title", 30, panel)
	title.LayoutOrder = 1
	UiKit.skinPanel(panel, UiKit.Colors.Mint, title)
	status = newLabel("Status", 22, panel)
	status.LayoutOrder = 2
	status.TextColor3 = Color3.fromRGB(110, 112, 130)

	buttons = Instance.new("Frame")
	buttons.Name = "Buttons"
	buttons.LayoutOrder = 3
	buttons.BackgroundTransparency = 1
	buttons.Size = UDim2.fromScale(1, 0)
	buttons.AutomaticSize = Enum.AutomaticSize.Y
	buttons.Parent = panel
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = buttons

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.LayoutOrder = 4
	close.Size = UDim2.new(1, 0, 0, 40)
	close.BackgroundTransparency = 1
	close.Font = Enum.Font.FredokaOne
	close.TextSize = 18
	close.TextColor3 = INK
	close.Text = "Close"
	close.Parent = panel
	UiKit.skinButton(close, UiKit.Colors.Pink)
	close.Activated:Connect(closePanel)
end

function GardenController.start()
	buildPanel()
	local dataChanged = Remotes.get("DataChanged") :: RemoteEvent
	dataChanged.OnClientEvent:Connect(function(newView)
		if type(newView) ~= "table" then
			return
		end
		view = newView
		HudController.setWallet(view.currency, view.fluff)
		refreshPrompts()
		if openPlot then
			drawPanel()
		end
	end)

	local boost = Remotes.get("GardenBoost") :: RemoteEvent
	boost.OnClientEvent:Connect(function(indices)
		if type(indices) == "table" then
			flyPuffs(indices)
		end
	end)

	-- the server hands out home islands and they stream in over time; watch for ours
	local homes = Workspace:WaitForChild("World"):WaitForChild("Homes")
	local current: Model? = nil
	local function check()
		local home = findHome()
		if home and home ~= current then
			current = home
			homeModel = home
			setupPrompts(home)
		end
	end
	local function watch(home: Instance)
		home:GetAttributeChangedSignal("OwnerUserId"):Connect(check)
	end
	homes.ChildAdded:Connect(function(home)
		watch(home)
		check()
	end)
	homes.ChildRemoved:Connect(function(home)
		if home == current then
			current = nil
		end
	end)
	for _, home in homes:GetChildren() do
		watch(home)
	end
	check()
end

return GardenController

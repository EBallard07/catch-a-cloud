--!strict
-- My Island (D27 S5): the game's goal on one panel. Shows the island level,
-- the Island Score, and what the next level needs (Sunbeams, fluff and
-- catches, each ticked when there is enough), with a big Grow button. When the
-- island grows, a cheer: toast, fanfare, confetti, and Nimbus's level-up tip.
-- Display only: the server checks and pays for every level.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Island = require(Shared:WaitForChild("Island"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local GardenController = require(Controllers:WaitForChild("GardenController"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))
local SoundController = require(Controllers:WaitForChild("SoundController"))
local NimbusController = require(Controllers:WaitForChild("NimbusController"))

local IslandUI = {}

local C = UiKit.Colors
local cfg = IslandConfig :: any
local view: any = nil
local lastLevel: number? = nil
local busy = false

local panel: Frame
local levelText: TextLabel
local scoreText: TextLabel
local needRows: { TextLabel } = {}
local growButton: TextButton

local REASON_TEXT = {
	catches = "Catch a few more clouds first!",
	sunbeams = "Not enough Sunbeams yet.",
	fluff = "Not enough fluff yet.",
	max_level = "Your island is fully grown!",
	cooldown = "One moment...",
	not_ready = "Loading your save, one moment...",
}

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

local function draw()
	if not panel or not view or type(view.island) ~= "table" then
		return
	end
	local level = view.island.level
	levelText.Text = string.format("Level %d of %d", level, cfg.MaxLevel)
	scoreText.Text = string.format("Island Score: %s", commas(view.islandScore or 0))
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
	local names = {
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
			then string.format("✅ %s %s", commas(need[i]), names[i])
			else string.format("%s / %s %s", commas(have[i]), commas(need[i]), names[i])
	end
	growButton.Visible = true
	growButton.Text = string.format("Grow to level %d!", level + 1)
	UiKit.tintButton(growButton, if ready then C.Mint else Color3.fromRGB(190, 188, 200))
end

local function grow()
	if busy then
		return
	end
	busy = true
	local remote = Remotes.get("GrowIsland") :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote)
	busy = false
	if not (ok and type(result) == "table") then
		HudController.showFeedback("Something went wrong. Try again.")
	elseif not result.ok then
		HudController.showFeedback(REASON_TEXT[result.reason or ""] or "Not yet!")
	end
	-- success is cheered when the new view arrives (celebrate below)
end

local function celebrate(level: number)
	HudController.showFeedback(string.format("Your island grew to level %d! 🏝️", level), C.Sun, 3)
	SoundController.play("levelUp")
	NimbusController.tip("levelUp")
	NimbusController.cheer(false)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		EffectsController.burst(root.Position + Vector3.new(0, 3, 0), C.Sun, 60)
	end
end

local function build()
	local gui = HudController.getGui()
	local open = Instance.new("TextButton")
	open.Name = "IslandButton"
	open.Text = "My Island"
	HudController.addMenuButton(open, UiKit.Icons.Island, C.Sun, 0)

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
	limit.MaxSize = Vector2.new(420, math.huge)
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
	levelText = label(panel, "Level 1", 34, 2)
	scoreText = label(panel, "Island Score: 0", 24, 3)
	local goal = label(panel, "Grow the best sky island!", 22, 4)
	goal.TextColor3 = Color3.fromRGB(120, 110, 150)
	for i = 1, 3 do
		needRows[i] = label(panel, "", 26, 4 + i)
	end
	growButton = Instance.new("TextButton")
	growButton.Name = "Grow"
	growButton.LayoutOrder = 9
	growButton.Size = UDim2.new(1, 0, 0, 56)
	growButton.TextSize = 24
	growButton.Text = "Grow!"
	growButton.Parent = panel
	UiKit.skinButton(growButton, C.Mint, UiKit.Icons.Island)
	growButton.Activated:Connect(grow)

	local close = Instance.new("TextButton")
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
		GardenController.closePanel() -- one panel at a time
		for _, other in gui:GetChildren() do
			if other ~= panel and other:IsA("Frame") and other.Name:match("Panel$") then
				other.Visible = false
			end
		end
		panel.Visible = not panel.Visible
		draw()
	end)
end

function IslandUI.start()
	build()
	local dataChanged = Remotes.get("DataChanged") :: RemoteEvent
	dataChanged.OnClientEvent:Connect(function(newView)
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

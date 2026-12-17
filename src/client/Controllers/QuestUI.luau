--!strict
-- Sky Quests list (D24, PLAN.md section 19): three goals at the top left, each
-- with its progress and Sunbeam reward. A finished quest flashes "Quest done!"
-- with confetti. Display only: the server counts progress and pays.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))
local Intro = require(Shared:WaitForChild("Intro"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ViewStore = require(script.Parent:WaitForChild("ViewStore"))
local Quests = require(Shared:WaitForChild("Quests"))
local ActivityConfig = require(Shared.Config:WaitForChild("ActivityConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))

local QuestUI = {}

local CREAM = Color3.fromRGB(255, 250, 238)
local INK = Color3.fromRGB(60, 64, 90)
local SUN = Color3.fromRGB(255, 196, 70)
local TRACK = Color3.fromRGB(232, 226, 212)
local GREEN = Color3.fromRGB(120, 200, 120)

local cfg = ActivityConfig.Quests :: any
local penRate = 0 -- quests pay at least a few minutes of it (D31 S7)
local panel: Frame
local rows: { Frame } = {}
local toast: TextLabel
local toastToken = 0

local function round(inst: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = inst
end

local function text(parent: Instance, value: string, size: UDim2, position: UDim2, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = color
	l.Text = value
	l.Size = size
	l.Position = position
	l.Parent = parent
	return l
end

local function makeRow(order: number): Frame
	local row = Instance.new("Frame")
	row.Name = "Quest" .. order
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 40)
	row.BackgroundTransparency = 1
	row.Parent = panel
	local title = text(row, "", UDim2.new(0.74, 0, 0, 20), UDim2.fromOffset(0, 0), INK)
	title.Name = "Title"
	title.TextXAlignment = Enum.TextXAlignment.Left
	local reward = text(row, "", UDim2.new(0.26, 0, 0, 20), UDim2.fromScale(0.74, 0), SUN)
	reward.Name = "Reward"
	reward.TextXAlignment = Enum.TextXAlignment.Right
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(0, 24)
	track.Size = UDim2.new(1, 0, 0, 14)
	track.BackgroundColor3 = TRACK
	track.Parent = row
	round(track, 7)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = GREEN
	fill.Parent = track
	round(fill, 7)
	UiKit.skinBar(track, fill, UiKit.Colors.Mint) -- shiny bar (D27 S2b)
	local count = text(track, "", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), INK)
	count.Name = "Count"
	count.ZIndex = 2
	return row
end

-- On phones the list folds to its first quest (D27 S4); tapping the header
-- opens or folds it.
local folded = false
-- 2026-12-17 phone playtest: "there should be a way to close the quests tab
-- similar to the backpack". The round button on the header closes the list
-- down to its header (the next-level and next-island lines too) and opens it.
local closed = false
local lastList: { any } = {}
local introStep: any = nil -- the guided opening step shown instead of quests (D27 S4b)
local introProgress = 0

local function drawIntro(step: any, progress: number)
	for i, row in rows do
		row.Visible = i == 1 and not closed
	end
	local row = rows[1]
	local title = row:FindFirstChild("Title") :: TextLabel
	local reward = row:FindFirstChild("Reward") :: TextLabel
	local track = row:FindFirstChild("Track") :: Frame
	title.Text = step.text
	reward.Text = "+" .. step.reward
	local fill = track:FindFirstChild("Fill") :: Frame
	fill.Size = UDim2.fromScale(math.clamp(progress / step.goal, 0, 1), 1)
	fill.Visible = progress > 0
	local count = track:FindFirstChild("Count") :: TextLabel
	count.Text = string.format("%d/%d", progress, step.goal)
end

local function draw(list: { any })
	lastList = list
	if introStep then
		drawIntro(introStep, introProgress)
		return
	end
	for i, row in rows do
		local entry = list[i]
		local def = entry and Quests.def(cfg, entry.id)
		row.Visible = def ~= nil and not closed and (not folded or i == 1)
		if def then
			local progress = math.clamp(tonumber(entry.progress) or 0, 0, def.goal)
			local title = row:FindFirstChild("Title") :: TextLabel
			local reward = row:FindFirstChild("Reward") :: TextLabel
			local track = row:FindFirstChild("Track") :: Frame
			title.Text = Quests.describe(def)
			reward.Text = "+" .. tostring(Quests.payout(cfg, def.reward, penRate))
			local fill = track:FindFirstChild("Fill") :: Frame
			fill.Size = UDim2.fromScale(progress / def.goal, 1)
			fill.Visible = progress > 0
			local count = track:FindFirstChild("Count") :: TextLabel
			count.Text = string.format("%d/%d", progress, def.goal)
		end
	end
end

local function celebrate(reward: number, what: string?)
	toastToken += 1
	local token = toastToken
	local done = (what or "Quest") .. " done!"
	toast.Text = if reward > 0 then string.format("%s +%d Sunbeams", done, reward) else done
	toast.TextTransparency = 0
	toast.Visible = true
	task.delay(2.5, function()
		if token == toastToken then
			local fade = TweenService:Create(toast, TweenInfo.new(0.5), { TextTransparency = 1 })
			fade.Completed:Connect(function()
				if token == toastToken then
					toast.Visible = false -- no empty gap left in the list
				end
			end)
			fade:Play()
		end
	end)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		EffectsController.burst(root.Position + Vector3.new(0, 2, 0), SUN, 40)
	end
end

local function build()
	local gui = HudController.getGui()
	panel = Instance.new("Frame")
	panel.Name = "QuestList" -- not "...Panel": it stays open beside the other panels
	panel.Position = UDim2.new(0, 12, 0.16, 50) -- under the banner line (a Frame lets touches through to the thumbstick)
	panel.Size = UDim2.fromOffset(240, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = CREAM
	panel.BackgroundTransparency = 0.12
	panel.Parent = gui
	round(panel, 14)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	local header = text(panel, "Sky Quests", UDim2.new(1, 0, 0, 22), UDim2.new(), INK)
	header.LayoutOrder = 0
	header.Size = UDim2.new(1, 0, 0, 30)
	UiKit.skinPanel(panel, UiKit.Colors.Sun, header, UiKit.Icons.Quest) -- D27 S2b
	for i = 1, cfg.ActiveCount do
		rows[i] = makeRow(i)
		rows[i].Visible = false
	end
	-- the whole header is a button that folds the list
	local fold = Instance.new("TextButton")
	fold.Name = "Fold"
	fold.BackgroundTransparency = 1
	fold.Text = ""
	fold.Size = UDim2.fromScale(1, 1)
	fold.ZIndex = header.ZIndex + 2
	fold.Parent = header
	fold.Activated:Connect(function()
		if closed then
			closed = false
			panel:SetAttribute("Closed", false)
		else
			folded = not folded
		end
		draw(lastList)
	end)
	local close = Instance.new("TextButton")
	close.Name = "CloseQuests"
	close.AnchorPoint = Vector2.new(1, 0.5)
	close.Position = UDim2.new(1, 26, 0.5, 0) -- in the header's right padding
	local headPad = Instance.new("UIPadding")
	headPad.PaddingLeft = UDim.new(0, 28) -- even both sides, so the title stays centred
	headPad.PaddingRight = UDim.new(0, 28)
	headPad.Parent = header
	close.Size = UDim2.fromOffset(26, 26)
	close.BackgroundColor3 = UiKit.Colors.Lilac
	close.Font = Enum.Font.GothamBold
	close.TextScaled = true
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Text = "−"
	close.ZIndex = fold.ZIndex + 1
	close.Parent = header
	UiKit.corner(close, UDim.new(0.5, 0))
	UiKit.stroke(close, Color3.new(1, 1, 1), 2)
	close.Activated:Connect(function()
		closed = not closed
		close.Text = if closed then "+" else "−"
		panel:SetAttribute("Closed", closed) -- NextUpController hides its lines too
		draw(lastList)
	end)
	panel:GetAttributeChangedSignal("Closed"):Connect(function()
		close.Text = if panel:GetAttribute("Closed") == true then "+" else "−"
	end)
	local camera = workspace.CurrentCamera
	task.defer(function()
		while camera.ViewportSize.X <= 1 do
			task.wait()
		end
		folded = math.min(camera.ViewportSize.X, camera.ViewportSize.Y) < 500
		draw(lastList)
	end)
	toast = text(panel, "", UDim2.new(1, 0, 0, 22), UDim2.new(), Color3.fromRGB(70, 150, 80))
	toast.Name = "Toast"
	toast.LayoutOrder = 99
	toast.Visible = false
end

function QuestUI.start()
	build()
	ViewStore.onChanged(function(view)
		if type(view) ~= "table" then
			return
		end
		penRate = if type(view.penRate) == "number" then view.penRate else 0
		introStep = Intro.current(view.intro)
		introProgress = if type(view.intro) == "table" and type(view.intro.progress) == "number"
			then view.intro.progress
			else 0
		draw(if type(view.quests) == "table" then view.quests else lastList)
	end)
	local questDone = Remotes.get("QuestDone") :: RemoteEvent
	questDone.OnClientEvent:Connect(function(_id: any, reward: any)
		celebrate(if type(reward) == "number" then reward else 0)
	end)
	local introDone = Remotes.get("IntroStep") :: RemoteEvent
	introDone.OnClientEvent:Connect(function(_id: any, reward: any)
		celebrate(if type(reward) == "number" then reward else 0, "Step")
	end)
end

return QuestUI

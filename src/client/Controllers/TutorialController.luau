--!strict
-- W1 (Emile approved 2026-12-17, "Approve all as recommended"): a louder
-- guided start on top of the D27 S4b intro steps. A phone playtester missed
-- the intro line in the Sky Quests box, so while the intro runs:
--   * a one-line banner at the top right says the step ("Step 2 of 5: ..."),
--   * a soft beam points at the step's target in the world (the nearest cloud,
--     an empty pen, a pen to collect), and an arrow bounces over the Menu
--     button for "Grow your island!",
--   * a brand-new player sees the How to play cards once on joining.
-- The "How to play" menu button reopens the three cards any time. Display
-- only: the server counts the steps and pays (QuestService, Intro).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Intro = require(Shared:WaitForChild("Intro"))
local UiKit = require(Shared:WaitForChild("UiKit"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local ViewStore = require(Controllers:WaitForChild("ViewStore"))
local CloudVisualController = require(Controllers:WaitForChild("CloudVisualController"))
local GuideController = require(Controllers:WaitForChild("GuideController"))

local TutorialController = {}

local C = UiKit.Colors
local player = Players.LocalPlayer
local GLOW = Color3.fromRGB(255, 214, 110)

-- The three picture cards: a big icon, a title and two short lines.
local CARDS = {
	{
		icon = "☁️",
		title = "Catch clouds",
		body = "Walk up to a cloud and press CATCH.\nDrag the net onto the cloud to keep it!",
	},
	{
		icon = "🏝️",
		title = "Pens make Sunbeams",
		body = "Take your clouds home and put them in pens.\nStep on a pen to collect its Sunbeams ☀️.",
	},
	{
		icon = "🌈",
		title = "Grow and explore",
		body = "Spend Sunbeams to grow your island.\nFinish goals to open new Sky Worlds!",
	},
}

local panel: Frame
local cardIcon: TextLabel
local cardTitle: TextLabel
local cardBody: TextLabel
local pageLabel: TextLabel
local backButton: TextButton
local nextButton: TextButton
local page = 1

local banner: TextLabel
local beam: Beam
local fromAttachment: Attachment
local toAttachment: Attachment
local step: Intro.Step? = nil
local stepIndex = 0
local welcomed = false

local function drawCard()
	local card = CARDS[page]
	cardIcon.Text = card.icon
	cardTitle.Text = card.title
	cardBody.Text = card.body
	pageLabel.Text = string.format("%d / %d", page, #CARDS)
	backButton.Visible = page > 1
	nextButton.Text = if page < #CARDS then "Next" else "Let's go!"
end

local function showCards()
	page = 1
	drawCard()
	panel.Visible = true
end

local function label(parent: Instance, order: number, height: number, size: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.LayoutOrder = order
	l.Size = UDim2.new(1, 0, 0, height)
	l.TextWrapped = true
	l.TextScaled = size == nil
	if size then
		l.TextSize = size
	end
	l.Parent = parent
	UiKit.styleText(l, C.Ink)
	return l
end

local function buildCards()
	local gui = HudController.getGui()
	panel = Instance.new("Frame")
	panel.Name = "HowToPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.9, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = C.Cream
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(400, math.huge)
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

	local title = label(panel, 0, 32)
	title.Text = "How to play"
	UiKit.skinPanel(panel, C.Sky, title, "❓")
	cardIcon = label(panel, 1, 64)
	cardIcon.Font = Enum.Font.GothamBold -- emoji glyphs
	cardTitle = label(panel, 2, 30)
	cardBody = label(panel, 3, 0, 19)
	cardBody.AutomaticSize = Enum.AutomaticSize.Y
	pageLabel = label(panel, 4, 18)

	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.LayoutOrder = 5
	row.Size = UDim2.new(1, 0, 0, 46)
	row.Parent = panel
	backButton = Instance.new("TextButton")
	backButton.Name = "Back"
	backButton.Size = UDim2.fromScale(0.38, 1)
	backButton.TextSize = 20
	backButton.Text = "Back"
	backButton.Parent = row
	UiKit.skinButton(backButton, C.Lilac)
	nextButton = Instance.new("TextButton")
	nextButton.Name = "Next"
	nextButton.AnchorPoint = Vector2.new(1, 0)
	nextButton.Position = UDim2.fromScale(1, 0)
	nextButton.Size = UDim2.fromScale(0.58, 1)
	nextButton.TextSize = 20
	nextButton.Parent = row
	UiKit.skinButton(nextButton, C.Mint)
	backButton.Activated:Connect(function()
		page = math.max(1, page - 1)
		drawCard()
	end)
	nextButton.Activated:Connect(function()
		if page < #CARDS then
			page += 1
			drawCard()
		else
			panel.Visible = false
		end
	end)

	local open = Instance.new("TextButton")
	open.Name = "HowToButton"
	open.Text = "How to play"
	HudController.addMenuButton(open, "❓", C.Sky, 3)
	open.Activated:Connect(function()
		if panel.Visible then
			panel.Visible = false
		else
			showCards()
		end
	end)
	drawCard()
end

local function buildBanner()
	local gui = HudController.getGui()
	banner = Instance.new("TextLabel")
	banner.Name = "IntroBanner"
	-- top right: the counters hold the top left and the Menu the bottom right
	banner.AnchorPoint = Vector2.new(1, 0)
	banner.Position = UDim2.new(1, -12, 0, 8)
	banner.Size = UDim2.fromOffset(320, 36)
	banner.BackgroundColor3 = C.Sun
	banner.TextScaled = true
	banner.Visible = false
	banner.Parent = gui
	UiKit.styleText(banner)
	UiKit.corner(banner, UDim.new(0.5, 0))
	UiKit.stroke(banner, C.White, 3)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 5), UDim.new(0, 5)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)
	pad.Parent = banner
end

local function buildBeam()
	fromAttachment = Instance.new("Attachment")
	fromAttachment.Name = "IntroFrom"
	toAttachment = Instance.new("Attachment")
	toAttachment.Name = "IntroTo"
	beam = Instance.new("Beam")
	beam.Name = "IntroGuide"
	beam.Attachment0 = fromAttachment
	beam.Attachment1 = toAttachment
	beam.Color = ColorSequence.new(GLOW)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(0.3, 0.45),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Width0 = 0.4
	beam.Width1 = 1.6
	beam.Segments = 12
	beam.Enabled = false
end

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The player's own pen pads that `want` accepts.
local function nearestPad(from: Vector3, want: (BasePart) -> boolean): BasePart?
	local world = Workspace:FindFirstChild("World")
	local homes = world and world:FindFirstChild("Homes")
	if not homes then
		return nil
	end
	local best, bestDistance = nil, math.huge
	for _, home in homes:GetChildren() do
		local pens = home:FindFirstChild("Pens")
		for _, pen in if pens then pens:GetChildren() else {} do
			local pad = pen:FindFirstChild("Pad")
			if pad and pad:IsA("BasePart") and pad:GetAttribute("Owner") == player.UserId and want(pad) then
				local d = (pad.Position - from).Magnitude
				if d < bestDistance then
					best, bestDistance = pad, d
				end
			end
		end
	end
	return best
end

local function nearestCloud(from: Vector3): BasePart?
	local best, bestDistance = nil, math.huge
	for _, id in CloudVisualController.ids() do
		local pos = CloudVisualController.positionOf(id)
		local model = CloudVisualController.modelOf(id)
		if pos and model and model.PrimaryPart and CloudVisualController.isVisible(id) then
			local d = (pos - from).Magnitude
			if d < bestDistance then
				best, bestDistance = model.PrimaryPart, d
			end
		end
	end
	return best
end

-- What the beam points at for the current step, if anything.
local function target(root: BasePart): BasePart?
	if not step then
		return nil
	end
	local id = step.id
	if id == "catch" then
		-- the first-catch guide (D21) already runs to the starter cloud
		return if GuideController.isGuiding() then nil else nearestCloud(root.Position)
	elseif id == "more" then
		return nearestCloud(root.Position)
	elseif id == "pen" then
		return nearestPad(root.Position, function(pad)
			return pad:GetAttribute("Open") == true and pad:GetAttribute("Rate") == nil
		end)
	elseif id == "collect" then
		return nearestPad(root.Position, function(pad)
			return type(pad:GetAttribute("Rate")) == "number"
		end)
	end
	return nil
end

local function hideBeam()
	beam.Enabled = false
	beam.Parent = nil
end

local function updatePointer()
	HudController.pointAtMenu(step ~= nil and step.id == "island" and not panel.Visible)
	local root = rootPart()
	local aim = root and target(root)
	if not (root and aim) then
		hideBeam()
		return
	end
	if fromAttachment.Parent ~= root then
		fromAttachment.Parent = root
		fromAttachment.Position = Vector3.new(0, 1, 0)
	end
	if toAttachment.Parent ~= aim then
		toAttachment.Parent = aim
	end
	beam.Parent = root
	beam.Enabled = true
end

local function onView(view: any)
	if type(view) ~= "table" then
		return
	end
	step = Intro.current(view.intro)
	stepIndex = if step and type(view.intro) == "table" then view.intro.step else 0
	if step then
		local text = if step.id == "island" then "Open the menu, then My Island!" else step.text
		banner.Text = string.format("Step %d of %d: %s", stepIndex, #Intro.STEPS, text)
		banner.Visible = true
	else
		banner.Visible = false
	end
	-- a brand-new player (first step, nothing done) sees the cards once
	if not welcomed then
		welcomed = true
		if stepIndex == 1 and type(view.intro) == "table" and (view.intro.progress or 0) == 0 then
			showCards()
		end
	end
	updatePointer()
end

function TutorialController.start()
	buildBeam()
	buildBanner()
	buildCards()
	ViewStore.onChanged(onView)
	while true do
		task.wait(0.5)
		if step then
			updatePointer()
		else
			hideBeam()
			HudController.pointAtMenu(false)
		end
	end
end

return TutorialController

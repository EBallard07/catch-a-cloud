--!strict
-- D36 slice 3 (B1): the grown plaza's zones on this client. Free, unsaved,
-- display and requests only (the server checks every trip and gift).
--   Dance Stage: while you stand on it, a Dance button plays the avatar's own
--     dance (the default Animate script's emotes, so everyone sees it).
--   Island of the Hour: the board names the player in this server with the
--     best Island Score (their IslandScore attribute); Visit takes you there.
--   Gift Post: a meeting spot; its prompt opens the Visit list, whose Gift
--     buttons work as anywhere else (D28d).
-- The Sky Market stalls (ShopUI) and the Bounce Course (BounceController's
-- jelly pads) need nothing here.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local VisitUI = require(Controllers:WaitForChild("VisitUI"))

local PlazaController = {}

local player = Players.LocalPlayer
local DANCES = { "dance", "dance2", "dance3" }
local STAGE_CHECK = 0.25 -- seconds between "am I on the stage?" checks

local danceButton: TextButton
local danceIndex = 0
local showcaseTop: Player? = nil

local function prompt(parent: Instance, action: string, object: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.Name = "PlazaPrompt"
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0
	p.MaxActivationDistance = 12
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

-- the stage the character stands on, if any (flat distance and a little height)
local function onStage(): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	for _, stage in CollectionService:GetTagged("DanceStage") do
		if stage:IsA("BasePart") then
			local r = stage:GetAttribute("Radius")
			local radius = if type(r) == "number" then r else math.max(stage.Size.Y, stage.Size.Z) / 2
			local d = (root.Position - stage.Position) * Vector3.new(1, 0, 1)
			local above = root.Position.Y - stage.Position.Y
			if d.Magnitude <= radius and above > 0 and above < 8 then
				return true
			end
		end
	end
	return false
end

local function dance()
	local character = player.Character
	local animate = character and character:FindFirstChild("Animate")
	local play = animate and animate:FindFirstChild("PlayEmote")
	if not (play and play:IsA("BindableFunction")) then
		HudController.showFeedback("Your avatar can't dance here yet.")
		return
	end
	danceIndex = danceIndex % #DANCES + 1
	pcall(play.Invoke, play, DANCES[danceIndex])
end

local function buildDanceButton()
	danceButton = Instance.new("TextButton")
	danceButton.Name = "DanceButton"
	-- the lower middle, clear of the Catch stack and the touch jump button
	danceButton.AnchorPoint = Vector2.new(0.5, 0.5)
	danceButton.Position = UDim2.fromScale(0.5, 0.68)
	danceButton.Size = UDim2.fromOffset(170, 84)
	danceButton.Text = "Dance!"
	danceButton.TextSize = 34
	danceButton.Visible = false
	danceButton.ZIndex = 20
	danceButton.Parent = HudController.getGui()
	UiKit.skinButton(danceButton, UiKit.Colors.Pink)
	danceButton.Activated:Connect(dance)
end

-- the best island in this server, by the IslandScore every player carries
local function bestIsland(): (Player?, number)
	local best, score = nil, -1
	for _, other in Players:GetPlayers() do
		local s = other:GetAttribute("IslandScore")
		if type(s) == "number" and s > score then
			best, score = other, s
		end
	end
	return best, score
end

local function setupShowcase(board: Instance)
	if not board:IsA("BasePart") or board:FindFirstChild("ShowcaseGui") then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "ShowcaseGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	UiKit.styleText(text, UiKit.Colors.Ink)
	text.Parent = gui
	gui.Parent = board
	local visit = prompt(board, "Visit", "Island of the Hour")
	visit.Triggered:Connect(function()
		local top = showcaseTop
		if not top or top.Parent == nil then
			HudController.showFeedback("No island to show yet!")
		elseif top == player then
			HudController.showFeedback("That's your island! " .. UiKit.Icons.Island)
		else
			VisitUI.visit(top.UserId)
		end
	end)
	local function refresh()
		local top, score = bestIsland()
		showcaseTop = top
		text.Text = if top
			then string.format("%s\n%s's island\nScore %d", UiKit.Icons.Island, top.DisplayName, score)
			else UiKit.Icons.Island .. "\nComing soon"
	end
	refresh()
	task.spawn(function()
		while board.Parent do
			task.wait(5)
			refresh()
		end
	end)
end

local function setupGiftPost(post: Instance)
	if not post:IsA("BasePart") or post:FindFirstChild("PlazaPrompt") then
		return
	end
	prompt(post, "Give a gift", "Gift Post").Triggered:Connect(function()
		VisitUI.open()
	end)
end

local function watchTag(tag: string, fn: (Instance) -> ())
	CollectionService:GetInstanceAddedSignal(tag):Connect(fn)
	for _, inst in CollectionService:GetTagged(tag) do
		fn(inst)
	end
end

function PlazaController.start()
	buildDanceButton()
	watchTag("IslandShowcase", setupShowcase)
	watchTag("GiftPost", setupGiftPost)
	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since < STAGE_CHECK then
			return
		end
		since = 0
		danceButton.Visible = onStage()
	end)
end

return PlazaController

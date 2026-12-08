--!strict
-- On-screen HUD built from code: a large Catch button (thumb-reachable on
-- phones) and feedback text. Everyone catches with Track (D27).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local HudController = {}

local player = Players.LocalPlayer
local gui: ScreenGui
local feedback: TextLabel
local hint: TextLabel
local wallet: TextLabel
local catchButton: TextButton
local catchListeners: { () -> () } = {}
local feedbackToken = 0

local CREAM = Color3.fromRGB(255, 250, 238)
local INK = Color3.fromRGB(60, 64, 90)
local SUN = Color3.fromRGB(255, 196, 70)

local function round(inst: GuiObject, radius: UDim?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius or UDim.new(0, 14)
	corner.Parent = inst
end

local function label(name: string, parent: Instance): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = CREAM
	l.TextStrokeTransparency = 0.4
	l.TextStrokeColor3 = INK
	l.TextScaled = true
	l.Parent = parent
	return l
end

function HudController.getGui(): ScreenGui
	return gui
end

function HudController.onCatchPressed(callback: () -> ())
	table.insert(catchListeners, callback)
end

function HudController.setBusy(busy: boolean)
	catchButton.AutoButtonColor = not busy
	catchButton.BackgroundTransparency = if busy then 0.5 else 0
end

function HudController.setHint(text: string?)
	hint.Text = text or ""
	hint.Visible = text ~= nil
end

-- Shows the player's Sunbeams and fluff (display only; the server owns both).
function HudController.setWallet(currency: number, fluff: number)
	wallet.Text = string.format("Sunbeams %d   ·   Fluff %d", currency, fluff)
	wallet.Visible = true
end

function HudController.showFeedback(text: string, color: Color3?, seconds: number?)
	feedbackToken += 1
	local token = feedbackToken
	feedback.Text = text
	feedback.TextColor3 = color or CREAM
	feedback.Visible = true
	task.delay(seconds or 2, function()
		if feedbackToken == token then
			feedback.Visible = false
		end
	end)
end

local function fireCatch()
	for _, callback in catchListeners do
		task.spawn(callback)
	end
end

function HudController.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "CatchHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- scale the whole HUD down a little on small phone screens
	local scale = Instance.new("UIScale")
	scale.Parent = gui

	catchButton = Instance.new("TextButton")
	catchButton.Name = "CatchButton"
	catchButton.AnchorPoint = Vector2.new(1, 1)
	catchButton.Position = UDim2.new(1, -28, 1, -150)
	catchButton.Size = UDim2.fromOffset(140, 140) -- big thumb target for young players (D21)
	catchButton.BackgroundColor3 = SUN
	catchButton.Font = Enum.Font.FredokaOne
	catchButton.Text = "CATCH"
	catchButton.TextColor3 = INK
	catchButton.TextSize = 34
	catchButton.Parent = gui
	round(catchButton, UDim.new(0.5, 0))
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = CREAM
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = catchButton
	catchButton.Activated:Connect(fireCatch)

	feedback = label("Feedback", gui)
	feedback.AnchorPoint = Vector2.new(0.5, 0)
	feedback.Position = UDim2.fromScale(0.5, 0.16)
	feedback.Size = UDim2.new(0.7, 0, 0, 44)
	feedback.Visible = false

	wallet = label("Wallet", gui)
	wallet.AnchorPoint = Vector2.new(0.5, 0)
	wallet.Position = UDim2.new(0.5, 0, 0, 58)
	wallet.Size = UDim2.fromOffset(300, 28)
	wallet.Visible = false

	hint = label("Hint", gui)
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -24)
	hint.Size = UDim2.new(0.6, 0, 0, 40)
	hint.Visible = false

	gui.Parent = player:WaitForChild("PlayerGui")

	local function updateScale()
		local camera = workspace.CurrentCamera
		local shortest = math.min(camera.ViewportSize.X, camera.ViewportSize.Y)
		scale.Scale = math.clamp(shortest / 600, 0.75, 1.2)
	end
	updateScale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)

	-- keyboard and gamepad shortcuts for the Catch button
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX then
			fireCatch()
		end
	end)
end

return HudController

--!strict
-- On-screen HUD built from code (D27 S2b look): Sunbeam and fluff pill
-- counters that count up, a big cloud CATCH button that breathes when a cloud
-- is in reach, toast messages, a hint pill, and one Menu dock that holds every
-- window button (Cloud Book, Upgrades, Pets, Stickers...). Everyone catches
-- with Track (D27).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))

local HudController = {}

local C = UiKit.Colors
local player = Players.LocalPlayer
local gui: ScreenGui
local toast: Frame
local toastText: TextLabel
local hint: TextLabel
local walletRow: Frame
local sunValue: TextLabel
local fluffValue: TextLabel
local catchButton: TextButton
local catchPulse: UIScale
local dock: Frame
local menuButton: TextButton
local dockOpen = true
local catchListeners: { () -> () } = {}
local toastToken = 0
local ready = false

function HudController.getGui(): ScreenGui
	return gui
end

function HudController.onCatchPressed(callback: () -> ())
	table.insert(catchListeners, callback)
end

function HudController.setBusy(busy: boolean)
	catchButton.Active = not busy
	local word = catchButton:FindFirstChild("Word") :: TextLabel?
	if word then
		word.TextTransparency = if busy then 0.5 else 0
	end
end

-- True while a cloud is in reach: the CATCH button breathes to say "tap me".
function HudController.setCatchReady(inReach: boolean)
	ready = inReach
end

function HudController.setHint(text: string?)
	hint.Text = text or ""
	hint.Visible = text ~= nil
end

local function comma(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

-- Shows the player's Sunbeams and fluff (display only; the server owns both).
function HudController.setWallet(currency: number, fluff: number)
	walletRow.Visible = true
	UiKit.countTo(sunValue, currency, comma)
	UiKit.countTo(fluffValue, fluff, comma)
end

-- A toast that slides down from the top, its outline tinted by `color`.
function HudController.showFeedback(text: string, color: Color3?, seconds: number?)
	toastToken += 1
	local token = toastToken
	toastText.Text = text
	local stroke = toast:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = color or C.Sun
	end
	toast.Visible = true
	toast.Position = UDim2.new(0.5, 0, 0, -70)
	TweenService:Create(toast, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0, 68),
	}):Play()
	task.delay(seconds or 2, function()
		if toastToken ~= token then
			return
		end
		local out = TweenService:Create(toast, TweenInfo.new(0.2), { Position = UDim2.new(0.5, 0, 0, -70) })
		out:Play()
		out.Completed:Wait()
		if toastToken == token then
			toast.Visible = false
		end
	end)
end

local function fireCatch()
	for _, callback in catchListeners do
		task.spawn(callback)
	end
end

local function setDock(open: boolean)
	dockOpen = open
	dock.Visible = open
	menuButton.Text = if open then UiKit.Icons.Close else UiKit.Icons.Menu
end

-- Puts a window's open button in the Menu dock with an icon and colour, so the
-- right side of the screen is one tidy column instead of loose boxes.
function HudController.addMenuButton(button: TextButton, icon: string, color: Color3, order: number?)
	button.AnchorPoint = Vector2.zero
	button.Position = UDim2.new()
	button.Size = UDim2.fromOffset(176, 52)
	button.TextSize = 22
	button.TextScaled = false
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.LayoutOrder = order or 0
	button.Parent = dock
	UiKit.skinButton(button, color, icon)
	-- picking a window folds the menu on small screens
	button.Activated:Connect(function()
		local v = workspace.CurrentCamera.ViewportSize
		if math.min(v.X, v.Y) < 500 then
			setDock(false)
		end
	end)
end

local function buildCatchButton()
	-- the holder breathes (pulse); the button inside squashes when pressed
	local holder = Instance.new("Frame")
	holder.Name = "CatchPulse"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(1, 1)
	holder.Position = UDim2.new(1, -28, 1, -40)
	holder.Size = UDim2.fromOffset(150, 150) -- big thumb target for young players (D21)
	holder.Parent = gui
	catchPulse = Instance.new("UIScale")
	catchPulse.Name = "Pulse"
	catchPulse.Parent = holder

	catchButton = Instance.new("TextButton")
	catchButton.Name = "CatchButton"
	catchButton.AnchorPoint = Vector2.new(0.5, 0.5)
	catchButton.Position = UDim2.fromScale(0.5, 0.5)
	catchButton.Size = UDim2.fromScale(1, 1)
	catchButton.Text = ""
	catchButton.AutoButtonColor = false
	catchButton.BackgroundColor3 = C.White
	catchButton.Parent = holder
	UiKit.gradient(catchButton, Color3.fromRGB(255, 230, 130), C.Sun)
	UiKit.corner(catchButton, UDim.new(0.5, 0))
	UiKit.stroke(catchButton, C.White, 6)
	UiKit.bouncy(catchButton)

	local icon = Instance.new("TextLabel")
	icon.Name = "CloudIcon"
	icon.BackgroundTransparency = 1
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.fromScale(0.5, 0.12)
	icon.Size = UDim2.fromScale(0.55, 0.42)
	icon.Text = UiKit.Icons.Fluff
	icon.TextScaled = true
	icon.Font = Enum.Font.GothamBold
	icon.Parent = catchButton
	local word = Instance.new("TextLabel")
	word.Name = "Word"
	word.BackgroundTransparency = 1
	word.AnchorPoint = Vector2.new(0.5, 0)
	word.Position = UDim2.fromScale(0.5, 0.56)
	word.Size = UDim2.fromScale(0.8, 0.26)
	word.Text = "CATCH"
	word.TextScaled = true
	word.Parent = catchButton
	UiKit.styleText(word)
	catchButton.Activated:Connect(fireCatch)

	-- a slow breathe while a cloud is in reach; still otherwise
	task.spawn(function()
		local t = 0
		while true do
			local dt = task.wait()
			t += dt
			local target = if ready then 1 + 0.06 * math.sin(t * 5) else 1
			catchPulse.Scale += (target - catchPulse.Scale) * math.min(1, dt * 10)
		end
	end)
end

local function buildWallet()
	walletRow = Instance.new("Frame")
	walletRow.Name = "Wallet"
	walletRow.BackgroundTransparency = 1
	walletRow.Position = UDim2.fromOffset(34, 12)
	walletRow.Size = UDim2.fromOffset(380, 50)
	walletRow.Visible = false
	walletRow.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 26)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = walletRow
	local _, sun = UiKit.pill(walletRow, UiKit.Icons.Sunbeams, C.Sun, 170)
	sunValue = sun
	local _, fluff = UiKit.pill(walletRow, UiKit.Icons.Fluff, C.Sky, 150)
	fluffValue = fluff
end

local function buildToast()
	toast = Instance.new("Frame")
	toast.Name = "Toast"
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, -70)
	toast.Size = UDim2.new(0.62, 0, 0, 54)
	toast.BackgroundColor3 = C.Ink
	toast.BackgroundTransparency = 0.15
	toast.Visible = false
	toast.ZIndex = 20
	toast.Parent = gui
	UiKit.corner(toast, UDim.new(0.5, 0))
	UiKit.stroke(toast, C.Sun, 4)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(620, 54)
	limit.Parent = toast
	toastText = Instance.new("TextLabel")
	toastText.Name = "Text"
	toastText.BackgroundTransparency = 1
	toastText.Position = UDim2.fromOffset(18, 6)
	toastText.Size = UDim2.new(1, -36, 1, -12)
	toastText.TextScaled = true
	toastText.ZIndex = 21
	toastText.Parent = toast
	UiKit.styleText(toastText)
end

local function buildHint()
	hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -22)
	hint.Size = UDim2.fromOffset(330, 46)
	hint.BackgroundColor3 = C.Ink
	hint.BackgroundTransparency = 0.25
	hint.TextScaled = true
	hint.Visible = false
	hint.Parent = gui
	UiKit.styleText(hint)
	UiKit.corner(hint, UDim.new(0.5, 0))
	UiKit.stroke(hint, C.White, 3)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 7), UDim.new(0, 7)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 16), UDim.new(0, 16)
	pad.Parent = hint
end

local function buildDock()
	menuButton = Instance.new("TextButton")
	menuButton.Name = "MenuButton"
	menuButton.AnchorPoint = Vector2.new(1, 1)
	menuButton.Position = UDim2.new(1, -28, 1, -206)
	menuButton.Size = UDim2.fromOffset(64, 64)
	menuButton.TextSize = 30
	menuButton.Font = Enum.Font.GothamBold -- emoji glyphs
	menuButton.Parent = gui
	UiKit.skinButton(menuButton, C.Lilac)
	UiKit.corner(menuButton, UDim.new(0.5, 0))
	menuButton.Activated:Connect(function()
		setDock(not dockOpen)
	end)

	dock = Instance.new("Frame")
	dock.Name = "MenuDock"
	dock.AnchorPoint = Vector2.new(1, 1)
	dock.Position = UDim2.new(1, -28, 1, -284)
	dock.Size = UDim2.fromOffset(176, 0)
	dock.AutomaticSize = Enum.AutomaticSize.Y
	dock.BackgroundTransparency = 1
	dock.Parent = gui
	-- D28: a grid that fills the right column top to bottom, then starts a
	-- second column to its left when the screen is too short for one
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(176, 52)
	layout.CellPadding = UDim2.fromOffset(12, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.StartCorner = Enum.StartCorner.TopRight
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Parent = dock
	dock.AutomaticSize = Enum.AutomaticSize.XY
	-- buttons shrink a little first, then wrap into the second column
	local fit = Instance.new("UIScale")
	fit.Parent = dock
	local function refit()
		local hud = gui:FindFirstChildOfClass("UIScale")
		local hudScale = if hud then hud.Scale else 1
		local screen = workspace.CurrentCamera.ViewportSize.Y - 60 -- top bar and inset
		local room = screen / hudScale - 284 - 16
		local n = 0
		for _, child in dock:GetChildren() do
			if child:IsA("GuiButton") and child.Visible then
				n += 1
			end
		end
		local need = n * 52 + math.max(0, n - 1) * 12
		fit.Scale = if need > 0 then math.clamp(room / need, 0.8, 1) else 1
		layout.FillDirectionMaxCells = math.max(1, math.floor((room / fit.Scale + 12) / 64))
	end
	dock.ChildAdded:Connect(function()
		task.defer(refit)
	end)
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)
	task.defer(refit)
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

	buildCatchButton()
	buildWallet()
	buildToast()
	buildHint()
	buildDock()

	gui.Parent = player:WaitForChild("PlayerGui")

	local function updateScale()
		local camera = workspace.CurrentCamera
		local shortest = math.min(camera.ViewportSize.X, camera.ViewportSize.Y)
		scale.Scale = math.clamp(shortest / 600, 0.75, 1.2)
	end
	updateScale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	-- the menu starts open on big screens and folded on phones; the viewport
	-- size is only real after the first frame
	setDock(true)
	task.defer(function()
		local camera = workspace.CurrentCamera
		while camera.ViewportSize.X <= 1 do
			task.wait()
		end
		setDock(math.min(camera.ViewportSize.X, camera.ViewportSize.Y) >= 500)
	end)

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

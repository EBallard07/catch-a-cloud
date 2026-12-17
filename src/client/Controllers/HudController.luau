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
local HudConfig = require(Shared.Config:WaitForChild("HudConfig"))
local ViewStore = require(script.Parent:WaitForChild("ViewStore"))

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
local catchHolder: Frame
local stackRight, stackBottom = 28, 40 -- Catch's distance from the screen edges (HUD units)
local placeDock: () -> () = function() end -- set by buildDock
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

-- 2026-12-14 playtest, Emile: "There are too many text pop-ups that come in
-- the middle of the screen". Toasts now slide in from the left, just under
-- the Sunbeam and fluff counters, smaller than before, instead of across the
-- top middle of the screen.
local TOAST_SHOWN = UDim2.fromOffset(34, 66)
local TOAST_HIDDEN = UDim2.fromOffset(-420, 66)

-- A toast that slides in under the counters, its outline tinted by `color`.
function HudController.showFeedback(text: string, color: Color3?, seconds: number?)
	toastToken += 1
	local token = toastToken
	toastText.Text = text
	local stroke = toast:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = color or C.Sun
	end
	toast.Visible = true
	toast.Position = TOAST_HIDDEN
	TweenService:Create(toast, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = TOAST_SHOWN,
	}):Play()
	task.delay(seconds or 2, function()
		if toastToken ~= token then
			return
		end
		local out = TweenService:Create(toast, TweenInfo.new(0.2), { Position = TOAST_HIDDEN })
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

-- W1 (2026-12-17): a bouncing arrow over the Menu button, so the guided start
-- can point at it ("Open the menu, then My Island"). On by `on`, off otherwise.
local menuArrow: TextLabel? = nil
function HudController.pointAtMenu(on: boolean)
	if on and not menuArrow then
		local arrow = Instance.new("TextLabel")
		arrow.Name = "MenuArrow"
		arrow.AnchorPoint = Vector2.new(0.5, 1)
		arrow.Position = UDim2.new(0.5, 0, 0, -4)
		arrow.Size = UDim2.fromOffset(44, 44)
		arrow.BackgroundTransparency = 1
		arrow.Font = Enum.Font.GothamBold -- emoji glyphs
		arrow.TextScaled = true
		arrow.Text = "👇"
		arrow.Parent = menuButton
		menuArrow = arrow
		task.spawn(function()
			local t = 0
			while menuArrow == arrow do
				t += task.wait()
				arrow.Position = UDim2.new(0.5, 0, 0, -4 - math.abs(math.sin(t * 4)) * 10)
			end
		end)
	elseif not on and menuArrow then
		menuArrow:Destroy()
		menuArrow = nil
	end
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
	catchHolder = holder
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
	toast.AnchorPoint = Vector2.new(0, 0)
	toast.Position = TOAST_HIDDEN
	toast.Size = UDim2.new(0.45, 0, 0, 42)
	toast.BackgroundColor3 = C.Ink
	toast.BackgroundTransparency = 0.15
	toast.Visible = false
	toast.ZIndex = 20
	toast.Parent = gui
	UiKit.corner(toast, UDim.new(0.5, 0))
	UiKit.stroke(toast, C.Sun, 4)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(380, 42)
	limit.Parent = toast
	toastText = Instance.new("TextLabel")
	toastText.Name = "Text"
	toastText.BackgroundTransparency = 1
	toastText.Position = UDim2.fromOffset(14, 6)
	toastText.Size = UDim2.new(1, -28, 1, -12)
	toastText.TextScaled = true
	toastText.TextXAlignment = Enum.TextXAlignment.Left
	toastText.ZIndex = 21
	toastText.Parent = toast
	UiKit.styleText(toastText)
end

local function buildHint()
	hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -22)
	-- smaller and softer since the 2026-12-17 phone playtest ("distracting")
	hint.Size = UDim2.fromOffset(250, 34)
	hint.BackgroundColor3 = C.Ink
	hint.BackgroundTransparency = 0.45
	hint.TextScaled = true
	hint.Visible = false
	hint.Parent = gui
	UiKit.styleText(hint)
	UiKit.corner(hint, UDim.new(0.5, 0))
	UiKit.stroke(hint, C.White, 3)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 5), UDim.new(0, 5)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 16), UDim.new(0, 16)
	pad.Parent = hint
end

-- The right-hand stack: Catch at the bottom, the Menu button above it, the
-- dock above that. `right` and `bottom` are Catch's distance from the screen
-- edges, in HUD units (before the HUD's UIScale).
local function placeRightStack(right: number, bottom: number)
	stackRight, stackBottom = right, bottom
	catchHolder.Position = UDim2.new(1, -right, 1, -bottom)
	menuButton.Position = UDim2.new(1, -right, 1, -(bottom + 166))
	placeDock()
	-- the hint sits bottom centre; on narrow screens (portrait phones) that
	-- covers Catch, so it moves up above the Catch and Menu buttons
	local hud = gui:FindFirstChildOfClass("UIScale")
	local s = if hud and hud.Scale > 0 then hud.Scale else 1
	local width = gui.AbsoluteSize.X / s
	local hintRight = width / 2 + hint.Size.X.Offset / 2
	local catchLeft = width - right - catchHolder.Size.X.Offset
	if hintRight > catchLeft - 8 then
		hint.Position = UDim2.new(0.5, 0, 1, -(bottom + 166 + menuButton.Size.Y.Offset + 10))
	else
		hint.Position = UDim2.new(0.5, 0, 1, -22)
	end
end

-- D28 phone pass: on touch screens Roblox puts its jump button at the bottom
-- right, right where Catch was, so a child could jump instead of catching.
-- The stack moves just left of the jump button, bottoms lined up. Reads the
-- jump button's real place, so it fits every phone and tablet.
local function avoidJumpButton()
	local right, bottom = 28, 40
	local touch = player.PlayerGui:FindFirstChild("TouchGui")
	local jump = touch and touch:FindFirstChild("JumpButton", true)
	if
		touch
		and touch:IsA("ScreenGui")
		and touch.Enabled
		and jump
		and jump:IsA("GuiObject")
		and jump.Visible
	then
		local hud = gui:FindFirstChildOfClass("UIScale")
		local s = if hud and hud.Scale > 0 then hud.Scale else 1
		local size = touch.AbsoluteSize
		local fromRight = size.X - jump.AbsolutePosition.X -- the jump button's left edge, from the right
		local fromBottom = size.Y - (jump.AbsolutePosition.Y + jump.AbsoluteSize.Y)
		right = fromRight / s + 12
		bottom = math.max(16, fromBottom / s)
	end
	placeRightStack(right, bottom)
end

local function watchJumpButton()
	local watched: { [Instance]: boolean } = {}
	local function watch(inst: Instance)
		if watched[inst] then
			return
		end
		if inst.Name == "JumpButton" and inst:IsA("GuiObject") then
			watched[inst] = true
			inst:GetPropertyChangedSignal("AbsolutePosition"):Connect(avoidJumpButton)
			inst:GetPropertyChangedSignal("Visible"):Connect(avoidJumpButton)
		elseif inst.Name == "TouchGui" and inst:IsA("ScreenGui") then
			watched[inst] = true
			inst:GetPropertyChangedSignal("Enabled"):Connect(avoidJumpButton)
		else
			return
		end
		task.defer(avoidJumpButton)
	end
	local playerGui = player:WaitForChild("PlayerGui")
	for _, d in playerGui:GetDescendants() do
		watch(d)
	end
	playerGui.DescendantAdded:Connect(watch)
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		task.defer(avoidJumpButton)
	end)
	task.defer(avoidJumpButton) -- also places the stack on screens with no touch controls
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
	dock.ZIndex = 5 -- an open menu sits above the quest panel on small phones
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
	local function hudScale(): number
		local hud = gui:FindFirstChildOfClass("UIScale")
		return if hud and hud.Scale > 0 then hud.Scale else 1
	end
	local function buttonCount(): number
		local n = 0
		for _, child in dock:GetChildren() do
			if child:IsA("GuiButton") and child.Visible then
				n += 1
			end
		end
		return n
	end
	-- HUD units of height between the dock's bottom and the top of the screen
	local function roomAbove(dockBottom: number, top: number): number
		local screen = workspace.CurrentCamera.ViewportSize.Y - 60 -- top bar and inset
		return screen / hudScale() - dockBottom - top
	end
	local function refit()
		local room = roomAbove(-dock.Position.Y.Offset, if dock:GetAttribute("Side") then 110 else 16)
		local n = buttonCount()
		local need = n * 52 + math.max(0, n - 1) * 12
		fit.Scale = if need > 0 then math.clamp(room / need, 0.8, 1) else 1
		layout.FillDirectionMaxCells = math.max(1, math.floor((room / fit.Scale + 12) / 64))
	end
	-- Above the Menu button when 3 or more rows fit there (most screens);
	-- on short phones beside Catch instead, from the bottom up, below the
	-- Sunbeam counters (D28 phone pass: one row a column ran off the screen).
	placeDock = function()
		local aboveBottom = stackBottom + 244
		local rows = math.floor((roomAbove(aboveBottom, 16) + 12) / 64)
		local side = rows < 3
		dock:SetAttribute("Side", side)
		if side then
			dock.Position = UDim2.new(1, -(stackRight + 150 + 12), 1, -stackBottom)
		else
			-- 2026-12-17 phone playtest: "the menu is too far over to the left".
			-- Above the Menu button the dock is clear of the jump button, so it
			-- lines up with the screen's right edge, not with the Catch stack.
			dock.Position = UDim2.new(1, -28, 1, -aboveBottom)
		end
		refit()
	end
	dock.ChildAdded:Connect(function()
		task.defer(refit)
	end)
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		task.defer(placeDock)
	end)
	task.defer(placeDock)
end

-- One window at a time: when a "...Panel" on the HUD opens, any other open
-- one closes. Every window's toggle reads its own Visible, so closing it from
-- here keeps its button in step. Windows added later are watched too, and
-- windows on other ScreenGuis (the pen picker) join through registerPanel.
local extraPanels: { [GuiObject]: boolean } = {}
local watchPanel: (GuiObject) -> () = function() end

local function isHudPanel(inst: Instance): boolean
	return inst:IsA("GuiObject") and inst.Parent == gui and string.sub(inst.Name, -5) == "Panel"
end

local function allPanels(): { GuiObject }
	local out = {}
	for _, child in gui:GetChildren() do
		if isHudPanel(child) then
			table.insert(out, child :: GuiObject)
		end
	end
	for panel in extraPanels do
		if panel.Parent then
			table.insert(out, panel)
		else
			extraPanels[panel] = nil
		end
	end
	return out
end

local function watchPanels()
	local watched: { [Instance]: boolean } = {}
	watchPanel = function(panel: GuiObject)
		if watched[panel] then
			return
		end
		watched[panel] = true
		panel:GetPropertyChangedSignal("Visible"):Connect(function()
			if not panel.Visible then
				return
			end
			for _, other in allPanels() do
				if
					other ~= panel
					and not (HudConfig.KeepOpen :: { [string]: boolean })[other.Name]
					and other.Visible
				then
					other.Visible = false
				end
			end
		end)
	end
	local function onChild(inst: Instance)
		if isHudPanel(inst) then
			watchPanel(inst :: GuiObject)
		end
	end
	for _, child in gui:GetChildren() do
		onChild(child)
	end
	gui.ChildAdded:Connect(onChild)
	for panel in extraPanels do
		watchPanel(panel)
	end
end

-- A window that lives outside the HUD (its own ScreenGui) or isn't named
-- "...Panel" still takes part in one-window-at-a-time.
function HudController.registerPanel(panel: GuiObject)
	extraPanels[panel] = true
	if HudConfig.OnePanelAtATime then
		watchPanel(panel)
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

	buildCatchButton()
	buildWallet()
	buildToast()
	buildHint()
	buildDock()

	gui.Parent = player:WaitForChild("PlayerGui")
	if HudConfig.OnePanelAtATime then
		watchPanels()
	end

	local function updateScale()
		local camera = workspace.CurrentCamera
		local shortest = math.min(camera.ViewportSize.X, camera.ViewportSize.Y)
		scale.Scale = math.clamp(shortest / 600, 0.75, 1.2)
	end
	updateScale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	watchJumpButton()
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

function HudController.start()
	-- the Sunbeam and fluff counters follow every new data view (they lost
	-- their only caller when the garden was retired in D31 S3)
	ViewStore.onChanged(function(view: any)
		if type(view) == "table" and type(view.currency) == "number" then
			HudController.setWallet(view.currency, if type(view.fluff) == "number" then view.fluff else 0)
		end
	end)
end

return HudController

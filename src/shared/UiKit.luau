--!strict
-- The D27 UI kit (PLAN.md section 22, S2b): one candy-sky look for every
-- screen, so nothing is a plain cream box any more. Panels get a soft
-- gradient, a thick white outline, a shadow and a coloured ribbon title;
-- buttons are chunky with a darker bottom edge and squash when pressed;
-- counters are pills with an icon bubble; floating names are readable pills
-- that walls and trees never hide. Icons are emoji (built-in, no uploads).
-- Shared so the server's plot labels use the same name tags.

local TweenService = game:GetService("TweenService")

local UiMath = require(script.Parent:WaitForChild("UiMath"))

local UiKit = {}

UiKit.Colors = {
	Sky = Color3.fromRGB(110, 186, 255),
	Lilac = Color3.fromRGB(186, 156, 255),
	Sun = Color3.fromRGB(255, 200, 64),
	Pink = Color3.fromRGB(255, 128, 186),
	Mint = Color3.fromRGB(88, 214, 160),
	Peach = Color3.fromRGB(255, 160, 110),
	Cream = Color3.fromRGB(255, 251, 242),
	Ink = Color3.fromRGB(52, 54, 92),
	White = Color3.fromRGB(255, 255, 255),
}

UiKit.Icons = {
	Sunbeams = "☀️",
	Fluff = "☁️",
	Book = "📖",
	Pet = "🐾",
	Stickers = "⭐",
	Upgrades = "⬆️",
	Island = "🏝️",
	Gift = "🎁",
	Trade = "🤝",
	Menu = "🎒",
	Close = "✖️",
	Quest = "🎯",
	Storm = "⛈️",
	Lock = "🔒",
	Heart = "💖",
	Sound = "🔊",
	Visit = "🧭",
	Water = "💧",
	Codes = "🎟️",
	Shop = "🛍️",
	Inventory = "👕",
}

UiKit.Font = Enum.Font.FredokaOne

local POP = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local QUICK = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function darker(c: Color3, by: number): Color3
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, math.min(1, s + by * 0.3), math.max(0, v - by))
end

local function lighter(c: Color3, by: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), by)
end

function UiKit.corner(inst: GuiObject, radius: UDim?)
	local existing = inst:FindFirstChildOfClass("UICorner")
	local corner = existing or Instance.new("UICorner")
	corner.CornerRadius = radius or UDim.new(0, 16)
	corner.Parent = inst
end

function UiKit.stroke(inst: GuiObject, color: Color3, thickness: number)
	local existing = inst:FindFirstChildOfClass("UIStroke")
	local s = existing or Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
end

function UiKit.gradient(inst: GuiObject, top: Color3, bottom: Color3)
	local existing = inst:FindFirstChildOfClass("UIGradient")
	local g = existing or Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(top, bottom)
	g.Parent = inst
end

-- Text that reads on any background: bold font, white with a dark outline.
function UiKit.styleText(l: TextLabel | TextButton, color: Color3?)
	l.Font = UiKit.Font
	l.TextColor3 = color or UiKit.Colors.White
	l.TextStrokeColor3 = UiKit.Colors.Ink
	l.TextStrokeTransparency = if color then 1 else 0
end

-- A round coloured bubble holding an emoji icon.
function UiKit.iconBubble(parent: Instance, icon: string, color: Color3, size: number): TextLabel
	local b = Instance.new("TextLabel")
	b.Name = "Icon"
	b.Size = UDim2.fromOffset(size, size)
	b.BackgroundColor3 = color
	b.Text = icon
	b.TextScaled = true
	b.Font = Enum.Font.GothamBold
	b.TextColor3 = UiKit.Colors.White
	b.Parent = parent
	UiKit.corner(b, UDim.new(0.5, 0))
	UiKit.stroke(b, UiKit.Colors.White, 3)
	local pad = Instance.new("UIPadding")
	local p = UDim.new(0, math.floor(size * 0.16))
	pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = p, p, p, p
	pad.Parent = b
	return b
end

-- Set by the client SoundController (D27 S3): called on every bouncy press.
UiKit.onTap = nil :: (() -> ())?

-- Squash on press, grow a little on hover, spring back on release.
function UiKit.bouncy(button: GuiButton)
	local scale = button:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = button
	local function to(v: number, info: TweenInfo)
		TweenService:Create(scale, info, { Scale = v }):Play()
	end
	button.MouseEnter:Connect(function()
		to(1.05, QUICK)
	end)
	button.MouseLeave:Connect(function()
		to(1, QUICK)
	end)
	button.MouseButton1Down:Connect(function()
		to(0.92, QUICK)
	end)
	button.MouseButton1Up:Connect(function()
		to(1, POP)
	end)
	button.Activated:Connect(function()
		to(1, POP)
		local tap = UiKit.onTap
		if tap then
			tap()
		end
	end)
end

-- Recolours a skinned button: light top, the colour, then a darker lip along
-- the bottom for depth. Cheap, so it can run on every selection change.
function UiKit.tintButton(button: GuiObject, color: Color3)
	local g = button:FindFirstChildOfClass("UIGradient") or Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, lighter(color, 0.3)),
		ColorSequenceKeypoint.new(0.78, color),
		ColorSequenceKeypoint.new(0.8, darker(color, 0.22)),
		ColorSequenceKeypoint.new(1, darker(color, 0.22)),
	})
	g.Parent = button
end

-- Makes an existing button chunky: colour gradient with a darker lip along the
-- bottom for depth, white outline, white outlined text, an optional icon, the bounce,
-- and never smaller than 44 points.
function UiKit.skinButton(button: TextButton, color: Color3, icon: string?)
	button.AutoButtonColor = false
	button.BackgroundColor3 = UiKit.Colors.White
	UiKit.tintButton(button, color)
	UiKit.corner(button, UDim.new(0, 14))
	UiKit.stroke(button, UiKit.Colors.White, 3)
	UiKit.styleText(button)
	if not button.TextScaled and button.TextSize < 22 then
		button.TextSize = 22
	end
	local size = button.Size
	button.Size = UDim2.new(
		size.X.Scale,
		if size.X.Scale == 0 then UiMath.tapSize(size.X.Offset) else size.X.Offset,
		size.Y.Scale,
		if size.Y.Scale == 0 then UiMath.tapSize(size.Y.Offset) else size.Y.Offset
	)
	if icon and not button:FindFirstChild("Icon") then
		local h = math.max(26, (button.Size.Y.Offset or 44) - 14)
		local bubble = UiKit.iconBubble(button, icon, darker(color, 0.1), h)
		bubble.AnchorPoint = Vector2.new(0, 0.5)
		-- the button's left padding moves children too, so step back over it
		bubble.Position = UDim2.new(0, -h - 4, 0.5, 0)
		bubble.ZIndex = button.ZIndex + 1
		local pad = button:FindFirstChildOfClass("UIPadding") or Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, h + 10)
		pad.Parent = button
	end
	UiKit.bouncy(button)
end

-- Makes an existing panel friendly: soft gradient, thick white outline, a
-- coloured ribbon behind its title label, a drop shadow, and a pop-in
-- whenever it is shown.
function UiKit.skinPanel(panel: Frame, color: Color3, title: TextLabel?, icon: string?)
	panel.BackgroundColor3 = UiKit.Colors.White
	UiKit.gradient(panel, UiKit.Colors.Cream, lighter(color, 0.78))
	UiKit.corner(panel, UDim.new(0, 22))
	UiKit.stroke(panel, UiKit.Colors.White, 5)
	if title then
		title.BackgroundTransparency = 0
		title.BackgroundColor3 = color
		UiKit.styleText(title)
		UiKit.corner(title, UDim.new(0, 12))
		if icon and not string.find(title.Text, icon, 1, true) then
			title.Text = icon .. "  " .. title.Text
		end
	end
	local scale = panel:FindFirstChild("PopScale") :: UIScale?
	if not scale then
		local s = Instance.new("UIScale")
		s.Name = "PopScale"
		s.Parent = panel
		scale = s
	end
	UiKit.popToFit(panel, scale :: UIScale)
end

-- Phone pass (D34): pixels kept clear at each screen edge around a panel.
local FIT_MARGIN = 8

-- The scale at which `panel` fits its screen: its natural size (what it
-- would be at scale 1, HUD scale included) against the screen less margins.
local function screenFit(panel: GuiObject, scale: UIScale): number
	local screen = panel:FindFirstAncestorWhichIsA("LayerCollector")
	if not (screen and screen:IsA("GuiBase2d")) then
		return 1
	end
	local now = if scale.Scale > 0 then scale.Scale else 1
	local natural = panel.AbsoluteSize / now
	local avail = screen.AbsoluteSize - Vector2.new(FIT_MARGIN * 2, FIT_MARGIN * 2)
	return UiMath.fitScale(natural.X, natural.Y, avail.X, avail.Y)
end

-- Pops `panel` in whenever it is shown, to the largest size that fits the
-- screen (full size on big screens; a short phone shrinks tall panels so
-- nothing is cut off), and keeps it fitting when its content or the screen
-- changes while it is open.
function UiKit.popToFit(panel: GuiObject, scale: UIScale)
	local popping = false
	local function refit()
		if panel.Visible and not popping then
			local fit = screenFit(panel, scale)
			if math.abs(fit - scale.Scale) > 0.01 then
				scale.Scale = fit
			end
		end
	end
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if not panel.Visible then
			return
		end
		local fit = screenFit(panel, scale)
		scale.Scale = 0.85 * fit
		popping = true
		local tween = TweenService:Create(scale, POP, { Scale = fit })
		tween.Completed:Once(function()
			popping = false
			refit() -- content filled in while it popped
		end)
		tween:Play()
	end)
	panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			task.defer(refit)
		end)
	end
end

-- A pill counter with an icon bubble. Returns the pill and its number label.
function UiKit.pill(parent: Instance, icon: string, color: Color3, width: number): (Frame, TextLabel)
	local pill = Instance.new("Frame")
	pill.Size = UDim2.fromOffset(width, 44)
	pill.BackgroundColor3 = UiKit.Colors.White
	pill.Parent = parent
	UiKit.gradient(pill, lighter(color, 0.35), color)
	UiKit.corner(pill, UDim.new(0.5, 0))
	UiKit.stroke(pill, UiKit.Colors.White, 3)
	local bubble = UiKit.iconBubble(pill, icon, darker(color, 0.12), 50)
	bubble.AnchorPoint = Vector2.new(0, 0.5)
	bubble.Position = UDim2.new(0, -10, 0.5, 0)
	local value = Instance.new("TextLabel")
	value.Name = "Value"
	value.BackgroundTransparency = 1
	value.AnchorPoint = Vector2.new(0, 0.5)
	value.Position = UDim2.new(0, 46, 0.5, 0)
	value.Size = UDim2.new(1, -56, 0, 30)
	value.TextScaled = true
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.Parent = pill
	UiKit.styleText(value)
	return pill, value
end

-- Counts a label from its shown number to `to`, with a little bounce.
function UiKit.countTo(label: TextLabel, to: number, format: ((number) -> string)?)
	local fmt = format or tostring
	local from = tonumber(label:GetAttribute("Shown")) or to
	label:SetAttribute("Shown", to)
	if from == to then
		label.Text = fmt(to)
		return
	end
	local token = (tonumber(label:GetAttribute("CountToken")) or 0) + 1
	label:SetAttribute("CountToken", token)
	local holder = label.Parent
	local scale = holder and holder:FindFirstChild("BumpScale") :: UIScale?
	if holder and holder:IsA("GuiObject") and not scale then
		local s = Instance.new("UIScale")
		s.Name = "BumpScale"
		s.Parent = holder
		scale = s
	end
	if scale and to > from then
		scale.Scale = 1.15
		TweenService:Create(scale, POP, { Scale = 1 }):Play()
	end
	task.spawn(function()
		for _, v in UiMath.countSteps(from, to, 14) do
			if label:GetAttribute("CountToken") ~= token then
				return
			end
			label.Text = fmt(v)
			task.wait(1 / 30)
		end
	end)
end

-- A progress bar with a shine stripe. Returns the bar and its fill.
function UiKit.skinBar(back: Frame, fill: Frame, color: Color3)
	back.BackgroundColor3 = UiKit.Colors.White
	back.BackgroundTransparency = 0.25
	UiKit.corner(back, UDim.new(0.5, 0))
	fill.BackgroundColor3 = UiKit.Colors.White
	UiKit.gradient(fill, lighter(color, 0.35), color)
	UiKit.corner(fill, UDim.new(0.5, 0))
	if not fill:FindFirstChild("Shine") then
		local shine = Instance.new("Frame")
		shine.Name = "Shine"
		shine.BackgroundColor3 = UiKit.Colors.White
		shine.BackgroundTransparency = 0.55
		shine.Position = UDim2.new(0, 4, 0.15, 0)
		shine.Size = UDim2.new(1, -8, 0.25, 0)
		shine.Parent = fill
		UiKit.corner(shine, UDim.new(0.5, 0))
	end
end

-- A floating name over something in the world that is always readable: a
-- rounded dark pill, bold outlined text, a fixed size on screen, drawn on top
-- of walls and trees, never dimmed by night lighting. Fades out far away.
function UiKit.nameTag(adornee: Instance, text: string, opts: { [string]: any }?): BillboardGui
	local o = opts or {}
	local accent: Color3 = o.color or UiKit.Colors.Sun
	local board = Instance.new("BillboardGui")
	board.Name = o.name or "NameTag"
	board.Adornee = adornee
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.Size = UDim2.fromOffset(o.width or 230, o.height or 46)
	board.StudsOffsetWorldSpace = o.offset or Vector3.new(0, 6, 0)
	board.MaxDistance = o.maxDistance or 220
	board.ResetOnSpawn = false
	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.Size = UDim2.fromScale(1, 1)
	pill.BackgroundColor3 = UiKit.Colors.Ink
	pill.BackgroundTransparency = 0.25
	pill.Parent = board
	UiKit.corner(pill, UDim.new(0.5, 0))
	UiKit.stroke(pill, accent, 3)
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -20, 1, -8)
	label.Position = UDim2.fromOffset(10, 4)
	label.TextScaled = true
	label.Text = text
	label.RichText = true
	label.Parent = pill
	UiKit.styleText(label)
	label.TextStrokeTransparency = 0.2
	board.Parent = o.parent or adornee
	return board
end

-- Changes a name tag's text.
function UiKit.setTag(board: BillboardGui, text: string)
	local pill = board:FindFirstChild("Pill")
	local label = pill and pill:FindFirstChild("Text")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

return UiKit

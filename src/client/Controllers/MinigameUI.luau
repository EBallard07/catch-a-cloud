--!strict
-- Draws the two catch minigames (D15) and collects input.
--   Ring:  tap when the shrinking ring overlaps the golden band.
--   Track: drag the net circle to keep it on the wobbling cloud.
-- Results are sent to the server, which re-checks everything.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchMath = require(Shared:WaitForChild("CatchMath"))
local CatchConfig = require(Shared.Config:WaitForChild("CatchConfig"))
local HudController = require(script.Parent:WaitForChild("HudController"))

local MinigameUI = {}

-- bumped by cancel(); a running minigame stops when it sees a new value
local cancelToken = 0

-- Closes any running minigame at once (for example when the player falls off
-- an island, D21). The play function then reports `cancelled = true`.
function MinigameUI.cancel()
	cancelToken += 1
end

local PANEL = 260 -- pixels, before HUD scaling
local SUN = Color3.fromRGB(255, 196, 70)
local CREAM = Color3.fromRGB(255, 250, 238)
local INK = Color3.fromRGB(60, 64, 90)

local function circle(parent: Instance, size: number, color: Color3, thickness: number, fill: boolean): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = UDim2.fromOffset(size, size)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = if fill then 0 else 1
	f.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = f
	if thickness > 0 then
		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Thickness = thickness
		stroke.Parent = f
	end
	return f
end

local function makeOverlay(title: string): (Frame, Frame, TextButton)
	local gui = HudController.getGui()
	-- full-screen invisible button: any tap during the ring counts
	local tapCatcher = Instance.new("TextButton")
	tapCatcher.Name = "MinigameTapCatcher"
	tapCatcher.Size = UDim2.fromScale(1, 1)
	tapCatcher.BackgroundTransparency = 1
	tapCatcher.Text = ""
	tapCatcher.AutoButtonColor = false
	tapCatcher.ZIndex = 10
	tapCatcher.Parent = gui

	local overlay = Instance.new("Frame")
	overlay.Name = "Minigame"
	overlay.AnchorPoint = Vector2.new(0.5, 0.5)
	overlay.Position = UDim2.fromScale(0.5, 0.5)
	overlay.Size = UDim2.fromOffset(PANEL + 40, PANEL + 80)
	overlay.BackgroundColor3 = INK
	overlay.BackgroundTransparency = 0.35
	overlay.ZIndex = 11
	overlay.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 24)
	corner.Parent = overlay

	local heading = Instance.new("TextLabel")
	heading.BackgroundTransparency = 1
	heading.Size = UDim2.new(1, 0, 0, 40)
	heading.Font = Enum.Font.FredokaOne
	heading.Text = title
	heading.TextColor3 = CREAM
	heading.TextScaled = true
	heading.ZIndex = 12
	heading.Parent = overlay

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -20)
	panel.Size = UDim2.fromOffset(PANEL, PANEL)
	panel.BackgroundTransparency = 1
	panel.ZIndex = 12
	panel.Parent = overlay
	return overlay, panel, tapCatcher
end

local function isTapInput(input: InputObject): boolean
	local t = input.UserInputType
	if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
		return true
	end
	local k = input.KeyCode
	return k == Enum.KeyCode.Space
		or k == Enum.KeyCode.E
		or k == Enum.KeyCode.ButtonA
		or k == Enum.KeyCode.ButtonX
end

-- Style A. Returns the server time of the player's tap, or nil if they never
-- tapped, and whether the minigame was cancelled.
function MinigameUI.playRing(challenge: any): (number?, boolean)
	local token = cancelToken
	local overlay, panel, tapCatcher = makeOverlay("Tap when the ring hits gold!")
	-- UIStroke draws outward from the frame edge, so start the frame at the inner
	-- edge of the hit band and let the stroke cover the band's full width.
	local bandWidth = PANEL * challenge.window / 2
	local band =
		circle(panel, PANEL * (challenge.target - challenge.window / 2), SUN, math.max(4, bandWidth), false)
	band.ZIndex = 13
	local ring = circle(panel, PANEL, CREAM, 5, false)
	ring.ZIndex = 14
	local cloudDot = circle(panel, 26, CREAM, 0, true)
	cloudDot.ZIndex = 15

	local tapTime: number? = nil
	local function onInput(input: InputObject)
		if tapTime == nil and isTapInput(input) and Workspace:GetServerTimeNow() >= challenge.startTime then
			tapTime = Workspace:GetServerTimeNow()
		end
	end
	local c1 = tapCatcher.InputBegan:Connect(onInput)
	local c2 = UserInputService.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Keyboard
			or input.UserInputType == Enum.UserInputType.Gamepad1
		then
			onInput(input)
		end
	end)

	local timeout = challenge.startTime + challenge.period * 5
	while tapTime == nil and Workspace:GetServerTimeNow() < timeout and token == cancelToken do
		local elapsed = Workspace:GetServerTimeNow() - challenge.startTime
		local scale = CatchMath.ringScale(elapsed, challenge.period)
		ring.Size = UDim2.fromOffset(PANEL * scale, PANEL * scale)
		RunService.RenderStepped:Wait()
	end
	local cancelled = token ~= cancelToken
	if not cancelled then
		-- freeze the ring where the player tapped, briefly, for feedback
		task.wait(0.15)
	end
	c1:Disconnect()
	c2:Disconnect()
	overlay:Destroy()
	tapCatcher:Destroy()
	return if cancelled then nil else tapTime, cancelled
end

-- Style B. Returns the reticle samples (elapsed seconds, normalised x/y) and
-- whether the minigame was cancelled.
function MinigameUI.playTrack(challenge: any): ({ CatchMath.Sample }, boolean)
	local token = cancelToken
	local overlay, panel, tapCatcher = makeOverlay("Drag the net onto the cloud!")
	tapCatcher.Active = false -- let drags reach the panel logic below
	local params = CatchMath.trackParams(challenge.seed, challenge.trackDifficulty)

	local field = Instance.new("Frame")
	field.Size = UDim2.fromScale(1, 1)
	field.BackgroundColor3 = CREAM
	field.BackgroundTransparency = 0.85
	field.ZIndex = 12
	field.Parent = panel
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(0, 16)
	fc.Parent = field

	local target = circle(panel, 34, CREAM, 0, true)
	target.ZIndex = 13
	local reticleSize = math.floor(PANEL * challenge.trackHitRadius * 2)
	local reticle = circle(panel, reticleSize, SUN, 4, false)
	reticle.ZIndex = 14

	local meterBack = Instance.new("Frame")
	meterBack.AnchorPoint = Vector2.new(0.5, 0)
	meterBack.Position = UDim2.new(0.5, 0, 0, 44)
	meterBack.Size = UDim2.new(0.8, 0, 0, 10)
	meterBack.BackgroundColor3 = CREAM
	meterBack.BackgroundTransparency = 0.6
	meterBack.ZIndex = 12
	meterBack.Parent = overlay
	local meter = meterBack:Clone()
	meter.AnchorPoint = Vector2.new(0, 0)
	meter.Position = UDim2.new(0, 0, 0, 0)
	meter.Size = UDim2.fromScale(0, 1)
	meter.BackgroundColor3 = SUN
	meter.BackgroundTransparency = 0
	meter.ZIndex = 13
	meter.Parent = meterBack

	local rx, ry = 0.5, 0.5
	local function setFromScreen(pos: Vector3 | Vector2)
		local abs = panel.AbsolutePosition
		local size = panel.AbsoluteSize
		rx = math.clamp((pos.X - abs.X) / size.X, 0, 1)
		ry = math.clamp((pos.Y - abs.Y) / size.Y, 0, 1)
	end
	-- Only a press that starts on (or near) the panel grabs the net, and only that
	-- same touch moves it. Other touches, such as the movement thumbstick or a
	-- camera drag, are ignored instead of teleporting the net to the panel edge.
	local grab: InputObject? = nil
	local function nearPanel(pos: Vector3): boolean
		local abs = panel.AbsolutePosition
		local size = panel.AbsoluteSize
		local margin = size.X * CatchConfig.Track.grabMargin
		return pos.X >= abs.X - margin
			and pos.X <= abs.X + size.X + margin
			and pos.Y >= abs.Y - margin
			and pos.Y <= abs.Y + size.Y + margin
	end
	local conns = {
		UserInputService.InputBegan:Connect(function(input)
			local kind = input.UserInputType
			if
				grab == nil
				and (kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1)
				and nearPanel(input.Position)
			then
				grab = input
				setFromScreen(input.Position)
			end
		end),
		UserInputService.InputChanged:Connect(function(input)
			local current = grab
			if not current then
				return
			end
			local mouseDrag = current.UserInputType == Enum.UserInputType.MouseButton1
				and input.UserInputType == Enum.UserInputType.MouseMovement
			if input == current or mouseDrag then
				setFromScreen(input.Position)
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			local current = grab
			if not current then
				return
			end
			local mouseUp = current.UserInputType == Enum.UserInputType.MouseButton1
				and input.UserInputType == Enum.UserInputType.MouseButton1
			if input == current or mouseUp then
				grab = nil
			end
		end),
	}

	local samples: { CatchMath.Sample } = {}
	local hits = 0
	local nextSample = 0
	local duration = challenge.trackDuration
	while true do
		local elapsed = Workspace:GetServerTimeNow() - challenge.startTime
		if elapsed > duration or token ~= cancelToken then
			break
		end
		local tx, ty = CatchMath.trackTarget(params, math.max(elapsed, 0))
		target.Position = UDim2.fromScale(tx, ty)
		reticle.Position = UDim2.fromScale(rx, ry)
		if elapsed >= nextSample and elapsed >= 0 then
			table.insert(samples, { t = elapsed, x = rx, y = ry })
			if math.sqrt((rx - tx) ^ 2 + (ry - ty) ^ 2) <= challenge.trackHitRadius then
				hits += 1
			end
			nextSample = elapsed + challenge.sampleInterval
			meter.Size =
				UDim2.fromScale(math.min(1, hits / math.max(1, duration / challenge.sampleInterval * 0.6)), 1)
		end
		RunService.RenderStepped:Wait()
	end
	for _, c in conns do
		c:Disconnect()
	end
	overlay:Destroy()
	tapCatcher:Destroy()
	return samples, token ~= cancelToken
end

return MinigameUI

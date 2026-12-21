--!strict
-- Draws the Track catch minigame (the only style since D27) and collects input:
-- drag the net hoop onto the wobbling cloud. Since D27 S3 the target is the real
-- cloud (a ViewportFrame copy of its model) that squishes while it is in the
-- net, the title says the cloud's name, and showResult pops a spin on a catch
-- or lets the cloud drift off on a miss. The server re-checks every sample.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchMath = require(Shared:WaitForChild("CatchMath"))
local CatchConfig = require(Shared.Config:WaitForChild("CatchConfig"))
local HudConfig = require(Shared.Config:WaitForChild("HudConfig"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local BoostStore = require(script.Parent:WaitForChild("BoostStore"))
local HudController = require(script.Parent:WaitForChild("HudController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local MinigameUI = {}

-- bumped by cancel(); a running minigame stops when it sees a new value
local cancelToken = 0

-- Closes any running minigame at once (for example when the player falls off
-- an island, D21). The play function then reports `cancelled = true`.
function MinigameUI.cancel()
	cancelToken += 1
end

local C = UiKit.Colors
local PANEL = 260 -- pixels, before HUD scaling
local CLOUD = 104 -- size of the cloud picture inside the field

local function circle(parent: Instance, size: number, color: Color3, fill: boolean): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = UDim2.fromOffset(size, size)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = if fill then 0 else 1
	f.Parent = parent
	UiKit.corner(f, UDim.new(0.5, 0))
	return f
end

-- A picture of the cloud: a copy of its model in a ViewportFrame. Falls back
-- to a soft cream puff if there is no model to copy.
local function cloudPicture(parent: Instance, model: Model?, size: number): GuiObject
	local copy: Model? = nil
	if model then
		local ok, result = pcall(function()
			return model:Clone()
		end)
		copy = if ok then result else nil
	end
	if not copy then
		local puff = circle(parent, math.floor(size * 0.6), C.Cream, true)
		UiKit.stroke(puff, C.White, 4)
		return puff
	end
	local vp = Instance.new("ViewportFrame")
	vp.Name = "CloudPicture"
	vp.AnchorPoint = Vector2.new(0.5, 0.5)
	vp.Position = UDim2.fromScale(0.5, 0.5)
	vp.Size = UDim2.fromOffset(size, size)
	vp.BackgroundTransparency = 1
	vp.Ambient = Color3.fromRGB(205, 205, 225)
	vp.LightColor = Color3.fromRGB(255, 250, 240)
	vp.LightDirection = Vector3.new(-1, -2, -1)
	vp.Parent = parent
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.LocalTransparencyModifier = 0
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("BillboardGui") then
			d:Destroy()
		end
	end
	copy:PivotTo(CFrame.new())
	copy.Parent = vp
	local box, extents = copy:GetBoundingBox()
	local radius = math.max(extents.Magnitude / 2, 1)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	-- 2.7 radii away fits the whole cloud at a 40 degree view
	camera.CFrame = CFrame.lookAt(box.Position + Vector3.new(0, radius * 0.35, radius * 2.7), box.Position)
	camera.Parent = vp
	vp.CurrentCamera = camera
	return vp
end

local function makeOverlay(title: string): (Frame, Frame, TextButton, Frame)
	local gui = HudController.getGui()
	-- full-screen invisible button that swallows taps during the minigame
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
	overlay.Size = UDim2.fromOffset(PANEL + 40, PANEL + 104)
	overlay.BackgroundColor3 = C.White
	overlay.ZIndex = 11
	overlay.Parent = gui
	UiKit.corner(overlay, UDim.new(0, 28))
	UiKit.gradient(overlay, C.Sky, C.Lilac)
	UiKit.stroke(overlay, C.White, 5)
	local pop = Instance.new("UIScale")
	pop.Scale = 0.6
	pop.Parent = overlay
	local popIn = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(pop, popIn, { Scale = 1 }):Play()

	local heading = Instance.new("TextLabel")
	heading.Name = "Title"
	heading.BackgroundTransparency = 1
	heading.Position = UDim2.fromOffset(14, 8)
	heading.Size = UDim2.new(1, -28, 0, 40)
	heading.Text = title
	heading.TextScaled = true
	heading.ZIndex = 12
	heading.Parent = overlay
	UiKit.styleText(heading)

	-- D7: while paid luck runs, say so on the catch itself (odds in the Cloud Book)
	local paid = BoostStore.get().paidLuck
	if paid > 1 then
		local luck = Instance.new("TextLabel")
		luck.Name = "Luck"
		luck.AnchorPoint = Vector2.new(1, 0)
		luck.BackgroundTransparency = 1
		luck.Position = UDim2.new(1, -12, 0, 30)
		luck.Size = UDim2.fromOffset(110, 22)
		luck.Text = "🍀 Luck x" .. tostring(paid)
		luck.TextScaled = true
		luck.ZIndex = 12
		luck.Parent = overlay
		UiKit.styleText(luck)
	end

	local meterBack = Instance.new("Frame")
	meterBack.Name = "Meter"
	meterBack.AnchorPoint = Vector2.new(0.5, 0)
	meterBack.Position = UDim2.new(0.5, 0, 0, 54)
	meterBack.Size = UDim2.new(0.8, 0, 0, 16)
	meterBack.ZIndex = 12
	meterBack.Parent = overlay
	local meter = Instance.new("Frame")
	meter.Name = "Fill"
	meter.Size = UDim2.fromScale(0, 1)
	meter.ZIndex = 13
	meter.Parent = meterBack
	UiKit.skinBar(meterBack, meter, C.Mint)

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -20)
	panel.Size = UDim2.fromOffset(PANEL, PANEL)
	panel.BackgroundTransparency = 1
	panel.ZIndex = 12
	panel.Parent = overlay
	return overlay, panel, tapCatcher, meter
end

-- The net: a sunny hoop with a soft see-through middle and a little handle.
local function makeNet(panel: Instance, size: number): (Frame, UIStroke)
	local hoop = circle(panel, size, C.White, true)
	hoop.Name = "Net"
	hoop.BackgroundTransparency = 0.8
	hoop.ZIndex = 15
	UiKit.stroke(hoop, C.Sun, 6)
	local handle = Instance.new("Frame")
	handle.Name = "Handle"
	handle.AnchorPoint = Vector2.new(0.5, 0)
	-- the hoop's lower right edge (45 degrees round the circle)
	handle.Position = UDim2.fromScale(0.5 + 0.5 * 0.7071, 0.5 + 0.5 * 0.7071)
	handle.Size = UDim2.fromOffset(12, math.floor(size * 0.55))
	handle.Rotation = -45
	handle.BackgroundColor3 = C.Peach
	handle.ZIndex = 14
	handle.Parent = hoop
	UiKit.corner(handle, UDim.new(0.5, 0))
	UiKit.stroke(handle, C.White, 2)
	return hoop, hoop:FindFirstChildOfClass("UIStroke") :: UIStroke
end

-- Returns the net samples (elapsed seconds, normalised x/y) and whether the
-- minigame was cancelled. `model` is the cloud to draw (may be nil) and
-- `name` its name for the title ("Mo the Moon Cloud").
function MinigameUI.playTrack(challenge: any, model: Model?, name: string?): ({ CatchMath.Sample }, boolean)
	local token = cancelToken
	local title = if name then "Catch " .. name .. "!" else "Drag the net onto the cloud!"
	local overlay, panel, tapCatcher, meter = makeOverlay(title)
	tapCatcher.Active = false -- let drags reach the panel logic below
	-- 2026-12-17 phone playtest: "Catching the clouds on mobile is hard because
	-- it moves your entire screen". Dragging the net also dragged the camera
	-- round, so the camera holds still while the net is out.
	local camera = Workspace.CurrentCamera
	local cameraType = camera and camera.CameraType
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	local params = CatchMath.trackParams(challenge.seed, challenge.trackDifficulty)

	local field = Instance.new("Frame")
	field.Size = UDim2.fromScale(1, 1)
	field.BackgroundColor3 = C.Cream
	field.BackgroundTransparency = 0.55
	field.ZIndex = 12
	field.Parent = panel
	UiKit.corner(field, UDim.new(0, 20))
	UiKit.stroke(field, C.White, 3)

	local target = cloudPicture(panel, model, CLOUD)
	target.ZIndex = 13
	local reticleSize = math.floor(PANEL * challenge.trackHitRadius * 2)
	local net, ring = makeNet(panel, reticleSize)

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
				SoundController.play("swish")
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
	local squish = 0 -- 0 loose, 1 fully squished in the net
	local duration = challenge.trackDuration
	local last = os.clock()
	while true do
		local elapsed = Workspace:GetServerTimeNow() - challenge.startTime
		if elapsed > duration or token ~= cancelToken then
			break
		end
		local now = os.clock()
		local dt = math.min(now - last, 0.1)
		last = now
		local tx, ty = CatchMath.trackTarget(params, math.max(elapsed, 0))
		local inNet = math.sqrt((rx - tx) ^ 2 + (ry - ty) ^ 2) <= challenge.trackHitRadius
		-- the cloud wobbles as it flies and squishes while it is in the net
		squish += ((if inNet then 1 else 0) - squish) * math.min(1, dt * 12)
		target.Position = UDim2.fromScale(tx, ty)
		target.Rotation = math.sin(now * 5) * 8 * (1 - squish)
		local w = math.floor(CLOUD * (1 + 0.18 * squish))
		local h = math.floor(CLOUD * (1 - 0.16 * squish))
		target.Size = UDim2.fromOffset(w, h)
		net.Position = UDim2.fromScale(rx, ry)
		ring.Color = if inNet then C.Mint else C.Sun
		if elapsed >= nextSample and elapsed >= 0 then
			table.insert(samples, { t = elapsed, x = rx, y = ry })
			if inNet then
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
	if camera and cameraType and camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = cameraType
	end
	return samples, token ~= cancelToken
end

-- A short pop after the verdict, without blocking: on a catch the cloud spins
-- and grows under a "Caught!" banner with its name; on a miss it drifts up and
-- fades with a friendly line. Plays the matching sounds.
function MinigameUI.showResult(model: Model?, success: boolean, name: string?)
	-- no mid-screen picture (2026-12-14, HudConfig.CatchResultPop): the sounds
	-- play, the rarity reveal names a catch
	if not HudConfig.CatchResultPop then
		if success then
			SoundController.play("catch")
			task.delay(0.25, function()
				SoundController.play("giggle")
			end)
		else
			SoundController.play("miss") -- CatchController's toast says why
		end
		return
	end
	task.spawn(function()
		local gui = HudController.getGui()
		local holder = Instance.new("Frame")
		holder.Name = "CatchResult"
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = UDim2.fromScale(0.5, 0.42)
		holder.Size = UDim2.fromOffset(340, 230)
		holder.BackgroundTransparency = 1
		holder.ZIndex = 20
		holder.Parent = gui
		local picture = cloudPicture(holder, model, 150)
		picture.Position = UDim2.fromScale(0.5, 0.4)
		picture.ZIndex = 21
		local banner = Instance.new("TextLabel")
		banner.Name = "Banner"
		banner.AnchorPoint = Vector2.new(0.5, 1)
		banner.Position = UDim2.fromScale(0.5, 1)
		banner.Size = UDim2.new(1, 0, 0, 60)
		banner.BackgroundTransparency = 1
		banner.TextScaled = true
		banner.ZIndex = 22
		banner.Parent = holder
		UiKit.styleText(banner, if success then C.Sun else C.Cream)
		banner.TextStrokeTransparency = 0 -- a coloured word still needs its outline to read
		local scale = Instance.new("UIScale")
		scale.Scale = 0.3
		scale.Parent = holder

		if success then
			banner.Text = if name then "Caught " .. name .. "!" else "Caught!"
			SoundController.play("catch")
			task.delay(0.25, function()
				SoundController.play("giggle")
			end)
			local grow = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			TweenService:Create(scale, grow, { Scale = 1 }):Play()
			local spin = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			TweenService:Create(picture, spin, { Rotation = 360 }):Play()
			task.wait(1.5)
		else
			local first = if name then string.match(name, "^(%S+)") else nil
			banner.Text = (first or "The cloud") .. " wriggled free!"
			SoundController.play("miss")
			scale.Scale = 1
			local drift = TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
			TweenService:Create(picture, drift, { Position = UDim2.fromScale(0.62, -0.3), Rotation = 25 })
				:Play()
			task.wait(1.1)
		end
		local out = TweenService:Create(scale, TweenInfo.new(0.18), { Scale = 0 })
		out:Play()
		out.Completed:Wait()
		holder:Destroy()
	end)
end

return MinigameUI

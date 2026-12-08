--!strict
-- The Starry Night star trail (D30, PLAN.md section 25). Three star pads
-- (PlayService tags them "StarPad", attribute Step) are stepped on in order.
-- The next pad twinkles; a right step lights it and draws a trail of light
-- to the next; a wrong step keeps progress and pulses the pad that is
-- expected. The third step sends a cloud bunny hopping across the moon, then
-- the trail clears for another go. Everything here is on this client only:
-- each player has their own progress and sky, and nothing is saved or paid.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Play = require(Shared:WaitForChild("Play"))
local PlayConfig = require(Shared.Config:WaitForChild("PlayConfig"))
local StickerImageIds = require(Shared.Config:WaitForChild("StickerImageIds"))

local SoundController = require(script.Parent:WaitForChild("SoundController"))

local StarTrailController = {}

local player = Players.LocalPlayer
local cfg = (PlayConfig :: any).StarryNight
local LIT = Color3.fromRGB(255, 250, 200)
local DIM = Color3.fromRGB(255, 236, 150)

local pads: { [number]: BasePart } = {}
local touchConn: { [BasePart]: RBXScriptConnection } = {}
local beams: { [number]: Beam } = {}
local lastTouch: { [number]: number } = {}
local progress = 0
local total = #cfg.pads
local pulseUntil: { [number]: number } = {} -- a strong pulse after a wrong step

local function topAttachment(pad: BasePart): Attachment
	local a = pad:FindFirstChild("TrailPoint")
	if a and a:IsA("Attachment") then
		return a
	end
	local new = Instance.new("Attachment")
	new.Name = "TrailPoint"
	new.Parent = pad
	-- 1.5 studs above the pad's centre, whichever way the disc is turned
	new.WorldPosition = pad.Position + Vector3.new(0, 1.5, 0)
	return new
end

-- a ribbon of light from pad `i` to pad `i + 1`; `joined` makes it full
local function setBeam(i: number, show: boolean, joined: boolean)
	local a, b = pads[i], pads[i + 1]
	local beam = beams[i]
	if not show or not (a and b) then
		if beam then
			beam:Destroy()
			beams[i] = nil
		end
		return
	end
	if not beam or not beam.Parent then
		beam = Instance.new("Beam")
		beam.Name = "StarTrail"
		beam.Attachment0 = topAttachment(a)
		beam.Attachment1 = topAttachment(b)
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = 3
		beam.TextureSpeed = 1.5
		beam.Parent = a
		beams[i] = beam
	end
	local w = if joined then 1.4 else 0.6
	beam.Width0, beam.Width1 = w, w
	beam.Color = ColorSequence.new(LIT)
	beam.Transparency = NumberSequence.new(if joined then 0.1 else 0.45)
end

-- the pads, trail and lights as `progress` says
local function redraw()
	for step, pad in pads do
		local lit = step <= progress
		pad.Color = if lit then LIT else DIM
		local light = pad:FindFirstChild("StarGlow")
		if lit and not light then
			local l = Instance.new("PointLight")
			l.Name = "StarGlow"
			l.Color = LIT
			l.Range = 14
			l.Brightness = 2
			l.Parent = pad
		elseif not lit and light then
			light:Destroy()
		end
	end
	for i = 1, total - 1 do
		-- the trail to the next pad shows once pad i is lit; full once both are
		setBeam(i, i <= progress, i + 1 <= progress)
	end
end

-- A cloud bunny (its sticker) hops across the moon, seen by this player only.
local function bunnyHop()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local moon = Lighting:GetMoonDirection()
	if moon.Y < 0.05 then
		moon = Vector3.new(moon.X, 0.35, moon.Z).Unit -- moon below the horizon: aim up anyway
	end
	local side = moon:Cross(Vector3.yAxis)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
	local holder = Instance.new("Part")
	holder.Name = "MoonBunny"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromScale(70, 70)
	board.LightInfluence = 0
	board.AlwaysOnTop = true
	board.MaxDistance = math.huge
	board.Parent = holder
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = (StickerImageIds :: any).Bunny or ""
	image.Parent = board
	holder.Parent = Workspace
	local start = os.clock()
	local hops = 4
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local cam = Workspace.CurrentCamera
		local u = (os.clock() - start) / cfg.bunnySeconds
		if u >= 1 or not cam then
			conn:Disconnect()
			holder:Destroy()
			return
		end
		local across = (u - 0.5) * 260 -- studs, left to right past the moon
		local hop = math.abs(math.sin(u * hops * math.pi)) * 45
		local centre = cam.CFrame.Position + moon * 600
		holder.Position = centre + side * across + Vector3.yAxis * hop
	end)
end

local function step(i: number)
	local now = os.clock()
	if now - (lastTouch[i] or -math.huge) < 0.6 then
		return
	end
	lastTouch[i] = now
	local newProgress, event = Play.starStep(progress, i, total)
	progress = newProgress
	if event == "advance" then
		SoundController.playNote("catch", 1 + (i - 1) * 0.12)
		redraw()
	elseif event == "finish" then
		SoundController.play("levelUp", 0.7)
		redraw()
		bunnyHop()
		task.delay(cfg.bunnySeconds + cfg.resetSeconds, function()
			progress = 0
			redraw()
		end)
	elseif event == "wrong" then
		pulseUntil[progress + 1] = now + 1.2
		SoundController.play("tap", 0.8)
	end
end

local function watch(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local pad = instance :: BasePart
	local i = pad:GetAttribute("Step")
	if type(i) ~= "number" or touchConn[pad] then
		return
	end
	pads[i] = pad
	touchConn[pad] = pad.Touched:Connect(function(hit)
		local character = player.Character
		if character and hit:IsDescendantOf(character) then
			step(i)
		end
	end)
	redraw() -- a pad that streams back in shows this player's progress
end

local function unwatch(instance: Instance)
	local pad = instance :: BasePart
	local conn = touchConn[pad]
	if conn then
		conn:Disconnect()
		touchConn[pad] = nil
	end
	for i, p in pads do
		if p == pad then
			pads[i] = nil
			setBeam(i, false, false)
			if i > 1 then
				setBeam(i - 1, false, false)
			end
		end
	end
end

function StarTrailController.start()
	CollectionService:GetInstanceAddedSignal("StarPad"):Connect(watch)
	CollectionService:GetInstanceRemovedSignal("StarPad"):Connect(unwatch)
	for _, pad in CollectionService:GetTagged("StarPad") do
		watch(pad)
	end
	-- the pad to step on next twinkles; after a wrong step it pulses harder
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for i, pad in pads do
			if i > progress then
				local strong = (pulseUntil[i] or 0) > now
				local expected = i == progress + 1 and progress < total
				local wave = math.abs(math.sin(now * (if strong then 10 else 3)))
				pad.Transparency = if expected then 0.5 - wave * (if strong then 0.5 else 0.3) else 0.55
			else
				pad.Transparency = 0
			end
		end
	end)
end

return StarTrailController

--!strict
-- Catch celebrations (D22, PLAN.md section 17). Every catch on the server makes a
-- burst of confetti in that cloud's colours where it was caught: a big one for
-- your own catch, a small one for other players'. Your own catch also shows the
-- fluff you got floating up. Display only; the server already decided the catch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))

local Controllers = script.Parent
local CloudVisualController = require(Controllers:WaitForChild("CloudVisualController"))

local EffectsController = {}

local player = Players.LocalPlayer
local CONFETTI = "rbxasset://textures/particles/sparkles_main.dds" -- ships with every client
local CREAM = Color3.fromRGB(255, 250, 238)
local PINK = Color3.fromRGB(255, 150, 196)
local SKY = Color3.fromRGB(120, 196, 255)
local INK = Color3.fromRGB(60, 64, 90)
local OWN_BURST, OTHER_BURST = 45, 14

local function anchorAt(position: Vector3): Part
	local p = Instance.new("Part")
	p.Name = "CatchEffect"
	p.Size = Vector3.one
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CFrame = CFrame.new(position)
	p.Parent = Workspace
	return p
end

function EffectsController.burst(position: Vector3, accent: Color3, count: number)
	local holder = anchorAt(position)
	-- one emitter per colour: an emitter's colour applies to every particle it
	-- has in the air, so a single emitter could only show one colour at a time
	local colours = { accent, PINK, SKY, CREAM }
	local each = math.max(1, math.floor(count / #colours))
	for _, colour in colours do
		local emitter = EffectsController.confettiEmitter(colour)
		emitter.Parent = holder
		emitter:Emit(each)
	end
	task.delay(2, function()
		holder:Destroy()
	end)
end

function EffectsController.confettiEmitter(colour: Color3): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(colour)
	emitter.Texture = CONFETTI
	emitter.Rate = 0 -- only the Emit below
	emitter.Shape = Enum.ParticleEmitterShape.Sphere
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Speed = NumberRange.new(10, 18)
	emitter.Drag = 3
	emitter.Acceleration = Vector3.new(0, -6, 0)
	emitter.Lifetime = NumberRange.new(0.9, 1.5)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-180, 180)
	emitter.LightEmission = 0.2
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.5),
		NumberSequenceKeypoint.new(0.7, 1.1),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	return emitter
end

-- Text that floats up from a spot and fades, e.g. "+1 fluff".
function EffectsController.floatText(position: Vector3, text: string, color: Color3?)
	local holder = anchorAt(position)
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(220, 60)
	board.StudsOffset = Vector3.new(0, 2, 0)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.Parent = holder
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = color or CREAM
	label.TextStrokeColor3 = INK
	label.TextStrokeTransparency = 0.3
	label.Parent = board
	-- rise the whole time, stay solid long enough to read, then fade
	local rise = TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local fade = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.8)
	TweenService:Create(board, rise, { StudsOffset = Vector3.new(0, 7, 0) }):Play()
	TweenService:Create(label, fade, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.7, function()
		holder:Destroy()
	end)
end

-- The player's own catch: called by CatchController with the server's result.
function EffectsController.celebrateOwn(cloudId: string, fluff: number?)
	local position = CloudVisualController.positionOf(cloudId)
	if position and type(fluff) == "number" and fluff > 0 then
		EffectsController.floatText(
			position,
			string.format("+%d fluff", fluff),
			Color3.fromRGB(255, 220, 120)
		)
	end
end

-- A soft white puff where a cloud left, or a small sparkle where one arrived (D27).
local function puff(position: Vector3, count: number)
	local holder = anchorAt(position)
	local emitter = EffectsController.confettiEmitter(CREAM)
	emitter.Parent = holder
	emitter:Emit(count)
	task.delay(2, function()
		holder:Destroy()
	end)
end

function EffectsController.start()
	CloudVisualController.onLeft(function(position)
		puff(position, 18)
	end)
	CloudVisualController.onArrived(function(position, cloudType)
		local def = cloudType and CloudTypes[cloudType]
		EffectsController.burst(position, (def and def.accent) or CREAM, 10)
	end)
	local feed = Remotes.get("CatchFeed") :: RemoteEvent
	feed.OnClientEvent:Connect(function(userId: any, cloudId: any, cloudType: any, variant: any)
		if type(cloudId) ~= "string" then
			return
		end
		local position = CloudVisualController.positionOf(cloudId)
		if not position then
			return
		end
		local def = type(cloudType) == "string" and CloudTypes[cloudType] or nil
		local accent = (def and def.accent) or Color3.fromRGB(255, 205, 80)
		local count = if userId == player.UserId then OWN_BURST else OTHER_BURST
		-- Golden and Rainbow catches (D23) burst bigger, in their own colour
		local rare = type(variant) == "string" and VariantConfig.Variants[variant] or nil
		if rare then
			accent = rare.color or accent
			count = math.floor(count * 1.8)
		end
		EffectsController.burst(position, accent, count)
	end)
end

return EffectsController

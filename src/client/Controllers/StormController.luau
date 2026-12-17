--!strict
-- The Storm King on screen (D28e; was the D24 Cloud Storm): the sky dims, rain
-- falls around the camera, and a bar shows the King's HP draining with the
-- time left. Reads the server's Workspace attributes; banners come from
-- StormFeed. Display only.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))
local MinigameUI = require(Controllers:WaitForChild("MinigameUI"))
local SoundController = require(Controllers:WaitForChild("SoundController"))

local StormController = {}

local CREAM = Color3.fromRGB(255, 250, 238)
local INK = Color3.fromRGB(60, 64, 90)
local STORM = Color3.fromRGB(120, 140, 200)
local TRACK = Color3.fromRGB(225, 228, 240)
local SUN = Color3.fromRGB(255, 196, 70)
local SHIFT = TweenInfo.new(2.5, Enum.EasingStyle.Sine)

local bar: Frame
local fill: Frame
local label: TextLabel
local rain: Part
local saved: { [Instance]: { [string]: any } } = {}

local function round(inst: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = inst
end

-- W2 (Emile approved 2026-12-17): lightning circles. A red ring on the
-- ground for the warning, then a white flash where it strikes.
local function disc(at: Vector3, radius: number, color: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = "StormMark"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(0.3, radius * 2, radius * 2)
	p.CFrame = CFrame.new(at + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90))
	p.Color = color
	p.Transparency = transparency
	p.Parent = Workspace
	return p
end

local function ground(at: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local character = Players.LocalPlayer.Character
	params.FilterDescendantsInstances = if character then { character } else {}
	local hit = Workspace:Raycast(at + Vector3.new(0, 40, 0), Vector3.new(0, -120, 0), params)
	return if hit then hit.Position else at
end

local function warnSpots(payload: any)
	if type(payload) ~= "table" or type(payload.spots) ~= "table" then
		return
	end
	local radius = tonumber(payload.radius) or 7
	local seconds = tonumber(payload.warn) or 1.3
	for _, spot in payload.spots do
		if typeof(spot) == "Vector3" then
			local mark = disc(ground(spot), radius, Color3.fromRGB(255, 90, 110), 0.45)
			TweenService:Create(mark, TweenInfo.new(seconds), { Transparency = 0.15 }):Play()
			task.delay(seconds, function()
				mark:Destroy()
			end)
		end
	end
end

local function strikeSpots(payload: any)
	if type(payload) ~= "table" or type(payload.spots) ~= "table" then
		return
	end
	local radius = tonumber(payload.radius) or 7
	for _, spot in payload.spots do
		if typeof(spot) == "Vector3" then
			local at = ground(spot)
			local flash = disc(at, radius, Color3.new(1, 1, 1), 0.1)
			local bolt = Instance.new("Part")
			bolt.Name = "StormBolt"
			bolt.Anchored = true
			bolt.CanCollide = false
			bolt.CanQuery = false
			bolt.CanTouch = false
			bolt.CastShadow = false
			bolt.Material = Enum.Material.Neon
			bolt.Color = Color3.fromRGB(255, 250, 200)
			bolt.Size = Vector3.new(1.2, 40, 1.2)
			bolt.CFrame = CFrame.new(at + Vector3.new(0, 20, 0))
			bolt.Parent = Workspace
			for _, part in { flash, bolt } do
				TweenService:Create(part, TweenInfo.new(0.35), { Transparency = 1 }):Play()
				task.delay(0.4, function()
					part:Destroy()
				end)
			end
		end
	end
	SoundController.play("poof")
end

-- Feet stuck and the catch in progress ends, for `seconds`.
local function stun(seconds: number)
	MinigameUI.cancel()
	HudController.showFeedback("⚡ Zapped! Dodge the red circles.", STORM, 2)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local speed, jump, height = humanoid.WalkSpeed, humanoid.JumpPower, humanoid.JumpHeight
	humanoid.WalkSpeed, humanoid.JumpPower, humanoid.JumpHeight = 0, 0, 0
	task.delay(seconds, function()
		if humanoid.Parent and humanoid.WalkSpeed == 0 then
			humanoid.WalkSpeed, humanoid.JumpPower, humanoid.JumpHeight = speed, jump, height
		end
	end)
end

local function build()
	local gui = HudController.getGui()
	bar = Instance.new("Frame")
	bar.Name = "StormBar"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0.16, 50) -- under the banner line, so banners stay readable
	bar.Size = UDim2.fromOffset(300, 30)
	bar.BackgroundColor3 = TRACK
	bar.Visible = false
	bar.Parent = gui
	round(bar, 15)
	fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	UiKit.skinBar(bar, fill, STORM)
	fill.Parent = bar
	round(fill, 15)
	UiKit.skinBar(bar, fill, STORM) -- shiny bar with a white outline (D27 S2b)
	UiKit.stroke(bar, UiKit.Colors.White, 3)
	label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = INK
	label.ZIndex = 2
	label.Parent = bar
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = label

	-- rain: a wide invisible sheet above the camera that drops streaks
	rain = Instance.new("Part")
	rain.Name = "StormRain"
	rain.Anchored = true
	rain.CanCollide = false
	rain.CanQuery = false
	rain.CanTouch = false
	rain.Transparency = 1
	rain.Size = Vector3.new(70, 1, 70)
	local drops = Instance.new("ParticleEmitter")
	drops.Name = "Drops"
	drops.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	drops.Color = ColorSequence.new(Color3.fromRGB(170, 190, 230))
	drops.LightEmission = 0.3
	drops.Orientation = Enum.ParticleOrientation.VelocityParallel
	drops.EmissionDirection = Enum.NormalId.Bottom
	drops.Speed = NumberRange.new(70, 85)
	drops.Lifetime = NumberRange.new(0.6, 0.8)
	drops.Size = NumberSequence.new(0.6)
	drops.Squash = NumberSequence.new(2.5) -- positive squash = tall and thin, so streaks
	drops.Transparency = NumberSequence.new(0.1)
	drops.Rate = 0
	drops.Parent = rain
	rain.Parent = Workspace
end

-- dims the existing D22 lighting for a storm, or puts it back
local function setMood(stormy: boolean)
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local targets: { [Instance]: { [string]: any } } = {}
	if cc then
		targets[cc] = {
			TintColor = Color3.fromRGB(205, 212, 235),
			Brightness = -0.06,
			Saturation = -0.25,
		}
	end
	if atmosphere then
		targets[atmosphere] = { Density = math.min(1, atmosphere.Density + 0.18) }
	end
	targets[Lighting] = { Brightness = Lighting.Brightness * 0.7 }
	for inst, props in targets do
		if stormy then
			if not saved[inst] then
				local before = {}
				for key in props do
					before[key] = (inst :: any)[key]
				end
				saved[inst] = before
			end
			TweenService:Create(inst, SHIFT, props):Play()
		elseif saved[inst] then
			TweenService:Create(inst, SHIFT, saved[inst]):Play()
		end
	end
	if not stormy then
		saved = {}
	end
	local drops = rain:FindFirstChild("Drops") :: ParticleEmitter
	drops.Rate = if stormy then 800 else 0
end

local function burstOnMe(color: Color3)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		EffectsController.burst(root.Position + Vector3.new(0, 2, 0), color, 50)
	end
end

local function refresh()
	local active = Workspace:GetAttribute("StormActive") == true
	bar.Visible = active
	if not active then
		return
	end
	local goal = math.max(1, tonumber(Workspace:GetAttribute("StormGoal")) or 1)
	local progress = math.clamp(tonumber(Workspace:GetAttribute("StormProgress")) or 0, 0, goal)
	local endsAt = tonumber(Workspace:GetAttribute("StormEndsAt")) or 0
	local left = math.floor(math.max(0, endsAt - Workspace:GetServerTimeNow()))
	local hp = goal - math.floor(progress)
	if Workspace:GetAttribute("StormCleared") == true then
		fill.Size = UDim2.fromScale(1, 1)
		label.Text = "Storm King driven off!"
		UiKit.skinBar(bar, fill, SUN)
	else
		fill.Size = UDim2.fromScale(hp / goal, 1)
		label.Text = string.format("Storm King  ⚡ %d/%d  ·  %d:%02d", hp, goal, left // 60, left % 60)
		UiKit.skinBar(bar, fill, STORM)
	end
end

function StormController.start()
	build()
	local wasActive = false
	local function onActive()
		local active = Workspace:GetAttribute("StormActive") == true
		if active ~= wasActive then
			wasActive = active
			setMood(active)
		end
		refresh()
	end
	Workspace:GetAttributeChangedSignal("StormActive"):Connect(onActive)
	onActive() -- a storm may already be on when we join
	local stormFeed = Remotes.get("StormFeed") :: RemoteEvent
	stormFeed.OnClientEvent:Connect(function(kind: any, payload: any)
		if kind == "start" then
			HudController.showFeedback(
				"The Storm King is over the plaza! Catch its storm clouds and dodge the lightning!",
				STORM,
				5
			)
		elseif kind == "cleared" then
			local p = if type(payload) == "table" then payload else {}
			local text = string.format(
				"You drove off the Storm King! +%d %s +%d %s",
				tonumber(p.sunbeams) or 0,
				UiKit.Icons.Sunbeams,
				tonumber(p.fluff) or 0,
				UiKit.Icons.Fluff
			)
			if p.prize then
				text ..= "  You won the Storm Aura!"
			end
			HudController.showFeedback(text, SUN, 5)
			burstOnMe(SUN)
		elseif kind == "watched" then
			HudController.showFeedback(
				"The Storm King was driven off! Hit it next time for a reward.",
				SUN,
				4
			)
		elseif kind == "ended" then
			HudController.showFeedback("The Storm King won this time. Next time!", CREAM, 3)
		elseif kind == "blown" then
			local n = tonumber(payload) or 0
			HudController.showFeedback(
				string.format(
					"The storm blew away %d storm cloud%s you caught.",
					n,
					if n == 1 then "" else "s"
				),
				CREAM,
				4
			)
		elseif kind == "warn" then
			warnSpots(payload)
		elseif kind == "strike" then
			strikeSpots(payload)
		elseif kind == "stunned" then
			stun(tonumber(payload) or 1.5)
		end
	end)

	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if wasActive and camera then
			rain.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 30, 0))
		end
		acc += dt
		if acc >= 0.25 then -- the bar text needs only a few updates a second
			acc = 0
			refresh()
		end
	end)
end

return StormController

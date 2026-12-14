--!strict
-- Animates server-created clouds locally from their seed (CloudPath), hides
-- clouds this player just caught, and shows the latest catch following them.
-- D22: clouds also bob gently and give off a few sparkles in their own colour.
-- D23: Golden and Rainbow clouds glow (a Highlight), sparkle more, and a
-- Rainbow cloud gets a tall light pillar and a call-out to every player.
-- D25: only clouds in the player's current world are animated.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloudPath = require(Shared:WaitForChild("CloudPath"))
local CatchConfig = require(Shared.Config:WaitForChild("CatchConfig"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))

local HudController = require(script.Parent:WaitForChild("HudController"))

local CloudVisualController = {}

type Tracked = {
	model: Model,
	params: CloudPath.PathParams,
	home: Vector3,
	spawnTime: number,
	hiddenUntil: number,
	variant: string?,
	glow: Highlight?,
	pillar: Part?,
	-- D27 S4 living clouds: eyes that blink, which way the face points, and how
	-- much the cloud is paying attention to the player (0 to 1)
	eyes: { SpecialMesh },
	faceAngle: number?,
	nextBlink: number,
	look: number,
	phase: number,
}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds" -- ships with every client
local BOB = 0.5 -- studs; display only, the catch range uses positionOf
local ANIMATE_RANGE = CatchConfig.Roaming.animateRange
local LOOK_RANGE = 30 -- studs: a cloud this close turns to look at the player (D27 S4)
local BLINK_TIME = 0.12 -- seconds the eyes stay shut
local PILLAR_HEIGHT = 160
local CREAM = Color3.fromRGB(255, 250, 238)

local tracked: { [string]: Tracked } = {}
-- D27: clouds move, so effects listen for a cloud leaving and arriving nearby
local leftListeners: { (Vector3, string?) -> () } = {}
local arrivedListeners: { (Vector3, string?) -> () } = {}
local NEARBY = 150 -- studs; further away a removal may just be streaming, so no puff
local follower: Model? = nil
local player = Players.LocalPlayer

local function setVisible(model: Model, visible: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if visible then 0 else 1
		elseif d:IsA("PointLight") or d:IsA("ParticleEmitter") or d:IsA("Highlight") then
			d.Enabled = visible
		end
	end
end

-- a few slow sparkles around the cloud, in its accent colour
local function addSparkles(model: Model)
	local body = model.PrimaryPart
	if not body or body:FindFirstChild("CloudSparkles") then
		return
	end
	local cloudType = model:GetAttribute("CloudType")
	local def = if type(cloudType) == "string" then CloudTypes[cloudType] else nil
	local accent = (def and def.accent) or Color3.fromRGB(255, 205, 80)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "CloudSparkles"
	emitter.Texture = SPARKLE
	emitter.Shape = Enum.ParticleEmitterShape.Sphere
	emitter.Rate = 3
	emitter.Lifetime = NumberRange.new(1.2, 2)
	emitter.Speed = NumberRange.new(0.5, 1.5)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Color = ColorSequence.new(accent, Color3.fromRGB(255, 250, 238))
	emitter.Parent = body
end

local function sparklesOf(model: Model): ParticleEmitter?
	local body = model.PrimaryPart
	local emitter = body and body:FindFirstChild("CloudSparkles")
	return if emitter and emitter:IsA("ParticleEmitter") then emitter else nil
end

-- Shows the cloud's Golden or Rainbow look, or takes it away (D23).
local function applyVariant(t: Tracked)
	local raw = t.model:GetAttribute("Variant")
	local variant = if type(raw) == "string" and VariantConfig.Variants[raw] then raw else nil
	if variant == t.variant then
		return
	end
	t.variant = variant
	if t.glow then
		t.glow:Destroy()
		t.glow = nil
	end
	if t.pillar then
		t.pillar:Destroy()
		t.pillar = nil
	end
	local sparkles = sparklesOf(t.model)
	local cloudType = t.model:GetAttribute("CloudType")
	local def = if type(cloudType) == "string" then CloudTypes[cloudType] else nil
	local accent = (def and def.accent) or Color3.fromRGB(255, 205, 80)
	if not variant then
		if sparkles then
			sparkles.Rate = 3
			sparkles.Color = ColorSequence.new(accent, CREAM)
		end
		return
	end
	local rare = VariantConfig.Variants[variant]
	local colour = rare.color or accent
	-- parented to the model (no Adornee), so the follower copy glows too
	local glow = Instance.new("Highlight")
	glow.Name = "VariantGlow"
	glow.FillColor = colour
	glow.FillTransparency = 0.55
	glow.OutlineColor = colour
	glow.OutlineTransparency = 0.15
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Enabled = Workspace:GetServerTimeNow() >= t.hiddenUntil
	glow.Parent = t.model
	t.glow = glow
	if sparkles then
		sparkles.Rate = 14
		sparkles.Color = ColorSequence.new(colour, CREAM)
	end
	if variant == "Rainbow" then
		local pillar = Instance.new("Part")
		pillar.Name = "RainbowPillar"
		pillar.Shape = Enum.PartType.Cylinder
		pillar.Size = Vector3.new(PILLAR_HEIGHT, 3, 3)
		pillar.Material = Enum.Material.Neon
		pillar.Color = colour
		pillar.Transparency = 0.6
		pillar.Anchored = true
		pillar.CanCollide = false
		pillar.CanQuery = false
		pillar.CanTouch = false
		pillar.CastShadow = false
		pillar.Parent = Workspace
		t.pillar = pillar
		HudController.showFeedback("A Rainbow Cloud appeared! Look for the light!", colour, 4)
	end
end

local function track(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local id = model:GetAttribute("CloudId")
	local seed = model:GetAttribute("Seed")
	local home = model:GetAttribute("Home")
	local spawnTime = model:GetAttribute("SpawnTime")
	local radius = model:GetAttribute("DriftRadius")
	local speed = model:GetAttribute("DriftSpeed")
	if
		type(id) ~= "string"
		or type(seed) ~= "number"
		or typeof(home) ~= "Vector3"
		or type(spawnTime) ~= "number"
		or type(radius) ~= "number"
		or type(speed) ~= "number"
	then
		return
	end
	-- the face points from the pivot toward the eyes (D27 S4); clouds without
	-- Eye parts (Sunny is one mesh) still turn and bob but never blink
	local eyes = {}
	local eyeSum = Vector3.zero
	local pivot = model:GetPivot()
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Eye" then
			-- eyes are Ball parts, which keep a round Size: a sphere mesh can squash
			local mesh = d:FindFirstChildOfClass("SpecialMesh")
			if not mesh then
				local made = Instance.new("SpecialMesh")
				made.MeshType = Enum.MeshType.Sphere
				made.Parent = d
				mesh = made
			end
			table.insert(eyes, mesh :: SpecialMesh)
			eyeSum += pivot:PointToObjectSpace(d.Position)
		end
	end
	local faceAngle = nil
	if #eyes > 0 and Vector2.new(eyeSum.X, eyeSum.Z).Magnitude > 0.01 then
		faceAngle = math.atan2(eyeSum.X, eyeSum.Z)
	end
	tracked[id] = {
		model = model,
		params = CloudPath.params(seed, radius, speed),
		home = home :: Vector3,
		spawnTime = spawnTime,
		hiddenUntil = 0,
		eyes = eyes,
		faceAngle = faceAngle,
		nextBlink = os.clock() + 1 + math.random() * 4,
		look = 0,
		phase = math.random() * math.pi * 2,
	}
	local t = tracked[id]
	addSparkles(model)
	applyVariant(t)
	-- a cloud that just appeared nearby (a move, D27) gets a little sparkle
	if Workspace:GetServerTimeNow() - spawnTime < 3 then
		local here = CloudVisualController.positionOf(id)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if here and root and root:IsA("BasePart") and (here - root.Position).Magnitude < NEARBY then
			local cloudType = model:GetAttribute("CloudType")
			for _, listener in arrivedListeners do
				task.spawn(listener, here, if type(cloudType) == "string" then cloudType else nil)
			end
		end
	end
	model:GetAttributeChangedSignal("Variant"):Connect(function()
		if tracked[id] == t then
			applyVariant(t)
		end
	end)
end

function CloudVisualController.positionOf(id: string): Vector3?
	local t = tracked[id]
	if not t then
		return nil
	end
	local elapsed = Workspace:GetServerTimeNow() - t.spawnTime
	local x, y, z = CloudPath.position(t.params, t.home.X, t.home.Y, t.home.Z, elapsed)
	return Vector3.new(x, y, z)
end

function CloudVisualController.isVisible(id: string): boolean
	local t = tracked[id]
	return t ~= nil and Workspace:GetServerTimeNow() >= t.hiddenUntil
end

function CloudVisualController.ids(): { string }
	local list = {}
	for id in tracked do
		table.insert(list, id)
	end
	return list
end

-- The cloud's model on this client, if it is tracked.
function CloudVisualController.modelOf(id: string): Model?
	local t = tracked[id]
	return if t then t.model else nil
end

-- Which cloud (if any) does this part belong to?
function CloudVisualController.idFromPart(part: Instance): string?
	local model = part:FindFirstAncestorOfClass("Model")
	local id = model and model:GetAttribute("CloudId")
	return if type(id) == "string" then id else nil
end

-- Called after a successful catch: hide the roaming cloud for this player and
-- show a small copy following their character ("bring it home").
function CloudVisualController.onCaught(id: string, hideSeconds: number)
	local t = tracked[id]
	if not t then
		return
	end
	t.hiddenUntil = Workspace:GetServerTimeNow() + hideSeconds
	setVisible(t.model, false)
	if follower then
		follower:Destroy()
	end
	local copy = t.model:Clone()
	copy.Name = "FollowerCloud"
	for attr in copy:GetAttributes() do
		copy:SetAttribute(attr, nil)
	end
	copy:ScaleTo(0.5)
	setVisible(copy, true)
	copy.Parent = Workspace
	follower = copy
end

-- Calls `listener(position, cloudType)` when a visible cloud near the player
-- poofs away (it moved, D27).
function CloudVisualController.onLeft(listener: (Vector3, string?) -> ())
	table.insert(leftListeners, listener)
end

-- Calls `listener(position, cloudType)` when a cloud appears near the player.
function CloudVisualController.onArrived(listener: (Vector3, string?) -> ())
	table.insert(arrivedListeners, listener)
end

function CloudVisualController.start()
	local folder = Workspace:WaitForChild("Clouds")
	folder.ChildAdded:Connect(track)
	for _, child in folder:GetChildren() do
		track(child)
	end
	folder.ChildRemoved:Connect(function(child)
		local id = child:GetAttribute("CloudId")
		local t = if type(id) == "string" then tracked[id] else nil
		-- a visible cloud leaving close by moved (D27): puff where it was
		if t and type(id) == "string" and CloudVisualController.isVisible(id) then
			local here = CloudVisualController.positionOf(id)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if here and root and root:IsA("BasePart") and (here - root.Position).Magnitude < NEARBY then
				local cloudType = child:GetAttribute("CloudType")
				for _, listener in leftListeners do
					task.spawn(listener, here, if type(cloudType) == "string" then cloudType else nil)
				end
			end
		end
		if t and t.pillar then
			t.pillar:Destroy()
		end
		if type(id) == "string" then
			tracked[id] = nil
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local serverNow = Workspace:GetServerTimeNow()
		local clock = os.clock()
		local rootPart = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local playerPos = if rootPart and rootPart:IsA("BasePart") then rootPart.Position else nil
		local here = player:GetAttribute("World") or "Meadow"
		for id, t in tracked do
			if t.hiddenUntil > 0 and serverNow >= t.hiddenUntil then
				t.hiddenUntil = 0
				setVisible(t.model, true)
			end
			-- phones animate only the clouds in the player's own world (D25)
			if (t.model:GetAttribute("World") or "Meadow") ~= here then
				continue
			end
			local pos = CloudVisualController.positionOf(id)
			-- far clouds hold still (2026-12-14): more clouds, same frame cost
			if pos and playerPos and (playerPos - pos).Magnitude > ANIMATE_RANGE then
				continue
			end
			if pos then
				-- living clouds (D27 S4): close by, a cloud turns to look at the
				-- player and bobs faster, as if excited; it blinks now and then
				local near = playerPos ~= nil and (playerPos - pos).Magnitude < LOOK_RANGE
				t.look += ((if near then 1 else 0) - t.look) * math.min(1, dt * 3)
				t.phase += dt * (1.6 + 2.4 * t.look)
				local bob = Vector3.yAxis * math.sin(t.phase) * BOB * (1 + 0.6 * t.look)
				local yaw = math.sin(serverNow * 0.3 + t.params.px) * 0.4
				local face = t.faceAngle
				if face and playerPos and t.look > 0.01 then
					local to = playerPos - pos
					local want = math.atan2(to.X, to.Z) - face
					local diff = (want - yaw + math.pi) % (2 * math.pi) - math.pi
					yaw += diff * t.look
				end
				t.model:PivotTo(CFrame.new(pos + bob) * CFrame.Angles(0, yaw, 0))
				if #t.eyes > 0 and clock >= t.nextBlink then
					local shut = clock - t.nextBlink < BLINK_TIME
					for _, mesh in t.eyes do
						mesh.Scale = if shut then Vector3.new(1, 0.15, 1) else Vector3.one
					end
					if not shut then
						t.nextBlink = clock + 2 + math.random() * 4
					end
				end
				-- Rainbow (D23): colours cycle slowly; the pillar stands on the cloud
				-- and hides while this player can't catch it again
				if t.variant == "Rainbow" then
					local colour = Color3.fromHSV((serverNow * 0.2) % 1, 0.5, 1)
					if t.glow then
						t.glow.FillColor = colour
						t.glow.OutlineColor = colour
					end
					local pillar = t.pillar
					if pillar then
						pillar.Color = colour
						pillar.Transparency = if t.hiddenUntil > 0 then 1 else 0.6
						pillar.CFrame = CFrame.new(pos + Vector3.yAxis * (PILLAR_HEIGHT / 2 + 3))
							* CFrame.Angles(0, 0, math.rad(90))
					end
				end
			end
		end
		-- follower floats behind and above the character
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if follower and root then
			local goal = root.CFrame * CFrame.new(2.5, 3 + math.sin(serverNow * 2) * 0.4, 4)
			local current = follower:GetPivot()
			follower:PivotTo(current:Lerp(goal, math.clamp(dt * 6, 0, 1)))
		end
	end)
end

return CloudVisualController

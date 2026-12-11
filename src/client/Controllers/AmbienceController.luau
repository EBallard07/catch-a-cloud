--!strict
-- The D22 look around the islands (PLAN.md section 17): a soft cloud sea below
-- them, small far islands that bob, built-in sky clouds overhead and slow
-- sparkles over the shared island. Client only. Nothing here collides, can be
-- tapped or touches gameplay, so a player who falls drops through the cloud sea
-- before the fade home. Lighting itself lives in default.project.json.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SkyLayout = require(Shared:WaitForChild("SkyLayout"))

local AmbienceController = {}

local CREAM = Color3.fromRGB(255, 251, 246)
local SHADE = Color3.fromRGB(236, 232, 248) -- soft lavender for lower puffs
local GRASS = Color3.fromRGB(150, 222, 140)
local GRASS_LIP = Color3.fromRGB(112, 200, 118)
local ROCK = Color3.fromRGB(184, 158, 146)
local TRUNK = Color3.fromRGB(150, 104, 74)
local LEAVES = {
	Color3.fromRGB(112, 205, 122),
	Color3.fromRGB(146, 218, 112),
	Color3.fromRGB(255, 192, 214), -- blossom
	Color3.fromRGB(120, 210, 160),
}
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds" -- ships with every client

local SEA_SEED, FAR_SEED = 2201, 2202
local SEA_TURN = math.rad(0.5) -- the sea turns this much per second
local BOB_HEIGHT = 1.5 -- far islands rise and fall this many studs
local STEP = 1 / 30 -- motion updates per second, kept low for phones

-- `pivot`: the sea turns about this point (D36: each home has its own sea)
type Mover = { part: BasePart, base: CFrame, sea: boolean, phase: number, pivot: Vector3 }

local movers: { Mover } = {}
local root: Folder

local function makePart(
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	parent: Instance
): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

local SEA_CULL = 900 -- studs: a sea this far from the camera stops moving (D36, phones)

local function addMover(p: BasePart, sea: boolean, phase: number, pivot: Vector3?)
	table.insert(
		movers,
		{ part = p, base = p.CFrame, sea = sea, phase = phase, pivot = pivot or Vector3.zero }
	)
end

-- one puffy cloud: a big centre ball with smaller ones beside and behind it
local function cloudCluster(
	centre: Vector3,
	angle: number,
	size: number,
	variant: number,
	parent: Instance,
	pivot: Vector3
)
	local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
	local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local puffs = {
		{ centre, size, CREAM },
		{ centre + tangent * size * 0.55 - Vector3.yAxis * size * 0.15, size * 0.72, SHADE },
		{ centre - tangent * size * 0.55 - Vector3.yAxis * size * 0.12, size * 0.68, SHADE },
		{ centre + outward * size * 0.4 + Vector3.yAxis * size * 0.1, size * 0.6, CREAM },
	}
	-- variant 1 clouds are smaller: three puffs
	for i, puff in puffs do
		if not (variant == 1 and i == 4) then
			local s = puff[2] :: number
			addMover(
				makePart(
					Enum.PartType.Ball,
					Vector3.one * s,
					CFrame.new(puff[1] :: Vector3),
					puff[3] :: Color3,
					parent
				),
				true,
				0,
				pivot
			)
		end
	end
end

local function buildSea(centre: Vector3, name: string?)
	local sea = Instance.new("Folder")
	sea.Name = name or "CloudSea"
	sea.Parent = root
	-- close ring sits right under the island edges, far ring runs into the haze
	for _, item in SkyLayout.ring(SEA_SEED, 20, 60, 150, 2, 10) do
		local pos = centre + Vector3.new(item.x, item.y - centre.Y, item.z)
		cloudCluster(pos, item.angle, 28 * item.scale, item.variant, sea, centre)
	end
	for _, item in SkyLayout.ring(SEA_SEED + 1, 34, 150, 430, -6, 12) do
		local pos = centre + Vector3.new(item.x, item.y - centre.Y, item.z)
		cloudCluster(pos, item.angle, 46 * item.scale, item.variant, sea, centre)
	end
end

-- a small island in the same shape as the real ones: grass, lip, rock, keel, a tree or two
local function farIsland(pos: Vector3, scale: number, variant: number, parent: Instance, phase: number)
	local model = Instance.new("Model")
	model.Name = "FarIsland"
	local flat = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis is X; stand it up
	local r = 14 * scale
	local parts = {
		makePart(Enum.PartType.Cylinder, Vector3.new(2, r * 2, r * 2), CFrame.new(pos) * flat, GRASS, model),
		makePart(
			Enum.PartType.Cylinder,
			Vector3.new(1.5, r * 2 + 1.2, r * 2 + 1.2),
			CFrame.new(pos - Vector3.yAxis * 0.9) * flat,
			GRASS_LIP,
			model
		),
		makePart(
			Enum.PartType.Cylinder,
			Vector3.new(5 * scale, r * 1.7, r * 1.7),
			CFrame.new(pos - Vector3.yAxis * 4 * scale) * flat,
			ROCK,
			model
		),
		makePart(
			Enum.PartType.Ball,
			Vector3.one * r * 0.9,
			CFrame.new(pos - Vector3.yAxis * 8 * scale),
			ROCK,
			model
		),
	}
	local trees = if variant >= 3 then 2 else 1
	for t = 1, trees do
		local offset = Vector3.new((t - 1.5) * r * 0.8 * (trees - 1), 0, (t - 1) * r * 0.3)
		local base = pos + offset + Vector3.yAxis
		local h = 5 * scale
		table.insert(
			parts,
			makePart(
				Enum.PartType.Cylinder,
				Vector3.new(h, 1.2 * scale, 1.2 * scale),
				CFrame.new(base + Vector3.yAxis * h / 2) * flat,
				TRUNK,
				model
			)
		)
		table.insert(
			parts,
			makePart(
				Enum.PartType.Ball,
				Vector3.one * 5.5 * scale,
				CFrame.new(base + Vector3.yAxis * (h + 1.5 * scale)),
				LEAVES[variant],
				model
			)
		)
	end
	model.Parent = parent
	for _, p in parts do
		addMover(p, false, phase)
	end
end

local function buildFarIslands(centre: Vector3)
	local far = Instance.new("Folder")
	far.Name = "FarIslands"
	far.Parent = root
	for i, item in SkyLayout.ring(FAR_SEED, 7, 230, 340, 25, 95) do
		local pos = Vector3.new(centre.X + item.x, item.y, centre.Z + item.z)
		farIsland(pos, item.scale, item.variant, far, i * 1.7)
	end
end

local function buildSkyClouds()
	local terrain = Workspace.Terrain
	local clouds = terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.55
	clouds.Density = 0.45
	clouds.Color = Color3.fromRGB(255, 252, 248)
	clouds.Parent = terrain
end

local function buildSparkles(centre: Vector3)
	local box = makePart(
		Enum.PartType.Block,
		Vector3.new(120, 14, 120),
		CFrame.new(centre + Vector3.new(0, 9, 0)),
		CREAM,
		root
	)
	box.Name = "SparkleField"
	box.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SPARKLE
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.Rate = 10
	emitter.Lifetime = NumberRange.new(3, 5)
	emitter.Speed = NumberRange.new(0.6, 1.4)
	emitter.SpreadAngle = Vector2.new(30, 30)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.4),
		NumberSequenceKeypoint.new(0.8, 0.4),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.15),
		NumberSequenceKeypoint.new(0.75, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 236, 150), Color3.fromRGB(255, 196, 222))
	emitter.Parent = box
end

local function update(now: number)
	local parts = table.create(#movers)
	local frames = table.create(#movers)
	local turn = CFrame.Angles(0, now * SEA_TURN, 0)
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for _, m in movers do
		if m.sea then
			local flat = (eye - m.pivot) * Vector3.new(1, 0, 1)
			if flat.Magnitude <= SEA_CULL then
				local about = Vector3.new(m.pivot.X, 0, m.pivot.Z)
				table.insert(parts, m.part)
				table.insert(frames, CFrame.new(about) * turn * CFrame.new(-about) * m.base)
			end
		else
			table.insert(parts, m.part)
			table.insert(frames, m.base + Vector3.yAxis * math.sin(now * 0.4 + m.phase) * BOB_HEIGHT)
		end
	end
	Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function AmbienceController.init()
	root = Instance.new("Folder")
	root.Name = "Ambience"
	local world = Workspace:FindFirstChild("World")
	local island = world and world:FindFirstChild("Shared")
	local centre = if island and island:IsA("Model")
		then island:GetPivot().Position
		else Vector3.new(0, 50, 0)
	buildSea(centre)
	buildFarIslands(centre)
	buildSparkles(centre)
	buildSkyClouds()
	root.Parent = Workspace
end

-- D36: your home stands far from the plaza, so it gets its own cloud sea
local function watchOwnHome()
	local world = Workspace:WaitForChild("World")
	local homes = world:WaitForChild("Homes")
	local me = Players.LocalPlayer
	local built = false
	local function consider(home: Instance)
		if built or not home:IsA("Model") then
			return
		end
		local function check()
			if not built and home:GetAttribute("OwnerUserId") == me.UserId and home.Parent then
				built = true
				buildSea(home:GetPivot().Position, "HomeSea")
			end
		end
		home:GetAttributeChangedSignal("OwnerUserId"):Connect(check)
		check()
	end
	homes.ChildAdded:Connect(consider)
	for _, home in homes:GetChildren() do
		consider(home)
	end
end

function AmbienceController.start()
	task.spawn(watchOwnHome)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= STEP then
			waited = 0
			update(Workspace:GetServerTimeNow())
		end
	end)
end

return AmbienceController

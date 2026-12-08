--!strict
-- Each Sky World's own air (D26, PLAN.md section 21): a cloud sea in the
-- world's colour below its islands and one light effect (sparkles, fireflies,
-- mist, snow or bubbles). Client only and only for the world the player is
-- in: it is built on arrival and removed on leaving, so a phone never draws
-- two worlds' ambience. Nothing here collides, can be touched or is queried.
-- The world's centre comes from its slot in WorldConfig, so this needs no
-- streamed parts. The hub keeps its own sea (AmbienceController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SkyLayout = require(Shared:WaitForChild("SkyLayout"))
local Worlds = require(Shared:WaitForChild("Worlds"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local WorldAmbienceController = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds" -- ships with every client
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local STEP = 1 / 30 -- bubble updates per second, kept low for phones
local BUBBLES = 14

local layout = WorldConfig :: any
local root: Folder? = nil
local bubbleConn: RBXScriptConnection? = nil

local function part(shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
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

-- three or four soft balls, like the hub's sea clusters
local function cluster(centre: Vector3, angle: number, size: number, color: Color3, parent: Instance)
	local shade = color:Lerp(Color3.new(0.85, 0.85, 0.95), 0.25)
	local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
	part(Enum.PartType.Ball, Vector3.one * size, CFrame.new(centre), color, parent)
	part(
		Enum.PartType.Ball,
		Vector3.one * size * 0.7,
		CFrame.new(centre + tangent * size * 0.55),
		shade,
		parent
	)
	part(
		Enum.PartType.Ball,
		Vector3.one * size * 0.66,
		CFrame.new(centre - tangent * size * 0.55),
		shade,
		parent
	)
end

local function sea(centre: Vector3, color: Color3, seed: number, parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Sea"
	for _, item in SkyLayout.ring(seed, 20, 110, 290, -48, -38) do
		cluster(centre + Vector3.new(item.x, item.y, item.z), item.angle, 30 * item.scale, color, folder)
	end
	for _, item in SkyLayout.ring(seed + 1, 26, 290, 520, -58, -36) do
		cluster(centre + Vector3.new(item.x, item.y, item.z), item.angle, 48 * item.scale, color, folder)
	end
	folder.Parent = parent
end

-- an invisible sheet the particles come from
local function emitterSheet(centre: Vector3, height: number, parent: Instance): Part
	local sheet = part(
		Enum.PartType.Block,
		Vector3.new(220, 1, 220),
		CFrame.new(centre + Vector3.new(0, height, 0)),
		Color3.new(1, 1, 1),
		parent
	)
	sheet.Transparency = 1
	return sheet
end

local function emitter(sheet: Part, props: { [string]: any })
	local e = Instance.new("ParticleEmitter")
	e.LightEmission = 0.5
	e.LockedToPart = false
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = sheet
end

local function bubbles(centre: Vector3, parent: Instance)
	local rng = Random.new(2611)
	local list = {}
	for _ = 1, BUBBLES do
		local d = rng:NextNumber(1.2, 3)
		local b = part(
			Enum.PartType.Ball,
			Vector3.one * d,
			CFrame.new(centre),
			Color3.fromRGB(210, 245, 255),
			parent
		)
		b.Material = Enum.Material.Glass
		b.Transparency = 0.45
		table.insert(list, {
			part = b,
			x = rng:NextNumber(-100, 100),
			z = rng:NextNumber(-100, 100),
			y = rng:NextNumber(0, 40),
			speed = rng:NextNumber(2, 4.5),
			phase = rng:NextNumber(0, math.pi * 2),
		})
	end
	local acc = 0
	bubbleConn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < STEP then
			return
		end
		local step = acc
		acc = 0
		local t = os.clock()
		for _, b in list do
			b.y += b.speed * step
			if b.y > 45 then
				b.y = 0
				b.x = rng:NextNumber(-100, 100)
				b.z = rng:NextNumber(-100, 100)
			end
			local sway = math.sin(t * 0.9 + b.phase) * 1.5
			b.part.CFrame = CFrame.new(centre + Vector3.new(b.x + sway, 1 + b.y, b.z))
		end
	end)
end

local EFFECTS: { [string]: (Vector3, Instance) -> () } = {
	sparkle = function(centre, parent)
		emitter(emitterSheet(centre, 12, parent), {
			Texture = SPARKLE,
			Color = ColorSequence.new(Color3.fromRGB(255, 190, 225), Color3.fromRGB(255, 250, 200)),
			Rate = 14,
			Lifetime = NumberRange.new(3, 5),
			Speed = NumberRange.new(0.5, 1.5),
			SpreadAngle = Vector2.new(180, 180),
			Size = NumberSequence.new(0.6, 0),
		})
	end,
	fireflies = function(centre, parent)
		emitter(emitterSheet(centre, 4, parent), {
			Texture = SPARKLE,
			Color = ColorSequence.new(Color3.fromRGB(220, 255, 140), Color3.fromRGB(255, 230, 120)),
			LightEmission = 1,
			Rate = 12,
			Lifetime = NumberRange.new(4, 7),
			Speed = NumberRange.new(0.3, 1),
			SpreadAngle = Vector2.new(180, 180),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.3, 0.5),
				NumberSequenceKeypoint.new(1, 0),
			}),
		})
	end,
	mist = function(centre, parent)
		emitter(emitterSheet(centre, 2, parent), {
			Texture = SMOKE,
			Color = ColorSequence.new(Color3.fromRGB(240, 248, 255)),
			LightEmission = 0.2,
			Rate = 3,
			Lifetime = NumberRange.new(8, 12),
			Speed = NumberRange.new(0.5, 1),
			SpreadAngle = Vector2.new(180, 10),
			Size = NumberSequence.new(14, 24),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.4, 0.82),
				NumberSequenceKeypoint.new(1, 1),
			}),
		})
	end,
	snow = function(centre, parent)
		emitter(emitterSheet(centre, 55, parent), {
			Texture = SPARKLE,
			Color = ColorSequence.new(Color3.new(1, 1, 1)),
			LightEmission = 0.3,
			EmissionDirection = Enum.NormalId.Bottom,
			Rate = 40,
			Lifetime = NumberRange.new(7, 9),
			Speed = NumberRange.new(5, 8),
			SpreadAngle = Vector2.new(15, 15),
			Size = NumberSequence.new(0.45),
		})
	end,
	bubbles = bubbles,
}

local function clear()
	if bubbleConn then
		bubbleConn:Disconnect()
		bubbleConn = nil
	end
	if root then
		root:Destroy()
		root = nil
	end
end

local function build(worldId: string)
	clear()
	local def = WorldConfig.Worlds[worldId] :: any
	if not (def and def.slot and def.look) then
		return -- the hub, or a world without a slot
	end
	local x, z = Worlds.slotCenter(layout, def.slot)
	local centre = Vector3.new(x, WorldConfig.GroundY, z)
	local folder = Instance.new("Folder")
	folder.Name = "WorldAmbience"
	sea(centre, def.look.sea or Color3.new(1, 1, 1), 2600 + def.slot * 7, folder)
	local effect = def.ambience and EFFECTS[def.ambience]
	if effect then
		effect(centre, folder)
	end
	folder.Parent = Workspace
	root = folder
end

function WorldAmbienceController.start()
	local player = Players.LocalPlayer
	local function follow()
		local here = player:GetAttribute("World")
		build(if type(here) == "string" then here else WorldConfig.Hub)
	end
	follow()
	player:GetAttributeChangedSignal("World"):Connect(follow)
end

return WorldAmbienceController

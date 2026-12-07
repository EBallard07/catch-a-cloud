-- Decorates the shared island (D22, PLAN.md section 17): meadow patches, a small
-- pond, bushes, rocks, mushrooms and flower patches. Paste into Studio's command
-- bar (View > Command Bar) in Edit mode and press Enter. Ctrl+Z undoes it.
--
-- It only replaces its own folder, Workspace/World/Shared/Decor/Extra, and the
-- layout is seeded (SkyLayout), so running it again gives the same island. It
-- keeps clear of the spawn, the beacon, the trees and the walk to each home.
-- Move or delete pieces by hand afterwards if you like; a rerun undoes that.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local SkyLayout = require(game:GetService("ReplicatedStorage").Shared.SkyLayout)

local SEED = 2210
local world = workspace:FindFirstChild("World")
local island = world and world:FindFirstChild("Shared")
local decor = island and island:FindFirstChild("Decor")
local top = island and island:FindFirstChild("Top")
assert(decor and top and top:IsA("BasePart"), "Workspace/World/Shared with Decor and Top not found")

local centre = island:GetPivot().Position
local groundY = top.Position.Y + top.Size.X / 2 -- Top is a cylinder standing on its X axis
local radius = top.Size.Y / 2 - 4

local GREENS = { Color3.fromRGB(110, 200, 118), Color3.fromRGB(132, 214, 126), Color3.fromRGB(96, 186, 120) }
local MEADOWS =
	{ Color3.fromRGB(172, 232, 150), Color3.fromRGB(128, 206, 128), Color3.fromRGB(188, 236, 162) }
local BLOOMS = {
	{ Color3.fromRGB(255, 170, 200), Color3.fromRGB(255, 255, 255) },
	{ Color3.fromRGB(200, 170, 255), Color3.fromRGB(255, 226, 120) },
	{ Color3.fromRGB(255, 226, 120), Color3.fromRGB(255, 190, 150) },
	{ Color3.fromRGB(150, 205, 255), Color3.fromRGB(255, 255, 255) },
}
local CAPS = {
	Color3.fromRGB(240, 112, 112),
	Color3.fromRGB(255, 172, 204),
	Color3.fromRGB(255, 196, 120),
	Color3.fromRGB(240, 112, 112),
}
local ROCKS = { Color3.fromRGB(206, 196, 192), Color3.fromRGB(176, 170, 182), Color3.fromRGB(190, 180, 168) }
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis is X; lay it flat on the ground

local function part(
	parent: Instance,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	solid: boolean
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = solid
	p.CanQuery = solid -- only solid pieces can block a tap or a step
	p.CanTouch = false
	p.CastShadow = solid
	p.Parent = parent
	return p
end

local function group(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function ground(x: number, z: number): Vector3
	return Vector3.new(centre.X + x, groundY, centre.Z + z)
end

local builders = {}

function builders.meadow(parent: Instance, item)
	local d = 9 * item.scale
	part(
		parent,
		"Meadow",
		Enum.PartType.Cylinder,
		Vector3.new(0.2, d, d),
		CFrame.new(ground(item.x, item.z) + Vector3.yAxis * 0.06) * FLAT,
		MEADOWS[(item.variant - 1) % 3 + 1],
		false
	)
end

function builders.pond(parent: Instance, item)
	local m = group(parent, "Pond")
	local at = ground(item.x, item.z)
	part(
		m,
		"Rim",
		Enum.PartType.Cylinder,
		Vector3.new(0.3, 17, 17),
		CFrame.new(at + Vector3.yAxis * 0.08) * FLAT,
		Color3.fromRGB(240, 226, 190),
		false
	)
	local water = part(
		m,
		"Water",
		Enum.PartType.Cylinder,
		Vector3.new(0.3, 14, 14),
		CFrame.new(at + Vector3.yAxis * 0.14) * FLAT,
		Color3.fromRGB(130, 200, 240),
		false
	)
	water.Reflectance = 0.15
	for i = 1, 3 do
		local a = item.turn + i * 2.1
		local pad = at + Vector3.new(math.cos(a) * 3.5, 0.22, math.sin(a) * 3.5)
		part(
			m,
			"LilyPad",
			Enum.PartType.Cylinder,
			Vector3.new(0.1, 1.8, 1.8),
			CFrame.new(pad) * FLAT,
			Color3.fromRGB(110, 196, 110),
			false
		)
	end
	part(
		m,
		"Lily",
		Enum.PartType.Ball,
		Vector3.one * 0.7,
		CFrame.new(at + Vector3.new(math.cos(item.turn + 2.1) * 3.5, 0.5, math.sin(item.turn + 2.1) * 3.5)),
		Color3.fromRGB(255, 180, 210),
		false
	)
end

function builders.bush(parent: Instance, item)
	local m = group(parent, "Bush")
	local at = ground(item.x, item.z)
	local s = item.scale
	local look = CFrame.Angles(0, item.turn, 0)
	local puffs = {
		{ Vector3.new(0, 1.2, 0), 3.4 },
		{ Vector3.new(1.5, 0.9, 0.4), 2.6 },
		{ Vector3.new(-1.3, 0.8, -0.3), 2.4 },
	}
	for i, puff in puffs do
		local offset = look:VectorToWorldSpace(puff[1] * s)
		part(
			m,
			"Puff",
			Enum.PartType.Ball,
			Vector3.one * puff[2] * s,
			CFrame.new(at + offset),
			GREENS[(item.variant + i) % 3 + 1],
			false
		)
	end
end

function builders.rock(parent: Instance, item)
	local m = group(parent, "Rock")
	local at = ground(item.x, item.z)
	local s = 3.2 * item.scale
	part(
		m,
		"Stone",
		Enum.PartType.Ball,
		Vector3.one * s,
		CFrame.new(at + Vector3.yAxis * s * 0.2),
		ROCKS[(item.variant - 1) % 3 + 1],
		true
	)
	if item.variant >= 3 then
		local small = s * 0.55
		local side = CFrame.Angles(0, item.turn, 0):VectorToWorldSpace(Vector3.new(s * 0.7, 0, 0))
		part(
			m,
			"Pebble",
			Enum.PartType.Ball,
			Vector3.one * small,
			CFrame.new(at + side + Vector3.yAxis * small * 0.15),
			ROCKS[item.variant % 3 + 1],
			true
		)
	end
end

function builders.mushroom(parent: Instance, item)
	local m = group(parent, "Mushroom")
	local at = ground(item.x, item.z)
	local s = item.scale
	local h = 1.4 * s
	part(
		m,
		"Stem",
		Enum.PartType.Cylinder,
		Vector3.new(h, 0.6 * s, 0.6 * s),
		CFrame.new(at + Vector3.yAxis * h / 2) * FLAT,
		Color3.fromRGB(252, 244, 228),
		false
	)
	part(
		m,
		"Cap",
		Enum.PartType.Ball,
		Vector3.one * 1.9 * s,
		CFrame.new(at + Vector3.yAxis * (h + 0.2 * s)),
		CAPS[item.variant],
		false
	)
end

function builders.flowers(parent: Instance, item)
	local m = group(parent, "FlowerPatch")
	local at = ground(item.x, item.z)
	local colors = BLOOMS[item.variant]
	for i = 1, 5 do
		local a = item.turn + i * (2 * math.pi / 5)
		local r = if i == 5 then 0 else 1.1 * item.scale
		local spot = at + Vector3.new(math.cos(a) * r, 0.45, math.sin(a) * r)
		part(m, "Bloom", Enum.PartType.Ball, Vector3.one * 0.7, CFrame.new(spot), colors[(i % 2) + 1], false)
	end
end

-- keep-out zones: the spawn and every tree on the island
local zones = {}
local spawn = island:FindFirstChild("Spawn")
if spawn and spawn:IsA("BasePart") then
	table.insert(zones, { x = spawn.Position.X - centre.X, z = spawn.Position.Z - centre.Z, r = 9 })
end
for _, child in decor:GetChildren() do
	if child:IsA("Model") and child.Name == "Tree" then
		local p = child:GetPivot().Position
		table.insert(zones, { x = p.X - centre.X, z = p.Z - centre.Z, r = 5 })
	end
end
-- the walk from the centre to each home
local paths = {}
local homes = world:FindFirstChild("Homes")
for _, home in (homes and homes:GetChildren() or {}) do
	if home:IsA("Model") then
		local p = home:GetPivot().Position
		table.insert(paths, { x = p.X - centre.X, z = p.Z - centre.Z })
	end
end

local function opts(kinds)
	return { radius = radius, innerClear = 12, zones = zones, paths = paths, pathClear = 5, kinds = kinds }
end

local recording = ChangeHistoryService:TryBeginRecording("Decorate the shared island")
local old = decor:FindFirstChild("Extra")
if old then
	old:Destroy()
end
local extra = Instance.new("Folder")
extra.Name = "Extra"

-- flat things first (the pond becomes a keep-out zone for the rest)
local flat = SkyLayout.scatter(
	SEED,
	opts({
		{ kind = "pond", count = 1, spacing = 17, minR = 34, maxR = 50 },
		{ kind = "meadow", count = 14, spacing = 8 },
	})
)
for _, item in flat do
	builders[item.kind](extra, item)
	if item.kind == "pond" then
		table.insert(zones, { x = item.x, z = item.z, r = 9 })
	end
end
local things = SkyLayout.scatter(
	SEED + 1,
	opts({
		{ kind = "bush", count = 16, spacing = 6 },
		{ kind = "rock", count = 10, spacing = 5 },
		{ kind = "mushroom", count = 8, spacing = 3 },
		{ kind = "flowers", count = 26, spacing = 3 },
	})
)
for _, item in things do
	builders[item.kind](extra, item)
end
extra.Parent = decor

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
local parts = 0
for _, d in extra:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
	end
end
print(string.format("[DecorateIsland] placed %d pieces (%d parts)", #flat + #things, parts))

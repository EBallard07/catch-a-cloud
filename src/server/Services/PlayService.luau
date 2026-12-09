--!strict
-- Island play (D30, PLAN.md section 25): builds the Candy Sky jelly cubes, the
-- Starry Night star pads and the Bubble Bay bubble and lily pads into
-- Workspace/PlayAreas/<WorldId>, placed from PlayConfig relative to each
-- island's pivot. Codex's art (Templates/Play/<Piece>) replaces a stand-in
-- when it exists. The play itself runs on each client; this service only
-- builds, and keeps the "BubbleRide" player attribute so everyone sees a
-- rider's bubble. Nothing here pays or saves.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Play = require(Shared:WaitForChild("Play"))
local PlayConfig = require(Shared.Config:WaitForChild("PlayConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Assets = require(script.Parent.Parent:WaitForChild("Assets"))
local WorldMaps = require(script.Parent.Parent:WaitForChild("WorldMaps"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local PlayService = {}

local cfg = PlayConfig :: any
local rideLimiter = RateLimiter.new(1, 3) -- board or leave about once a second
local dockPosition: Vector3? = nil

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function v3(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

-- A piece standing with its bottom centre at `base`: Codex's model if there
-- is one (behaviour goes on its PrimaryPart), else a stand-in part. Returns
-- the part that carries tags and attributes, and true for a stand-in.
local function piece(
	name: string,
	base: CFrame,
	size: Vector3,
	props: { [string]: any },
	parent: Instance
): (BasePart, boolean)
	if Assets.template("Play/" .. name) then
		local model = Assets.clone("Play/" .. name) :: Model
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		model:PivotTo(base)
		model.Parent = parent
		local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
		if primary then
			return primary :: BasePart, false
		end
		model:Destroy()
	end
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = base * CFrame.new(0, size.Y / 2, 0)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p, true
end

-- Upright at a point given in the island's frame.
local function at(pivot: CFrame, offset: Vector3): CFrame
	return CFrame.new(pivot:PointToWorldSpace(offset)) * pivot.Rotation
end

local function buildCandy(pivot: CFrame, folder: Instance)
	local c = cfg.CandySky
	local waferTop = at(pivot, v3(c.wafer.at)).Position + Vector3.new(0, c.wafer.size[2], 0)
	local wafer = piece("Wafer", at(pivot, v3(c.wafer.at)), v3(c.wafer.size), {
		Color = rgb(c.wafer.color),
		Material = Enum.Material.SmoothPlastic,
	}, folder)
	wafer:SetAttribute("Note", c.finaleNote)
	CollectionService:AddTag(wafer, "JellyGoal")
	local tops = {}
	for i, cube in c.cubes do
		local base = at(pivot, v3(cube.at))
		tops[i] = base.Position + Vector3.new(0, cube.size[2], 0)
	end
	for i, cube in c.cubes do
		local part = piece("JellyCube", at(pivot, v3(cube.at)), v3(cube.size), {
			Color = rgb(cube.color),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.12,
			Reflectance = 0.08,
		}, folder)
		local target = tops[i + 1] or waferTop
		local rise = math.max(target.Y - tops[i].Y, 0) + c.apex
		part:SetAttribute("Jelly", true)
		part:SetAttribute("Note", cube.note)
		part:SetAttribute("Aim", target)
		part:SetAttribute("Rise", rise)
		-- the plain bounce fallback, should Aim ever be missing
		part:SetAttribute("BounceHeight", math.min(rise, WorldConfig.BounceMaxHeight))
		CollectionService:AddTag(part, "Bounce")
	end
end

-- A flat round pad on the ground at `base` (a cylinder laid on its side).
local function disc(
	name: string,
	base: CFrame,
	diameter: number,
	props: { [string]: any },
	parent: Instance
): BasePart
	local part, standIn = piece(name, base, Vector3.new(diameter, 0.6, diameter), props, parent)
	if standIn and part:IsA("Part") then
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(0.6, diameter, diameter)
		part.CFrame = base * CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90))
	end
	return part
end

local function buildStars(pivot: CFrame, folder: Instance)
	local c = cfg.StarryNight
	for i, offset in c.pads do
		local part = disc("StarPad", at(pivot, v3(offset)), c.padSize, {
			Color = Color3.fromRGB(255, 236, 150),
			Material = Enum.Material.Neon,
			Transparency = 0.35,
		}, folder)
		part:SetAttribute("Step", i)
		part:SetAttribute("Steps", #c.pads)
		CollectionService:AddTag(part, "StarPad")
	end
end

local function buildBubble(pivot: CFrame, folder: Instance)
	local c = cfg.BubbleBay
	local centre = at(pivot, v3(c.centre)).Position
	local ride: Play.Ride = {
		cx = centre.X,
		cy = centre.Y,
		cz = centre.Z,
		radius = c.radius,
		height = c.height,
		seconds = c.seconds,
		rise = c.rise,
		startAngle = c.startAngle,
	}
	local dx, dy, dz = Play.ridePoint(ride, 0)
	local dock = CFrame.new(dx, dy, dz)
	local bubble = piece("Bubble", dock, Vector3.one * c.bubbleSize, {
		Shape = Enum.PartType.Ball,
		Color = Color3.fromRGB(170, 235, 255),
		Material = Enum.Material.Glass,
		Transparency = 0.55,
		CanCollide = false,
	}, folder)
	bubble:SetAttribute("RideCentre", centre)
	bubble:SetAttribute("RideRadius", c.radius)
	bubble:SetAttribute("RideHeight", c.height)
	bubble:SetAttribute("RideSeconds", c.seconds)
	bubble:SetAttribute("RideRise", c.rise)
	bubble:SetAttribute("RideStart", c.startAngle)
	CollectionService:AddTag(bubble, "BubbleDock")
	dockPosition = dock.Position
	for _, turn in c.lilyAngles do
		local x, _, z = Play.ridePoint(ride, turn * c.seconds)
		local pad = disc("LilyPad", CFrame.new(x, centre.Y, z), c.lilySize, {
			Color = Color3.fromRGB(110, 205, 120),
			Material = Enum.Material.SmoothPlastic,
		}, folder)
		CollectionService:AddTag(pad, "LilyPad")
	end
end

local BUILDERS = { CandySky = buildCandy, StarryNight = buildStars, BubbleBay = buildBubble }

local function onRide(player: Player, riding: any)
	if not rideLimiter:allow(player, os.clock()) then
		return
	end
	if riding ~= true then
		player:SetAttribute("BubbleRide", nil)
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (dockPosition and root and root:IsA("BasePart")) then
		return
	end
	if WorldService.worldOf(player) ~= "BubbleBay" then
		return
	end
	local flat = Vector3.new(root.Position.X - dockPosition.X, 0, root.Position.Z - dockPosition.Z)
	if flat.Magnitude > cfg.BubbleBay.boardReach then
		return
	end
	player:SetAttribute("BubbleRide", true)
end

function PlayService.start()
	local areas = Instance.new("Folder")
	areas.Name = "PlayAreas"
	local worlds = Workspace:FindFirstChild("World") and Workspace.World:FindFirstChild("Worlds")
	for id, build in BUILDERS do
		local model = worlds and worlds:FindFirstChild(id)
		if model and model:IsA("Model") then
			local folder = Instance.new("Folder")
			folder.Name = id
			folder.Parent = areas
			build(model:GetPivot(), folder)
			-- a Codex island map (D32) gives the activity room to play
			local map = model:FindFirstChild("Map")
			if map and map:IsA("Model") then
				WorldMaps.makeRoom(map, folder:GetChildren())
			end
		else
			warn("[Play] no island for " .. id .. "; its activity is skipped")
		end
	end
	areas.Parent = Workspace

	local remote = Remotes.get("BubbleRide") :: RemoteEvent
	remote.OnServerEvent:Connect(onRide)
	local function track(player: Player)
		player.CharacterAdded:Connect(function()
			player:SetAttribute("BubbleRide", nil)
		end)
		player.CharacterRemoving:Connect(function()
			player:SetAttribute("BubbleRide", nil)
		end)
	end
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		track(player)
	end
end

return PlayService

--!strict
-- Owns every cloud on the server. A cloud is a lightweight model plus
-- attributes (seed, spawn time, home point). Its motion is deterministic
-- (CloudPath), so the server can compute where it is at any moment without
-- streaming positions, and clients animate it locally from the same data.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloudPath = require(Shared:WaitForChild("CloudPath"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local CatchConfig = require(Shared.Config:WaitForChild("CatchConfig"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local CloudService = {}

export type CloudRecord = {
	id: string,
	cloudType: string,
	seed: number,
	spawnTime: number,
	home: Vector3,
	params: CloudPath.PathParams,
	model: Model,
	isStarter: boolean,
}

local clouds: { [string]: CloudRecord } = {}
local folder: Folder
local nextId = 0
local rng = Random.new()

-- Gray-box cloud: a cluster of balls with simple eyes. Built from code so the
-- prototype needs no uploaded assets. Visuals are refined in Phase 4.
local function buildModel(def: CloudTypes.CloudType, scale: number): Model
	local model = Instance.new("Model")
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.one * 6 * scale
	body.Color = def.color or Color3.new(1, 1, 1)
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanTouch = false
	body.CastShadow = false
	body.Parent = model
	model.PrimaryPart = body

	local puffs = {
		{ Vector3.new(-3.2, -0.6, 0), 4.4 },
		{ Vector3.new(3.2, -0.6, 0), 4.4 },
		{ Vector3.new(-1.4, 1.6, 0.4), 4 },
		{ Vector3.new(1.6, 1.4, -0.4), 3.6 },
	}
	for i, puff in puffs do
		local p = body:Clone()
		p.Name = "Puff" .. i
		p.Size = Vector3.one * puff[2] * scale
		p.CFrame = body.CFrame + puff[1] * scale
		p.Parent = model
	end
	for _, side in { -1, 1 } do
		local eye = body:Clone()
		eye.Name = "Eye"
		eye.Size = Vector3.one * 0.7 * scale
		eye.Color = Color3.fromRGB(40, 40, 60)
		eye.CFrame = body.CFrame + Vector3.new(0.9 * side, 0.4, -2.8) * scale
		eye.Parent = model
	end
	local glow = Instance.new("PointLight")
	glow.Color = def.accent or Color3.new(1, 1, 1)
	glow.Range = 10 * scale
	glow.Brightness = 0.8
	glow.Parent = body
	return model
end

local function spawnCloud(cloudType: string, home: Vector3, isStarter: boolean): CloudRecord
	local def = CloudTypes[cloudType]
	nextId += 1
	local id = tostring(nextId)
	local seed = rng:NextInteger(1, 2 ^ 30)
	-- the starter cloud barely moves so a first catch is near-guaranteed
	local driftRadius = if isStarter then 2 else def.driftRadius
	local params = CloudPath.params(seed, driftRadius, def.driftSpeed)
	local spawnTime = Workspace:GetServerTimeNow()

	local model = buildModel(def, if isStarter then 0.8 else 1)
	model.Name = "Cloud_" .. id
	model:SetAttribute("CloudId", id)
	model:SetAttribute("CloudType", cloudType)
	model:SetAttribute("Seed", seed)
	model:SetAttribute("SpawnTime", spawnTime)
	model:SetAttribute("Home", home)
	model:SetAttribute("DriftRadius", driftRadius)
	model:SetAttribute("DriftSpeed", def.driftSpeed)
	model:SetAttribute("IsStarter", isStarter)
	local x, y, z = CloudPath.position(params, home.X, home.Y, home.Z, 0)
	model:PivotTo(CFrame.new(x, y, z))
	model.Parent = folder

	local record: CloudRecord = {
		id = id,
		cloudType = cloudType,
		seed = seed,
		spawnTime = spawnTime,
		home = home,
		params = params,
		model = model,
		isStarter = isStarter,
	}
	clouds[id] = record
	return record
end

function CloudService.getCloud(id: string): CloudRecord?
	return clouds[id]
end

-- Where the cloud is at a given server time.
function CloudService.positionAt(record: CloudRecord, serverTime: number): Vector3
	local t = serverTime - record.spawnTime
	local x, y, z = CloudPath.position(record.params, record.home.X, record.home.Y, record.home.Z, t)
	return Vector3.new(x, y, z)
end

function CloudService.init()
	folder = Instance.new("Folder")
	folder.Name = "Clouds"
	folder.Parent = Workspace
end

function CloudService.start()
	local center = WorldService.IslandCenter
	local radius = WorldService.IslandRadius

	-- one easy starter cloud right in front of spawn (first catch within ~10 s)
	local o = CatchConfig.StarterCloudOffset
	spawnCloud("Sunny", WorldService.SpawnPosition + Vector3.new(o.x, o.y, o.z), true)
	-- and one in front of each home island's spawn pad, facing the shared island
	for _, home in WorldService.getHomes() do
		spawnCloud("Sunny", home.spawn + home.front * -o.z + Vector3.new(0, o.y, 0), true)
	end

	-- roaming clouds: each type in its own distance band (Sunny close, Windy
	-- furthest), spread evenly around the island
	local enabled = {}
	for id, def in CloudTypes do
		if def.enabled then
			table.insert(enabled, id)
		end
	end
	table.sort(enabled)
	for typeIndex, id in enabled do
		local def = CloudTypes[id]
		local count = def.spawnCount
		local offset = typeIndex * 2.39996 -- golden angle, so the types don't line up
		for i = 1, count do
			local angle = offset + (i / count) * math.pi * 2
			local dist = radius * rng:NextNumber(def.spawnBand[1], def.spawnBand[2])
			local home = center
				+ Vector3.new(math.cos(angle) * dist, rng:NextNumber(9, 16), math.sin(angle) * dist)
			spawnCloud(id, home, false)
		end
	end
end

return CloudService

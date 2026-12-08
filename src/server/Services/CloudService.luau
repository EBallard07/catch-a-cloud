--!strict
-- Owns every cloud on the server. A cloud is a clone of its Studio-built model plus
-- attributes (seed, spawn time, home point). Its motion is deterministic
-- (CloudPath), so the server can compute where it is at any moment without
-- streaming positions, and clients animate it locally from the same data.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloudPath = require(Shared:WaitForChild("CloudPath"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local CatchConfig = require(Shared.Config:WaitForChild("CatchConfig"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))
local Variants = require(Shared:WaitForChild("Variants"))
local Worlds = require(Shared:WaitForChild("Worlds"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local Assets = require(script.Parent.Parent:WaitForChild("Assets"))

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
	world: string, -- the island it roams around (D25); catches need the player there too
}

local clouds: { [string]: CloudRecord } = {}
local folder: Folder
local nextId = 0
local rng = Random.new()

local function spawnCloud(cloudType: string, home: Vector3, isStarter: boolean, world: string): CloudRecord?
	local def = CloudTypes[cloudType]
	-- each cloud type is a Studio-built model (D12)
	local model = Assets.clone("Clouds/" .. cloudType)
	if not model then
		return nil
	end
	nextId += 1
	local id = tostring(nextId)
	local seed = rng:NextInteger(1, 2 ^ 30)
	-- the starter cloud barely moves so a first catch is near-guaranteed
	local driftRadius = if isStarter then 2 else def.driftRadius
	local params = CloudPath.params(seed, driftRadius, def.driftSpeed)
	local spawnTime = Workspace:GetServerTimeNow()

	if isStarter then
		model:ScaleTo(0.8)
	end
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- arrives whole on clients
	model.Name = "Cloud_" .. id
	model:SetAttribute("CloudId", id)
	model:SetAttribute("CloudType", cloudType)
	model:SetAttribute("Seed", seed)
	model:SetAttribute("SpawnTime", spawnTime)
	model:SetAttribute("Home", home)
	model:SetAttribute("DriftRadius", driftRadius)
	model:SetAttribute("DriftSpeed", def.driftSpeed)
	model:SetAttribute("IsStarter", isStarter)
	model:SetAttribute("World", world)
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
		world = world,
	}
	clouds[id] = record
	return record
end

function CloudService.getCloud(id: string): CloudRecord?
	return clouds[id]
end

-- Golden or Rainbow (D23), or nil. The model's attributes are the truth, so
-- clients see the same thing; only the server can set them.
function CloudService.variantOf(record: CloudRecord): string?
	local variant = record.model:GetAttribute("Variant")
	return if Variants.isVariant(VariantConfig :: any, variant) then variant :: string else nil
end

local function setVariant(record: CloudRecord, variant: string?, untilTime: number)
	record.model:SetAttribute("Variant", variant)
	record.model:SetAttribute("VariantUntil", if variant then untilTime else nil)
end

-- Turns roaming clouds Golden or Rainbow now and then and back again (D23).
-- Starter clouds never change, so the first catch stays simple.
local function runVariants()
	local order = {}
	for _, id in VariantConfig.Order do
		if VariantConfig.Variants[id] then
			table.insert(order, id)
		end
	end
	local nextAt: { [string]: number } = {}
	local start = Workspace:GetServerTimeNow()
	for _, id in order do
		local def = VariantConfig.Variants[id]
		nextAt[id] = start + Variants.nextWait(def.everySeconds, VariantConfig.Jitter, rng:NextNumber())
	end
	while true do
		task.wait(1)
		local t = Workspace:GetServerTimeNow()
		local candidates = {}
		for _, record in clouds do
			local untilTime = record.model:GetAttribute("VariantUntil")
			local variant = CloudService.variantOf(record)
			if variant and (type(untilTime) ~= "number" or t >= untilTime) then
				setVariant(record, nil, 0)
				variant = nil
			end
			table.insert(candidates, { id = record.id, isStarter = record.isStarter, variant = variant })
		end
		for _, id in order do
			local def = VariantConfig.Variants[id]
			if t >= nextAt[id] then
				nextAt[id] = t + Variants.nextWait(def.everySeconds, VariantConfig.Jitter, rng:NextNumber())
				if Variants.countActive(candidates, id) < def.maxAtOnce then
					local pick = Variants.pickCloud(candidates, rng:NextNumber())
					local record = pick and clouds[pick]
					if record then
						setVariant(record, id, t + def.lastsSeconds)
						for _, c in candidates do
							if c.id == pick then
								c.variant = id
							end
						end
					end
				end
			end
		end
	end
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

-- Roaming clouds over one world's islands: each type in its own distance
-- band (easy types close, hard types furthest), spread evenly around. The
-- clouds take the world's islands in turn (D26, Codex review), so the small
-- islands get clouds too; the hub has one island, so it is as before.
local function spawnRoaming(world: string, spots: { Worlds.Spot })
	local index = 0
	for typeIndex, id in Worlds.cloudTypesIn(CloudTypes :: any, world) do
		local def = CloudTypes[id]
		local count = def.spawnCount
		local offset = typeIndex * 2.39996 -- golden angle, so the types don't line up
		for i = 1, count do
			index += 1
			local angle = offset + (i / count) * math.pi * 2
			local share = rng:NextNumber(def.spawnBand[1], def.spawnBand[2])
			local x, z, y = Worlds.roamPoint(spots, index, share, angle)
			spawnCloud(id, Vector3.new(x, y + rng:NextNumber(9, 16), z), false, world)
		end
	end
end

function CloudService.start()
	local hub = WorldConfig.Hub

	-- one easy starter cloud right in front of spawn (first catch within ~10 s)
	local o = CatchConfig.StarterCloudOffset
	spawnCloud("Sunny", WorldService.SpawnPosition + Vector3.new(o.x, o.y, o.z), true, hub)
	-- and one in front of each home island's spawn pad, facing the shared island
	for _, home in WorldService.getHomes() do
		spawnCloud("Sunny", home.spawn + home.front * -o.z + Vector3.new(0, o.y, 0), true, hub)
	end

	-- the hub's roaming clouds, then each placed Sky World's own (D25)
	for _, world in WorldConfig.Order do
		local spots = WorldService.spotsOf(world)
		if #spots > 0 then
			spawnRoaming(world, spots)
		end
	end

	task.spawn(runVariants)
end

return CloudService

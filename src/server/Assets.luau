--!strict
-- The world's models (D12, D18). The islands and the fall reset are placed by
-- hand in Workspace/World, so they can be edited in Studio's Edit mode;
-- WorldService finds them. Cloud and plant templates sit on a visible shelf,
-- Workspace/Templates; init() moves the shelf into ServerStorage before any
-- service starts, and clone() copies from there.
--
-- Template pivots: clouds at the body centre, plants at the base. `check`
-- tests every name and pivot the scripts rely on (AssetContracts).

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local AssetContracts = require(script.Parent:WaitForChild("AssetContracts"))
local ArtChoice = require(script.Parent:WaitForChild("ArtChoice"))
local Config = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config")
local ArtConfig = require(Config:WaitForChild("ArtConfig"))
local GardenConfig = require(Config:WaitForChild("GardenConfig"))
local WorldConfig = require(Config:WaitForChild("WorldConfig"))
local CritterConfig = require(Config:WaitForChild("CritterConfig"))
local CloudTypes = require(Config:WaitForChild("CloudTypes"))
local DecorConfig = require(Config:WaitForChild("DecorConfig"))
local CollectableConfig = require(Config:WaitForChild("CollectableConfig"))
local PlayConfig = require(Config:WaitForChild("PlayConfig"))
local Worlds = require(Config.Parent:WaitForChild("Worlds"))

local Assets = {}

-- The D26 world rules (PLAN.md section 21): budget, reach and each world's
-- slot centre, all from WorldConfig.
function Assets.worldRules(): AssetContracts.WorldRules
	local centers = {}
	for id, def in WorldConfig.Worlds do
		if def.slot then
			local x, z = Worlds.slotCenter(WorldConfig :: any, def.slot)
			centers[id] = Vector3.new(x, WorldConfig.GroundY, z)
		end
	end
	return { maxParts = WorldConfig.MaxWorldParts, reach = WorldConfig.Reach, centers = centers }
end

-- The enabled cloud types, each of which needs a template.
function Assets.cloudIds(): { string }
	local ids = {}
	for id, def in CloudTypes do
		if def.enabled then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

-- The ids an optional template may use (D29): pets by cloud type, decor by
-- item, and the worn hats (pivot at the bottom).
function Assets.optionalIds(): AssetContracts.OptionalIds
	local decor, hats = {}, {}
	for id in DecorConfig.Items do
		table.insert(decor, id)
	end
	for id, item in (CollectableConfig :: any).Items do
		if item.slot == "hat" then
			table.insert(hats, id)
		end
	end
	return { pets = Assets.cloudIds(), decor = decor, hats = hats, play = (PlayConfig :: any).Pieces }
end

local function shelf(): Instance?
	return ServerStorage:FindFirstChild("Templates") or Workspace:FindFirstChild("Templates")
end

-- Moves the template shelf out of Workspace, so players never see or touch
-- it. Called by the server bootstrap before any service's init().
function Assets.init()
	local templates = Workspace:FindFirstChild("Templates")
	if templates then
		-- kinds each client draws (Nimbus, pets) get a copy clients can see (D29)
		local clientShelf = Instance.new("Folder")
		clientShelf.Name = "ClientTemplates"
		for _, kind in AssetContracts.clientKinds do
			local node = templates:FindFirstChild(kind)
			if node then
				node:Clone().Parent = clientShelf
			end
		end
		clientShelf.Parent = game:GetService("ReplicatedStorage")
		templates.Parent = ServerStorage
	elseif not ServerStorage:FindFirstChild("Templates") then
		warn("[Assets] missing Workspace/Templates (the cloud and plant shelf)")
	end
end

-- The template at `path` (for example "Clouds/Sunny"), or nil.
function Assets.template(path: string): Model?
	local node = AssetContracts.find(shelf(), path)
	return if node and node:IsA("Model") then node else nil
end

-- A fresh copy of the template at `path`, or nil with a warning naming it.
-- Cloud copies keep only the art folder ArtConfig.CloudArt picks (D20).
function Assets.clone(path: string): Model?
	local template = Assets.template(path)
	if not template then
		warn("[Assets] missing model Templates/" .. path)
		return nil
	end
	local copy = template:Clone()
	if string.sub(path, 1, 7) == "Clouds/" then
		local problem = ArtChoice.apply(copy, ArtConfig.CloudArt)
		if problem then
			warn("[Assets] " .. problem)
		end
	end
	return copy
end

-- Every broken contract in the world and on the shelf, one line each; empty
-- when all is well.
function Assets.check(): { string }
	local problems = AssetContracts.checkWorld(Workspace:FindFirstChild("World"), GardenConfig.HomeCount)
	local skyIds = {}
	for _, id in WorldConfig.Order do
		if id ~= WorldConfig.Hub then
			table.insert(skyIds, id)
		end
	end
	for _, problem in
		AssetContracts.checkSkyWorlds(Workspace:FindFirstChild("World"), skyIds, Assets.worldRules())
	do
		table.insert(problems, problem)
	end
	local list = CritterConfig.List :: any
	for _, problem in
		AssetContracts.checkCritters(Workspace:FindFirstChild("World"), list, CritterConfig.MaxParts)
	do
		table.insert(problems, problem)
	end
	for _, problem in AssetContracts.checkTemplates(shelf(), Assets.cloudIds()) do
		table.insert(problems, problem)
	end
	for _, problem in AssetContracts.checkOptional(shelf(), Assets.optionalIds(), DecorConfig.MaxModelWidth) do
		table.insert(problems, problem)
	end
	for _, problem in AssetContracts.checkSpawns(Workspace) do
		table.insert(problems, problem)
	end
	return problems
end

return Assets

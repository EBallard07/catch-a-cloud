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
local IslandConfig = require(Config:WaitForChild("IslandConfig"))
local WorldConfig = require(Config:WaitForChild("WorldConfig"))
local CritterConfig = require(Config:WaitForChild("CritterConfig"))
local CloudTypes = require(Config:WaitForChild("CloudTypes"))
local DecorConfig = require(Config:WaitForChild("DecorConfig"))
local CollectableConfig = require(Config:WaitForChild("CollectableConfig"))
local PlayConfig = require(Config:WaitForChild("PlayConfig"))
local Worlds = require(Config.Parent:WaitForChild("Worlds"))
local ModelPaint = require(Config.Parent:WaitForChild("ModelPaint"))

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

local CREAM = Color3.fromRGB(255, 250, 240)

-- The body and accent colours a model's "body"/"accent" paint stands for:
-- the cloud type's for clouds, the critter's own for critters.
local function roleColours(kind: string, id: string): (Color3, Color3)
	local def: any = nil
	if kind == "Clouds" then
		def = (CloudTypes :: any)[id]
	elseif kind == "Critters" then
		for _, c in (CritterConfig :: any).List do
			if c.id == id then
				def = c
			end
		end
	end
	local body = (def and def.color) or CREAM
	return body, (def and def.accent) or body
end

-- Swaps Codex's palette texture (a checkerboard on these meshes) for flat
-- colours from ModelPaint (D35). Only parts that wear that texture change.
-- Returns how many parts were painted.
function Assets.paint(kind: string, id: string, model: Instance): number
	local body, accent = roleColours(kind, id)
	local count = 0
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") and d.TextureID == ArtConfig.PaletteTexture then
			local p = ModelPaint.paint(kind, id, d.Name)
			if p then
				d.TextureID = ""
				d.Color = if p.color
					then Color3.fromRGB(p.color[1], p.color[2], p.color[3])
					elseif p.role == "accent" then accent
					else body
				local ok, material = pcall(function()
					return (Enum.Material :: any)[p.material]
				end)
				d.Material = if ok and material then material else Enum.Material.SmoothPlastic
				d.Transparency = p.transparency
				count += 1
			end
		end
	end
	return count
end

-- Paints every model on the shelf (Maps are left to WorldMaps) and every
-- critter placed in the world.
local function paintAll(templates: Instance?)
	for _, kind in ModelPaint.kinds do
		local node = templates and templates:FindFirstChild(kind)
		if node and node:IsA("Model") then
			Assets.paint(kind, kind, node) -- one model, such as Nimbus
		elseif node then
			for _, model in node:GetChildren() do
				Assets.paint(kind, model.Name, model)
			end
		end
	end
	local world = Workspace:FindFirstChild("World")
	local critters = world and world:FindFirstChild("Critters")
	if critters then
		for _, island in critters:GetChildren() do
			for _, critter in island:GetChildren() do
				Assets.paint("Critters", critter.Name, critter)
			end
		end
	end
end

-- Moves the template shelf out of Workspace, so players never see or touch
-- it. Called by the server bootstrap before any service's init().
-- A place saved with the shelf already in ServerStorage is handled the same
-- way, so its models are still painted and clients still get their copy.
function Assets.init()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local templates = shelf()
	-- new cloud types without a model of their own borrow one (before the paint)
	local looks = {}
	for id, def in CloudTypes do
		if def.enabled and def.lookFrom then
			looks[id] = def.lookFrom
		end
	end
	AssetContracts.borrowLooks(templates, looks)
	paintAll(templates) -- before the client copy, so clients get colours too
	if templates then
		-- kinds each client draws (Nimbus, pets) get a copy clients can see (D29)
		local old = ReplicatedStorage:FindFirstChild("ClientTemplates")
		if old then
			old:Destroy() -- a copy saved in the place may predate the paint
		end
		local clientShelf = Instance.new("Folder")
		clientShelf.Name = "ClientTemplates"
		for _, kind in AssetContracts.clientKinds do
			local node = templates:FindFirstChild(kind)
			if node then
				node:Clone().Parent = clientShelf
			end
		end
		clientShelf.Parent = ReplicatedStorage
		templates.Parent = ServerStorage
	else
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
	local problems = AssetContracts.checkWorld(Workspace:FindFirstChild("World"), IslandConfig.HomeCount)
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

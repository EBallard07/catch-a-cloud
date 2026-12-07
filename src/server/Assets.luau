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
local GardenConfig =
	require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config:WaitForChild("GardenConfig"))

local Assets = {}

local function shelf(): Instance?
	return ServerStorage:FindFirstChild("Templates") or Workspace:FindFirstChild("Templates")
end

-- Moves the template shelf out of Workspace, so players never see or touch
-- it. Called by the server bootstrap before any service's init().
function Assets.init()
	local templates = Workspace:FindFirstChild("Templates")
	if templates then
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
function Assets.clone(path: string): Model?
	local template = Assets.template(path)
	if not template then
		warn("[Assets] missing model Templates/" .. path)
		return nil
	end
	return template:Clone()
end

-- Every broken contract in the world and on the shelf, one line each; empty
-- when all is well.
function Assets.check(): { string }
	local problems = AssetContracts.checkWorld(Workspace:FindFirstChild("World"), GardenConfig.HomeCount)
	for _, problem in AssetContracts.checkTemplates(shelf()) do
		table.insert(problems, problem)
	end
	return problems
end

return Assets

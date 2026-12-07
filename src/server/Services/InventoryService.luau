--!strict
-- The player's cloud collection, stored in their save through DataService (D5).
-- Also keeps the "Clouds" leaderboard value in step with the saved collection.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local DataConfig = require(Shared.Config:WaitForChild("DataConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))

local InventoryService = {}

local function refreshLeaderstats(player: Player)
	local data = DataService.read(player)
	local stats = player:FindFirstChild("leaderstats")
	local value = stats and stats:FindFirstChild("Clouds")
	if data and value and value:IsA("IntValue") then
		value.Value = DataSchema.cloudCount(data)
	end
end

-- Records a catch. Returns true if the cloud joined the collection, false if
-- the collection is full or the save isn't available. The catch is counted in
-- stats either way.
function InventoryService.addCloud(player: Player, cloudType: string): boolean
	local added = false
	DataService.update(player, function(data)
		added = DataSchema.addCloud(data, cloudType, os.time(), DataConfig.CollectionCap) ~= nil
		data.stats.catches[cloudType] = (data.stats.catches[cloudType] or 0) + 1
	end)
	refreshLeaderstats(player)
	return added
end

function InventoryService.start()
	local function setup(player: Player)
		local stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		local clouds = Instance.new("IntValue")
		clouds.Name = "Clouds"
		clouds.Parent = stats
		stats.Parent = player
		refreshLeaderstats(player)
	end
	Players.PlayerAdded:Connect(setup)
	for _, player in Players:GetPlayers() do
		setup(player)
	end
	DataService.onLoaded(function(player)
		refreshLeaderstats(player)
	end)
end

return InventoryService

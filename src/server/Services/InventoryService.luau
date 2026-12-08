--!strict
-- The player's cloud collection, stored in their save through DataService (D5).
-- Also keeps the "Clouds" leaderboard value in step with the saved collection.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataSchema = require(Shared:WaitForChild("DataSchema"))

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

-- Brings the "Clouds" leaderboard value in step with the save. Catches are
-- written by EconomyService.rewardCatch, which calls this afterwards.
function InventoryService.refresh(player: Player)
	refreshLeaderstats(player)
end

function InventoryService.start()
	local function setup(player: Player)
		local stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		-- first column, so the board sorts by it: the Island Score (D27 S5c, kept by IslandService)
		local island = Instance.new("IntValue")
		island.Name = "Island"
		island.Parent = stats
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

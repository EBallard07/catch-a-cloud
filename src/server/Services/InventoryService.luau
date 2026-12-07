--!strict
-- Session-only record of caught clouds. Phase 1 has NO saving: data resets on
-- leave. Persistence (D5, ProfileStore) arrives in Phase 2 once approved.

local Players = game:GetService("Players")

local InventoryService = {}

type Inventory = { counts: { [string]: number }, total: number }

local inventories: { [Player]: Inventory } = {}

function InventoryService.get(player: Player): Inventory?
	return inventories[player]
end

function InventoryService.addCloud(player: Player, cloudType: string)
	local inv = inventories[player]
	if not inv then
		return
	end
	inv.counts[cloudType] = (inv.counts[cloudType] or 0) + 1
	inv.total += 1
	local stats = player:FindFirstChild("leaderstats")
	local value = stats and stats:FindFirstChild("Clouds")
	if value and value:IsA("IntValue") then
		value.Value = inv.total
	end
end

local function onPlayerAdded(player: Player)
	inventories[player] = { counts = {}, total = 0 }
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local clouds = Instance.new("IntValue")
	clouds.Name = "Clouds"
	clouds.Parent = stats
	stats.Parent = player
end

function InventoryService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		inventories[player] = nil
	end)
end

return InventoryService

--!strict
-- Sun Drops (D24, PLAN.md section 19). Each player has their own drops on the
-- shared island, so nobody takes one from anyone else (D9). The server picks
-- the spots and pays; the client only draws them and says "I touched this".
-- A drop is marked used before it pays, and a collect is refused if the player
-- is not close to it or moved impossibly fast since their last collect.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Activities = require(Shared:WaitForChild("Activities"))
local Economy = require(Shared:WaitForChild("Economy"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ActivityConfig = require(Shared.Config:WaitForChild("ActivityConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local DropService = {}

type Drop = { position: Vector3, active: boolean }

local cfg = ActivityConfig.Drops
local rng = Random.new()
local limiter = RateLimiter.new(3, 6) -- collect requests per second per player, burst
local drops: { [Player]: { [string]: Drop } } = {}
local lastCollect: { [Player]: { position: Vector3, at: number } } = {}

-- A spot on the shared island's ground, or nil if none was found.
local function pickSpot(): Vector3?
	local world = Workspace:FindFirstChild("World")
	local island = world and world:FindFirstChild("Shared")
	if not island then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { island }
	local center = WorldService.IslandCenter
	local radius = WorldService.IslandRadius - cfg.EdgeMargin
	for _ = 1, 8 do
		local x, z = Activities.dropPoint(center.X, center.Z, radius, rng:NextNumber(), rng:NextNumber())
		local hit = Workspace:Raycast(Vector3.new(x, center.Y + 80, z), Vector3.new(0, -160, 0), params)
		-- the island's ground only, not a tree top or a roof
		if hit and hit.Position.Y < center.Y + 8 then
			return hit.Position + Vector3.new(0, cfg.HeightAboveGround, 0)
		end
	end
	return nil
end

local function setup(player: Player)
	local mine: { [string]: Drop } = {}
	for i = 1, cfg.PerPlayer do
		local spot = pickSpot()
		if spot then
			mine[tostring(i)] = { position = spot, active = true }
		end
	end
	drops[player] = mine
end

local function onGetDrops(player: Player): { [string]: Vector3 }
	if not drops[player] then
		setup(player)
	end
	local out = {}
	for id, drop in drops[player] do
		if drop.active then
			out[id] = drop.position
		end
	end
	return out
end

local function respawn(player: Player, mine: { [string]: Drop }, id: string)
	task.delay(cfg.RespawnSeconds, function()
		if drops[player] ~= mine then
			return -- the player left
		end
		local spot = pickSpot()
		local drop = mine[id]
		if spot and drop then
			drop.position = spot
			drop.active = true
			local dropFeed = Remotes.get("DropFeed") :: RemoteEvent
			dropFeed:FireClient(player, "set", id, spot)
		end
	end)
end

local function onCollect(player: Player, id: any)
	if type(id) ~= "string" or not DataService.isLoaded(player) or not limiter:allow(player, os.clock()) then
		return
	end
	local mine = drops[player]
	local drop = mine and mine[id]
	if not mine or not drop or not drop.active then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local p, d = root.Position, drop.position
	if not Activities.inReach(p.X, p.Y, p.Z, d.X, d.Y, d.Z, cfg.CollectRange) then
		return
	end
	-- moving faster than anyone can walk or jump since the last collect: refuse
	local clock = os.clock()
	local last = lastCollect[player]
	lastCollect[player] = { position = p, at = clock }
	if last and (p - last.position).Magnitude / math.max(clock - last.at, 0.25) > cfg.MaxSpeed then
		return
	end

	drop.active = false -- used before paying, so a repeat request finds nothing
	local paid = 0
	DataService.update(player, function(data)
		local balance = Economy.addToBalance(data.currency, cfg.Value, EconomyConfig.MaxBalance)
		if balance ~= nil then
			data.currency = balance
			paid = cfg.Value
		end
	end)
	local dropFeed = Remotes.get("DropFeed") :: RemoteEvent
	dropFeed:FireClient(player, "hide", id, paid)
	local data = DataService.read(player)
	if data and paid > 0 then
		Telemetry.economy(player, "Source", "Sunbeams", paid, data.currency, "Gameplay", "SunDrop")
	end
	QuestService.record(player, "drop", nil, 1)
	respawn(player, mine, id)
end

function DropService.start()
	local getDrops = Remotes.get("GetDrops") :: RemoteFunction
	getDrops.OnServerInvoke = onGetDrops
	local collectDrop = Remotes.get("CollectDrop") :: RemoteEvent
	collectDrop.OnServerEvent:Connect(onCollect)
	Remotes.get("DropFeed")
	Players.PlayerRemoving:Connect(function(player)
		drops[player] = nil
		lastCollect[player] = nil
		limiter:forget(player)
	end)
end

return DropService

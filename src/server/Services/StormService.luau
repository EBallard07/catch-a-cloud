--!strict
-- The Cloud Storm (D24, PLAN.md section 19; D10 set by Ciel as server-local
-- storms about every 8 minutes). For 90 s the server counts every catch of a
-- roaming cloud by anyone; reaching the team goal pays every player in the
-- server. The goal is fixed when the storm starts. Clients read the storm
-- from Workspace attributes and get banners from StormFeed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Activities = require(Shared:WaitForChild("Activities"))
local Economy = require(Shared:WaitForChild("Economy"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ActivityConfig = require(Shared.Config:WaitForChild("ActivityConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local StormService = {}

local cfg = ActivityConfig.Storm
local rng = Random.new()
local active = false
local cleared = false
local goal = 0
local progress = 0

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function feed(kind: string, reward: number?)
	local stormFeed = Remotes.get("StormFeed") :: RemoteEvent
	stormFeed:FireAllClients(kind, reward)
end

local function clear()
	cleared = true
	Workspace:SetAttribute("StormCleared", true)
	-- everyone in the server when it clears is paid, late joiners too (co-op, not a contest)
	for _, player in Players:GetPlayers() do
		local paid = 0
		DataService.update(player, function(data)
			local balance = Economy.addToBalance(data.currency, cfg.Reward, EconomyConfig.MaxBalance)
			if balance ~= nil then
				data.currency = balance
				paid = cfg.Reward
			end
		end)
		local data = DataService.read(player)
		if data and paid > 0 then
			Telemetry.economy(player, "Source", "Sunbeams", paid, data.currency, "Gameplay", "StormCleared")
		end
	end
	feed("cleared", cfg.Reward)
end

-- A catch was granted. Starter clouds never count (they can be recaught every few seconds).
function StormService.recordCatch(cloud: { isStarter: boolean })
	if not active or cleared or cloud.isStarter then
		return
	end
	progress = math.min(goal, progress + 1)
	Workspace:SetAttribute("StormProgress", progress)
	if progress >= goal then
		clear()
	end
end

function StormService.isActive(): boolean
	return active
end

local function runStorm()
	active, cleared, progress = true, false, 0
	goal = Activities.stormGoal(cfg :: any, #Players:GetPlayers())
	local endsAt = now() + cfg.LastsSeconds
	Workspace:SetAttribute("StormGoal", goal)
	Workspace:SetAttribute("StormProgress", 0)
	Workspace:SetAttribute("StormCleared", false)
	Workspace:SetAttribute("StormEndsAt", endsAt)
	Workspace:SetAttribute("StormActive", true)
	feed("start")
	while now() < endsAt do
		task.wait(0.5)
	end
	if not cleared then
		feed("ended")
	end
	active = false
	Workspace:SetAttribute("StormActive", false)
end

local devForce = false

-- Starts a storm at the next tick (D28a developer command).
function StormService.forceStart()
	devForce = true
end

function StormService.start()
	Remotes.get("StormFeed")
	Workspace:SetAttribute("StormActive", false)
	local nextAt = now() + cfg.FirstDelaySeconds
	Workspace:SetAttribute("StormNextAt", nextAt)
	while true do
		task.wait(1)
		-- Studio only: setting Workspace.StormForce starts a storm now, for testing
		local forced = RunService:IsStudio() and Workspace:GetAttribute("StormForce") == true
		if forced then
			Workspace:SetAttribute("StormForce", nil)
		end
		forced = forced or devForce
		devForce = false
		if forced or now() >= nextAt then
			runStorm()
			nextAt = now() + Activities.stormWait(cfg :: any, rng:NextNumber())
			Workspace:SetAttribute("StormNextAt", nextAt)
		end
	end
end

return StormService

--!strict
-- The critter hunt (D25 slice B, PLAN.md section 20). Critters are models
-- hand-placed in Studio under Workspace/World/Critters/<worldId>, each with a
-- CritterId attribute. A player who walks up to one asks to find it; the
-- server checks the critter is in the player's current world and close
-- enough, then pays once per critter and once per finished island, all in one
-- save update.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Critters = require(Shared:WaitForChild("Critters"))
local Economy = require(Shared:WaitForChild("Economy"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CritterConfig = require(Shared.Config:WaitForChild("CritterConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local CritterService = {}

local cfg = CritterConfig :: any
local TAG = "Critter"
local limiter = RateLimiter.new(4, 8) -- find requests per second per player, burst

local models: { [string]: Model } = {}

type Result = { ok: boolean, reason: string?, reward: number?, islandDone: boolean?, world: string? }

-- tags each placed critter so clients can find the ones streamed in near them
local function readCritters()
	local folder = Workspace:FindFirstChild("World")
	folder = folder and folder:FindFirstChild("Critters")
	if not folder then
		warn("[CritterService] no Workspace/World/Critters folder; the critter hunt is off")
		return
	end
	for _, worldFolder in folder:GetChildren() do
		for _, model in worldFolder:GetChildren() do
			local id = model:GetAttribute("CritterId")
			local def = Critters.def(cfg, id)
			if model:IsA("Model") and def and model.PrimaryPart then
				model:SetAttribute("World", def.world)
				models[def.id] = model
				CollectionService:AddTag(model, TAG)
			else
				warn(
					"[CritterService] skipping "
						.. model:GetFullName()
						.. " (no known CritterId or PrimaryPart)"
				)
			end
		end
	end
end

local function onFindCritter(player: Player, id: any): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local def = Critters.def(cfg, id)
	local model = def and models[def.id]
	if not def or not model then
		return { ok = false, reason = "unknown" }
	end
	if def.world ~= WorldService.worldOf(player) then
		return { ok = false, reason = "other_world" }
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return { ok = false, reason = "no_character" }
	end
	if (root.Position - model:GetPivot().Position).Magnitude > cfg.FindRange then
		return { ok = false, reason = "too_far" }
	end
	local found, reason, reward, islandDone, paid = false, nil, 0, false, 0
	local written = DataService.update(player, function(data)
		found, reason, reward, islandDone = Critters.find(cfg, data :: any, def.id)
		if found then
			local balance = Economy.addToBalance(data.currency, reward, EconomyConfig.MaxBalance)
			if balance ~= nil then
				data.currency = balance
				paid = reward
			end
		end
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if not found then
		return { ok = false, reason = reason }
	end
	local data = DataService.read(player)
	if data then
		Telemetry.economy(player, "Source", "Sunbeams", paid, data.currency, "Gameplay", "Critter_" .. def.id)
	end
	if islandDone then
		Telemetry.event(player, "CrittersDone_" .. def.world)
	end
	return { ok = true, reward = paid, islandDone = islandDone, world = def.world }
end

function CritterService.start()
	readCritters()
	local find = Remotes.get("FindCritter") :: RemoteFunction
	find.OnServerInvoke = onFindCritter
	local function clean(player: Player)
		DataService.update(player, function(data)
			data.critters = Critters.clean(cfg, data.critters)
		end)
	end
	DataService.onLoaded(clean)
	for _, player in Players:GetPlayers() do
		if DataService.isLoaded(player) then
			clean(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return CritterService

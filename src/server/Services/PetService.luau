--!strict
-- Cloud pets (D25 slice B, PLAN.md section 20). The player picks a kind of
-- cloud they own; the save keeps it as `pet` and the player attribute
-- "PetCloud" ("CottonCandy:Golden") tells every client what to draw. Cosmetic
-- only: a pet changes no reward, catch or price.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pets = require(Shared:WaitForChild("Pets"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local PetService = {}

local limiter = RateLimiter.new(2, 4) -- pet changes per second per player, burst

type Result = { ok: boolean, reason: string? }

local function show(player: Player)
	local data = DataService.read(player)
	player:SetAttribute("PetCloud", if data then data.pet else nil)
end

local function onSetPet(player: Player, kind: any): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local chosen, reason = false, nil
	local written = DataService.update(player, function(data)
		chosen, reason = Pets.choose(data :: any, kind)
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if not chosen then
		return { ok = false, reason = reason }
	end
	show(player)
	if type(kind) == "string" then
		Telemetry.event(player, "Pet_" .. kind)
	end
	return { ok = true }
end

function PetService.start()
	local setPet = Remotes.get("SetPet") :: RemoteFunction
	setPet.OnServerInvoke = onSetPet
	-- loading already dropped a pet the save no longer owns (DataSchema repair)
	DataService.onLoaded(show)
	for _, player in Players:GetPlayers() do
		if DataService.isLoaded(player) then
			show(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return PetService

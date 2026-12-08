--!strict
-- Player settings (D27 S3): the sound button (0 all on, 1 effects only, 2 off,
-- saved in `settings.sound`) and, since S4, the Nimbus tips already heard
-- (`tips`). Both follow the player to every server. The client plays the sound
-- and shows the tips; the server only stores the choices.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Nimbus = require(Shared:WaitForChild("Nimbus"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local DataService = require(script.Parent:WaitForChild("DataService"))

local SettingsService = {}

local limiter = RateLimiter.new(3, 6) -- setting changes per second per player, burst

type Result = { ok: boolean, reason: string?, mode: number? }

local function onSetSound(player: Player, mode: any): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	if mode ~= 0 and mode ~= 1 and mode ~= 2 then
		return { ok = false, reason = "bad_mode" }
	end
	local written = DataService.update(player, function(data)
		data.settings.sound = mode
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	return { ok = true, mode = mode }
end

local function onSeenTip(player: Player, tipId: any)
	if not DataService.isLoaded(player) or not Nimbus.isTip(tipId) then
		return
	end
	if not limiter:allow(player, os.clock()) then
		return
	end
	DataService.update(player, function(data)
		data.tips[tipId] = true
	end)
end

function SettingsService.start()
	local setSound = Remotes.get("SetSound") :: RemoteFunction
	setSound.OnServerInvoke = onSetSound
	local seenTip = Remotes.get("SeenTip") :: RemoteEvent
	seenTip.OnServerEvent:Connect(onSeenTip)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return SettingsService

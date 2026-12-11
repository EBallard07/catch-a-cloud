--!strict
-- The player's paid luck as the server last said (D7), for the odds the
-- Cloud Book and the catch window show. Display only: the server rolls.
-- Like ViewStore, this is the only BoostFeed listener and hands the latest
-- value to screens that subscribe late.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

local BoostStore = {}

export type State = {
	paidLuck: number,
	serverLuckUntil: number?,
	serverLuckBy: string?,
	owned: { [string]: boolean },
	luckOffered: boolean,
}

local latest: State = { paidLuck = 1, serverLuckUntil = nil, owned = {}, luckOffered = false }
local listeners: { (State) -> () } = {}
local chestListeners: { (number, number) -> () } = {}

local feed = Remotes.get("BoostFeed") :: RemoteEvent
feed.OnClientEvent:Connect(function(state: any)
	if type(state) ~= "table" then
		return
	end
	-- the VIP daily chest is news, not state
	if type(state.chest) == "table" then
		local sunbeams, fluff = tonumber(state.chest.sunbeams) or 0, tonumber(state.chest.fluff) or 0
		for _, listener in chestListeners do
			task.spawn(listener, sunbeams, fluff)
		end
		return
	end
	local luck = state.paidLuck
	latest = {
		paidLuck = if type(luck) == "number" and luck == luck then math.max(1, luck) else 1,
		serverLuckUntil = if type(state.serverLuckUntil) == "number" then state.serverLuckUntil else nil,
		serverLuckBy = if type(state.serverLuckBy) == "string"
			then string.sub(state.serverLuckBy, 1, 40)
			else nil,
		owned = if type(state.owned) == "table" then state.owned else {},
		luckOffered = state.luckOffered == true,
	}
	for _, listener in listeners do
		task.spawn(listener, latest)
	end
end)

function BoostStore.onChanged(listener: (State) -> ())
	table.insert(listeners, listener)
	task.spawn(listener, latest)
end

-- Called with (sunbeams, fluff) when the VIP daily chest is given.
function BoostStore.onChest(listener: (number, number) -> ())
	table.insert(chestListeners, listener)
end

function BoostStore.get(): State
	return latest
end

return BoostStore

--!strict
-- The player's latest data view, shared by every client screen (D34 phone
-- pass). The server sends the view once when the save loads, and Roblox hands
-- events fired before anyone listens to the first listener only, so screens
-- that started listening later (the portal card, the shop) missed it and drew
-- blank until something changed. This is now the only DataChanged listener:
-- it keeps the latest view and gives it to every screen, at once to one that
-- subscribes late.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

local ViewStore = {}

local latest: any = nil
local listeners: { (any) -> () } = {}

local dataChanged = Remotes.get("DataChanged") :: RemoteEvent
dataChanged.OnClientEvent:Connect(function(view: any)
	latest = view
	for _, listener in listeners do
		task.spawn(listener, view) -- one screen's error never stops the others
	end
end)

-- Calls `listener` with every new view, and right away with the latest one
-- if the save has already loaded.
function ViewStore.onChanged(listener: (any) -> ())
	table.insert(listeners, listener)
	if latest ~= nil then
		task.spawn(listener, latest)
	end
end

-- The latest view, or nil before the save loads.
function ViewStore.get(): any
	return latest
end

return ViewStore

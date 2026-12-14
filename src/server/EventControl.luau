--!strict
-- Which timed events run on their own schedule (see Shared/GameEvents). The
-- Dev panel turns schedules off and on; StormService, CloudService and
-- PlazaService ask here before starting a scheduled event. Each switch is
-- mirrored to a Workspace attribute so the Dev panel can show it. Nothing is
-- saved: a new server starts with every schedule on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameEvents = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameEvents"))

local EventControl = {}

local switches = GameEvents.switches()
local listeners: { [string]: { (boolean) -> () } } = {}

for id, on in switches do
	Workspace:SetAttribute(GameEvents.attribute(id), on)
end

-- Is `id`'s schedule on? Unknown ids are always on.
function EventControl.isAuto(id: string): boolean
	return switches[id] ~= false
end

function EventControl.setAuto(id: string, on: boolean)
	if switches[id] == nil or switches[id] == on then
		return
	end
	switches[id] = on
	Workspace:SetAttribute(GameEvents.attribute(id), on)
	for _, listener in listeners[id] or {} do
		task.spawn(listener, on)
	end
end

-- Calls `listener(on)` whenever `id`'s schedule is switched.
function EventControl.onChanged(id: string, listener: (boolean) -> ())
	listeners[id] = listeners[id] or {}
	table.insert(listeners[id], listener)
end

return EventControl

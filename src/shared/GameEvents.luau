--!strict
-- The timed events a developer can drive from the Dev panel (Emile,
-- 2026-12-14: "There should be a dev command that controls all in-game
-- events"). Pure Luau so the rules are tested; DevService checks access and
-- the server's EventControl keeps the switches.
--
-- Every event has a schedule that is on by default. A developer can:
--   start: run it now (a storm, a Golden or Rainbow cloud, a puddle round)
--   stop:  end what is running now
--   off:   pause its schedule, so it never starts on its own
--   on:    resume its schedule
-- `id` "All" applies the action to every event. Nothing is saved: a new
-- server always starts with every schedule on.

local GameEvents = {}

export type Event = { id: string, label: string }
export type Action = "start" | "stop" | "on" | "off"

GameEvents.All = "All"

-- In the order the Dev panel shows them.
GameEvents.List = {
	{ id = "Storm", label = "Storm King" },
	{ id = "Golden", label = "Golden clouds" },
	{ id = "Rainbow", label = "Rainbow clouds" },
	{ id = "Puddle", label = "Puddle Hop round" },
} :: { Event }

local ACTIONS: { [string]: boolean } = { start = true, stop = true, on = true, off = true }

-- The Workspace attribute that tells clients (the Dev panel) whether an
-- event's schedule is on.
function GameEvents.attribute(id: string): string
	return "EventAuto_" .. id
end

function GameEvents.isEvent(id: any): boolean
	if type(id) ~= "string" then
		return false
	end
	for _, e in GameEvents.List do
		if e.id == id then
			return true
		end
	end
	return false
end

-- Checks a Dev panel request `{ id = ..., action = ... }`. Returns the event
-- ids it covers and the action, or nil and why.
function GameEvents.parse(arg: any): ({ string }?, Action | string)
	if type(arg) ~= "table" then
		return nil, "bad_request"
	end
	local id, action = arg.id, arg.action
	if type(action) ~= "string" or not ACTIONS[action] then
		return nil, "bad_action"
	end
	if id == GameEvents.All then
		local ids = {}
		for _, e in GameEvents.List do
			table.insert(ids, e.id)
		end
		return ids, action :: Action
	end
	if not GameEvents.isEvent(id) then
		return nil, "no_event"
	end
	return { id :: string }, action :: Action
end

-- A fresh set of schedule switches: every event on.
function GameEvents.switches(): { [string]: boolean }
	local out = {}
	for _, e in GameEvents.List do
		out[e.id] = true
	end
	return out
end

-- The label shown for an event, or its id.
function GameEvents.label(id: string): string
	if id == GameEvents.All then
		return "All events"
	end
	for _, e in GameEvents.List do
		if e.id == id then
			return e.label
		end
	end
	return id
end

return GameEvents

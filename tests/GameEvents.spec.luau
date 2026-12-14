--!strict
-- The Dev panel's event controls (Emile, 2026-12-14: "a dev command that
-- controls all in-game events").
local GameEvents = require("../src/shared/GameEvents")
local VariantConfig = require("../src/shared/Config/VariantConfig")

local tests = {}

tests["GameEvents: every event and action parses, junk is refused"] = function()
	for _, e in GameEvents.List do
		for _, action in { "start", "stop", "on", "off" } do
			local ids, got = GameEvents.parse({ id = e.id, action = action })
			assert(ids and #ids == 1 and ids[1] == e.id and got == action, e.id .. " " .. action)
		end
	end
	assert(GameEvents.parse(nil) == nil, "nil was accepted")
	assert(GameEvents.parse("Storm") == nil, "a bare string was accepted")
	assert(GameEvents.parse({ id = "Storm", action = "explode" }) == nil, "a bad action was accepted")
	assert(GameEvents.parse({ id = "Meteor", action = "start" }) == nil, "an unknown event was accepted")
	assert(GameEvents.parse({ id = 1, action = "start" }) == nil, "a number id was accepted")
end

tests["GameEvents: All covers every event"] = function()
	local ids = GameEvents.parse({ id = GameEvents.All, action = "off" })
	assert(ids and #ids == #GameEvents.List, "All missed an event")
end

tests["GameEvents: schedules start on and every cloud variant is an event"] = function()
	local switches = GameEvents.switches()
	for _, e in GameEvents.List do
		assert(switches[e.id] == true, e.id .. " starts off")
	end
	for id in VariantConfig.Variants do
		assert(GameEvents.isEvent(id), "variant " .. id .. " has no dev control")
	end
	assert(GameEvents.label("Storm") == "Storm King", "label")
	assert(GameEvents.attribute("Storm") == "EventAuto_Storm", "attribute")
end

return tests

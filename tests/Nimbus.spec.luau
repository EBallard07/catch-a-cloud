-- Gate tests for D27 S4 (PLAN.md section 22): Nimbus tips and the `tips` save field.
local Nimbus = require("../src/shared/Nimbus")
local DataSchema = require("../src/shared/DataSchema")

local tests = {}

tests["Nimbus: a tip is said once, then never again"] = function()
	local seen = {}
	assert(Nimbus.tipFor(seen, "firstCatch") == "firstCatch")
	seen.firstCatch = true
	assert(Nimbus.tipFor(seen, "firstCatch") == nil, "repeated a tip")
	assert(Nimbus.tipFor(seen, "notATip") == nil, "unknown tip said")
end

tests["Nimbus: tapping replays only heard tips, in order, wrapping round"] = function()
	local id, i = Nimbus.replay({}, 0)
	assert(id == nil and i == 0, "replayed with nothing heard")
	local seen = { hello = true, firstPlant = true }
	local a, ia = Nimbus.replay(seen, 0)
	assert(a == "hello", "first replay " .. tostring(a))
	local b, ib = Nimbus.replay(seen, ia)
	assert(b == "firstPlant", "second replay " .. tostring(b))
	local c = Nimbus.replay(seen, ib)
	assert(c == "hello", "did not wrap")
end

tests["Nimbus: every tip is short, unique and readable"] = function()
	local ids = {}
	for _, tip in Nimbus.TIPS do
		assert(not ids[tip.id], "duplicate " .. tip.id)
		ids[tip.id] = true
		assert(#tip.id <= 32, "id too long for the save")
		assert(#tip.text <= 70, "tip too long for a young reader: " .. tip.id)
	end
	assert(#Nimbus.TIPS <= 32, "too many tips for the save cap")
	assert(Nimbus.cheer(0) == Nimbus.CHEERS[1])
	assert(Nimbus.cheer(0.9999) == Nimbus.CHEERS[#Nimbus.CHEERS])
end

tests["Tips save: new saves start empty; junk entries are dropped, not fatal"] = function()
	local data = DataSchema.template()
	assert(type(data.tips) == "table" and next(data.tips) == nil)
	assert(DataSchema.validate(data))

	local old = DataSchema.template()
	old.tips = nil :: any
	local loaded = DataSchema.load(old)
	assert(loaded and type(loaded.tips) == "table", "missing tips not added")

	local junk = DataSchema.template()
	junk.tips = { hello = true, bad = 5, [7] = true, [string.rep("x", 40)] = true } :: any
	local fixed, err = DataSchema.load(junk)
	assert(fixed, "rejected: " .. tostring(err))
	assert(fixed.tips.hello == true, "good tip lost")
	assert(fixed.tips.bad == nil and fixed.tips[7] == nil, "junk kept")

	local wrong = DataSchema.template()
	wrong.tips = "nope" :: any
	local w = DataSchema.load(wrong)
	assert(w and type(w.tips) == "table", "non-table tips not repaired")
	assert(DataSchema.view(data).tips ~= nil, "view lacks tips")
end

return tests

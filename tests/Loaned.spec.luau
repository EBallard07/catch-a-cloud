--!strict
-- Clouds out on loan (D31 S5): Loaned keeps a set of borrowed uids per save
-- table, so pens, trades and gifts can skip them until they float home.
local Loaned = require("../src/server/Loaned")

local tests = {}

tests["a save with no loans has an empty, frozen set"] = function()
	local set = Loaned.of({})
	assert(next(set) == nil, "a fresh save had loans")
	assert(table.isfrozen(set), "the empty set can be changed by a caller")
end

tests["mark and clear one uid"] = function()
	local data = {}
	Loaned.mark(data, "7")
	assert(Loaned.of(data)["7"] == true, "the marked uid was not loaned")
	Loaned.clear(data, "7")
	assert(Loaned.of(data)["7"] == nil, "the cleared uid was still loaned")
end

tests["two saves keep their loans apart"] = function()
	local a, b = {}, {}
	Loaned.mark(a, "1")
	Loaned.mark(b, "2")
	assert(Loaned.of(a)["1"] and not Loaned.of(a)["2"], "save a saw save b's loan")
	assert(Loaned.of(b)["2"] and not Loaned.of(b)["1"], "save b saw save a's loan")
end

tests["clearing a uid that was never marked is harmless"] = function()
	local data = {}
	Loaned.clear(data, "9")
	Loaned.mark(data, "3")
	Loaned.clear(data, "9")
	assert(Loaned.of(data)["3"] == true, "clearing another uid removed a loan")
	assert(Loaned.of(data)["9"] == nil, "a uid that was never marked became loaned")
end

tests["the same uid marked twice clears in one go"] = function()
	local data = {}
	Loaned.mark(data, "4")
	Loaned.mark(data, "4")
	Loaned.clear(data, "4")
	assert(Loaned.of(data)["4"] == nil, "a doubly marked uid stayed loaned")
end

return tests

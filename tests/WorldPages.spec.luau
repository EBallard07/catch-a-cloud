-- Gate tests for D25 slice A2 (PLAN.md section 20): one Cloud Book page per
-- world, a page bonus that pays once, old full books, and world quests.
local Variants = require("../src/shared/Variants")
local VariantConfig = require("../src/shared/Config/VariantConfig")
local Worlds = require("../src/shared/Worlds")
local WorldConfig = require("../src/shared/Config/WorldConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local DataSchema = require("../src/shared/DataSchema")
local Quests = require("../src/shared/Quests")
local ActivityConfig = require("../src/shared/Config/ActivityConfig")

local vcfg = VariantConfig :: any
local qcfg = ActivityConfig.Quests :: any
local tests = {}

local function page(worldId: string): { string }
	return Variants.bookEntries(vcfg, Worlds.cloudTypesIn(CloudTypes :: any, worldId))
end

local function fill(book: { [string]: number }, entries: { string })
	for _, key in entries do
		book[key] = 1
	end
end

local function eligibleFor(data: any): Quests.Eligible
	return function(def)
		return def.world == nil or Worlds.isOpen(WorldConfig :: any, data, def.world)
	end
end

local function always(): number
	return 0
end

tests["Book pages: one per world, every type in every column"] = function()
	assert(#page("Meadow") == 9, "Meadow has 3 types x 3 columns")
	assert(#page("CandySky") == 6, "Candy Sky has 2 types x 3 columns")
	assert(#page("StarryNight") == 6, "Starry Night has 2 types x 3 columns")
	-- the shared copy in DataSchema (used to repair saves) must agree
	local pages = DataSchema.bookPageEntries()
	for _, worldId in WorldConfig.Order do
		local a, b = page(worldId), pages[worldId]
		table.sort(a)
		table.sort(b)
		assert(#a == #b, worldId .. " page sizes agree")
		for i in a do
			assert(a[i] == b[i], worldId .. " entry " .. a[i])
		end
	end
end

tests["Book pages: DataSchema knows each type's world"] = function()
	for id, def in CloudTypes do
		assert(DataSchema.WORLD[id] == def.world, id .. " world matches CloudTypes")
	end
end

tests["Book pages: the last entry of a page pays the page bonus once"] = function()
	local entries = page("CandySky")
	local book = {}
	fill(book, entries)
	local last = entries[#entries]
	book[last] = nil
	local bonus, isNew, complete = Variants.bookReward(vcfg, book, last, entries, false)
	assert(isNew and complete, "finishes the page")
	assert(bonus == Variants.bookBonus(vcfg, last) + vcfg.BookCompleteBonus, "entry plus page bonus")
	-- a page already marked done never pays the page bonus again
	bonus, isNew, complete = Variants.bookReward(vcfg, book, last, entries, true)
	assert(isNew and not complete, "new entry, page already done")
	assert(bonus == Variants.bookBonus(vcfg, last), "only the entry bonus")
end

tests["Book pages: a full Meadow book from before pages is marked done on load"] = function()
	local raw = DataSchema.template() :: any
	raw.bookPages = nil -- saved before D25 A2
	fill(raw.book, page("Meadow"))
	local data = assert(DataSchema.load(raw))
	assert(data.bookPages.Meadow == true, "Meadow done")
	assert(data.bookPages.CandySky == nil, "Candy Sky not done")
	-- so no Meadow catch can pay the page bonus again
	local key = page("Meadow")[1]
	local bonus = Variants.bookReward(vcfg, data.book, key, page("Meadow"), data.bookPages.Meadow)
	assert(bonus == 0, "already caught: nothing")
end

tests["Book pages: a part-filled book is not marked done"] = function()
	local raw = DataSchema.template() :: any
	raw.bookPages = nil
	local entries = page("Meadow")
	fill(raw.book, entries)
	raw.book[entries[1]] = 0
	local data = assert(DataSchema.load(raw))
	assert(data.bookPages.Meadow == nil, "Meadow not done")
end

tests["Book pages: a broken bookPages field is refused"] = function()
	local raw = DataSchema.template() :: any
	raw.bookPages = { Meadow = "yes" }
	local data, why = DataSchema.load(raw)
	assert(data == nil and why == "bad_book_pages", "refused: " .. tostring(why))
end

tests["World quests: never offered while the world is shut"] = function()
	local data = DataSchema.template()
	for _ = 1, 50 do
		local active = {}
		Quests.fill(qcfg, active, math.random, nil, eligibleFor(data))
		for _, entry in active do
			local def = assert(Quests.def(qcfg, entry.id))
			assert(def.world == nil, "offered " .. def.id .. " with its world shut")
		end
	end
end

tests["World quests: offered once the world is open"] = function()
	local data = DataSchema.template()
	data.worlds.CandySky = true
	local seen = false
	for _ = 1, 200 do
		local active = {}
		Quests.fill(qcfg, active, math.random, nil, eligibleFor(data))
		for _, entry in active do
			local def = assert(Quests.def(qcfg, entry.id))
			assert(def.world ~= "StarryNight", "Starry Night is still shut")
			if def.id == "catchCandy" then
				seen = true
			end
		end
	end
	assert(seen, "the Candy Sky quest came up")
end

tests["World quests: a saved quest for a shut world is cleaned out and replaced"] = function()
	local data = DataSchema.template()
	local active = Quests.clean(qcfg, {
		{ id = "catchStar", progress = 1 },
		{ id = "catchAny", progress = 2 },
	}, eligibleFor(data))
	assert(#active == 1 and active[1].id == "catchAny", "only the Meadow quest stays")
	Quests.fill(qcfg, active, always, nil, eligibleFor(data))
	assert(#active == qcfg.ActiveCount, "topped back up")
end

tests["World quests: each names a real world and a cloud type from it"] = function()
	local n = 0
	for _, def in qcfg.Pool do
		if def.world then
			n += 1
			assert(WorldConfig.Worlds[def.world], def.id .. " world exists")
			local cloud = def.cloudType and CloudTypes[def.cloudType]
			assert(cloud and cloud.world == def.world, def.id .. " cloud lives in its world")
		end
	end
	assert(n >= 2, "at least one quest per Sky World")
end

return tests

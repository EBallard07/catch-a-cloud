-- Gate tests for D23 (PLAN.md section 18): Golden and Rainbow clouds, the Cloud
-- Book and the save changes that hold it.
local Variants = require("../src/shared/Variants")
local VariantConfig = require("../src/shared/Config/VariantConfig")
local DataSchema = require("../src/shared/DataSchema")

local cfg = VariantConfig :: any
local ENTRIES = Variants.bookEntries(cfg, { "Sunny", "Rainy", "Windy" }) -- the Meadow page

local tests = {}

tests["Variants: the book has every type in every column"] = function()
	assert(#ENTRIES == 9, "expected 9 entries, got " .. #ENTRIES)
	assert(table.find(ENTRIES, "Sunny:Normal") and table.find(ENTRIES, "Windy:Rainbow"), "missing entries")
	assert(Variants.bookKey("Rainy", nil) == "Rainy:Normal", "normal key")
	assert(Variants.bookKey("Rainy", "Golden") == "Rainy:Golden", "golden key")
end

tests["Variants: rare clouds pay more fluff, junk pays normal"] = function()
	assert(Variants.fluffMultiplier(cfg, nil) == 1, "normal")
	assert(Variants.fluffMultiplier(cfg, "Golden") == cfg.Variants.Golden.fluffMultiplier, "golden")
	assert(Variants.fluffMultiplier(cfg, "Rainbow") == cfg.Variants.Rainbow.fluffMultiplier, "rainbow")
	assert(Variants.fluffMultiplier(cfg, "Diamond") == 1, "unknown variant paid extra")
	assert(Variants.isVariant(cfg, "Golden") and not Variants.isVariant(cfg, "Normal"), "isVariant")
end

tests["Variants: a new book entry pays once, a repeat pays nothing"] = function()
	local book = {}
	local bonus, isNew, complete = Variants.bookReward(cfg, book, "Sunny:Golden", ENTRIES)
	assert(isNew and not complete and bonus == cfg.Variants.Golden.bookBonus, "first golden")
	book["Sunny:Golden"] = 1
	bonus, isNew = Variants.bookReward(cfg, book, "Sunny:Golden", ENTRIES)
	assert(bonus == 0 and not isNew, "repeat paid")
	bonus = Variants.bookReward(cfg, book, "Rainy:Normal", ENTRIES)
	assert(bonus == cfg.NormalBookBonus, "normal bonus")
end

tests["Variants: the last entry pays the completion bonus once"] = function()
	local book = {}
	for _, entry in ENTRIES do
		book[entry] = 1
	end
	book["Windy:Rainbow"] = nil
	local bonus, isNew, complete = Variants.bookReward(cfg, book, "Windy:Rainbow", ENTRIES)
	assert(isNew and complete, "should complete")
	assert(bonus == cfg.Variants.Rainbow.bookBonus + cfg.BookCompleteBonus, "completion bonus")
	book["Windy:Rainbow"] = 1
	bonus, _, complete = Variants.bookReward(cfg, book, "Windy:Rainbow", ENTRIES)
	assert(bonus == 0 and not complete, "completion paid twice")
end

tests["Variants: never picks a starter or a cloud that already has a variant"] = function()
	local clouds = {
		{ id = "1", isStarter = true },
		{ id = "2", isStarter = false, variant = "Golden" },
		{ id = "3", isStarter = false },
		{ id = "4", isStarter = false },
	}
	for i = 0, 9 do
		local id = Variants.pickCloud(clouds, i / 10)
		assert(id == "3" or id == "4", "picked " .. tostring(id))
	end
	assert(Variants.pickCloud({ { id = "1", isStarter = true } }, 0.5) == nil, "picked a starter")
	assert(Variants.countActive(clouds, "Golden") == 1, "count")
end

tests["Variants: waits stay inside the jitter band"] = function()
	for _, roll in { 0, 0.5, 0.999, -1, 2 } do
		local wait = Variants.nextWait(100, 0.3, roll)
		assert(wait >= 70 and wait <= 130, "wait out of band: " .. wait)
	end
end

tests["DataSchema: old saves gain an empty Cloud Book"] = function()
	local raw = DataSchema.template()
	raw.book = nil
	local data = assert(DataSchema.load(raw))
	assert(type(data.book) == "table" and next(data.book) == nil, "book not added")
	assert(DataSchema.view(data).book ~= data.book, "view shares the book table")
end

tests["DataSchema: rejects a broken book or cloud variant"] = function()
	local raw = DataSchema.template()
	raw.book = { [5] = 1 }
	assert(DataSchema.load(raw) == nil, "number key accepted")
	raw = DataSchema.template()
	raw.book = { ["Sunny:Normal"] = "lots" }
	assert(DataSchema.load(raw) == nil, "text count accepted")
	raw = DataSchema.template()
	raw.clouds["1"] = { type = "Sunny", caughtAt = 0, variant = "Diamond" }
	raw.nextCloudUid = 2
	assert(DataSchema.load(raw) == nil, "unknown variant accepted")
	raw = DataSchema.template()
	raw.book = { ["Sunny:Normal"] = -3.5 }
	local data = assert(DataSchema.load(raw))
	assert(data.book["Sunny:Normal"] == 0, "negative count not repaired")
end

tests["DataSchema: addCloud keeps the variant and refuses unknown ones"] = function()
	local data = DataSchema.template()
	local uid = assert(DataSchema.addCloud(data, "Sunny", 1, 10, "Rainbow"))
	assert(data.clouds[uid].variant == "Rainbow", "variant lost")
	assert(DataSchema.addCloud(data, "Sunny", 1, 10, "Diamond") == nil, "unknown variant added")
	assert(DataSchema.validate(data), "data with a variant is invalid")
end

return tests

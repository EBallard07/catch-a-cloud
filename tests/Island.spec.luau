-- Gate tests for D27 S5 (PLAN.md section 22): island levels, decor and the Island Score.
local Island = require("../src/shared/Island")
local IslandConfig = require("../src/shared/Config/IslandConfig")
local DecorConfig = require("../src/shared/Config/DecorConfig")
local DataSchema = require("../src/shared/DataSchema")
local Intro = require("../src/shared/Intro")

local tests = {}

local function rich(): any
	local data = DataSchema.template()
	data.currency = 1e6
	data.fluff = 1e6
	data.stats.catches.Sunny = 1000
	return data
end

tests["Island: levels rise in cost, slots and catches; level 10 is the top"] = function()
	assert(#IslandConfig.Levels == IslandConfig.MaxLevel)
	for i = 2, IslandConfig.MaxLevel do
		local a, b = IslandConfig.Levels[i - 1], IslandConfig.Levels[i]
		assert(b.sunbeams > a.sunbeams and b.catches > a.catches and b.slots > a.slots, "level " .. i)
		assert(b.fluff >= a.fluff)
	end
	local data = rich()
	for _ = 1, 20 do
		Island.levelUp(data, IslandConfig)
	end
	assert(data.island.level == 10)
	local ok, why = Island.levelUp(data, IslandConfig)
	assert(not ok and why == "max_level")
end

tests["Island: a level up checks catches, Sunbeams and fluff and changes nothing when refused"] = function()
	local data = DataSchema.template()
	data.currency = 1000
	local ok, why = Island.levelUp(data, IslandConfig)
	assert(not ok and why == "catches", tostring(why))
	assert(data.currency == 1000 and data.island.level == 1, "refused level up changed the save")
	data.stats.catches.Sunny = 3
	data.currency = 10
	ok, why = Island.levelUp(data, IslandConfig)
	assert(not ok and why == "sunbeams")
	data.currency = IslandConfig.Levels[2].sunbeams
	assert(Island.levelUp(data, IslandConfig))
	assert(data.island.level == 2 and data.currency == 0)
end

tests["Island: the guided opening pays for level 2"] = function()
	local intro = 0
	for _, step in Intro.STEPS do
		if step.id ~= "island" then
			intro += step.reward
		end
	end
	local two = IslandConfig.Levels[2]
	assert(intro >= two.sunbeams, "intro pays " .. intro .. ", level 2 costs " .. two.sunbeams)
	assert(two.fluff == 0 and two.catches <= 4)
	assert(Intro.STEPS[#Intro.STEPS].id == "island", "the intro ends by growing the island")
end

tests["Island: decor is bought, placed as often as owned, and cleared"] = function()
	local data = rich()
	assert(not Island.place(data, 1, "Lamp", IslandConfig, DecorConfig), "placed an unowned item")
	assert(Island.buy(data, "Lamp", DecorConfig))
	assert(data.island.items.Lamp == 1)
	assert(Island.place(data, 1, "Lamp", IslandConfig, DecorConfig))
	local ok, why = Island.place(data, 2, "Lamp", IslandConfig, DecorConfig)
	assert(not ok and why == "none_left", "placed one lamp twice")
	ok, why = Island.place(data, 3, "Lamp", IslandConfig, DecorConfig)
	assert(not ok and why == "bad_slot", "slot above the level's count")
	assert(not Island.buy(data, "NotAThing", DecorConfig))
	assert(Island.place(data, 1, nil, IslandConfig, DecorConfig))
	assert(data.island.decor["1"] == nil)
	local poor = DataSchema.template()
	assert(not Island.buy(poor, "Lamp", DecorConfig), "bought without Sunbeams")
end

tests["Island: score counts level, decor, book entries and hearts"] = function()
	local data = rich()
	Island.buy(data, "Fountain", DecorConfig)
	Island.place(data, 1, "Fountain", IslandConfig, DecorConfig)
	data.book["Sunny:Normal"] = 3
	data.book["Rainy:Normal"] = 1
	data.island.hearts = 7
	local want = 1 * IslandConfig.LevelPoints
		+ DecorConfig.Items.Fountain.points
		+ 2 * IslandConfig.BookPoints
		+ 7
	assert(Island.score(data, IslandConfig, DecorConfig) == want)
end

tests["Island: the grown land stays inside the streaming part budget"] = function()
	local blobs = (IslandConfig.MaxLevel - 1) * IslandConfig.BlobsPerLevel * 2 -- land and rock each
	local extras = 2 + 2 + 1 + 1 + 8 -- pond, tier, bridge, palace, towers and roofs
	assert(blobs + extras <= IslandConfig.MaxGrowthParts, "growth parts " .. (blobs + extras))
end

tests["Island save: new saves start at level 1; broken islands are repaired, never fatal"] = function()
	local fresh = DataSchema.template()
	assert(fresh.island.level == 1 and fresh.island.hearts == 0)
	assert(DataSchema.validate(fresh))
	local old = DataSchema.template()
	old.island = nil :: any
	local o = DataSchema.load(old)
	assert(o and o.island.level == 1, "missing island not added")

	local broken = DataSchema.template()
	broken.island = {
		level = 99.5,
		hearts = -4,
		items = { Lamp = 2, Junk = 5, Fountain = 1e9 },
		decor = { ["1"] = "Lamp", ["2"] = "Lamp", ["3"] = "Lamp", ["50"] = "Fountain", x = "Lamp" },
	} :: any
	local b, err = DataSchema.load(broken)
	assert(b, "rejected: " .. tostring(err))
	assert(b.island.level == 10 and b.island.hearts == 0)
	assert(b.island.items.Junk == nil and b.island.items.Fountain == DecorConfig.MaxOwned)
	local lamps = Island.placedCount(b.island, "Lamp")
	assert(lamps == 2, "more lamps placed than owned: " .. lamps)
	assert(b.island.decor["50"] == nil and b.island.decor.x == nil, "bad slots kept")

	local wrong = DataSchema.template()
	wrong.island = "nope" :: any
	local w = DataSchema.load(wrong)
	assert(w and w.island.level == 1)
	assert(DataSchema.view(fresh).island ~= nil, "view lacks island")
end

return tests

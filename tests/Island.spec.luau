-- Gate tests for D27 S5 (PLAN.md section 22): island levels, decor and the Island Score.
local Island = require("../src/shared/Island")
local IslandConfig = require("../src/shared/Config/IslandConfig")
local DecorConfig = require("../src/shared/Config/DecorConfig")
local Transfer = require("../src/shared/Transfer")
local DataSchema = require("../src/shared/DataSchema")
local Intro = require("../src/shared/Intro")
local DecorShapes = require("../src/shared/DecorShapes")

local tests = {}

local function rich(): any
	local data = DataSchema.template()
	data.currency = 1e8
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

tests["Island: D38 the full island stays inside the streaming part budget"] = function()
	-- the core and its rim, then each lobe and its rim: land and rock each
	local land = 2 + IslandConfig.RimBlobs * 2 + #IslandConfig.Lobes * (1 + IslandConfig.LobeRimBlobs) * 2
	local locked = Island.slots(IslandConfig, IslandConfig.MaxLevel) - Island.slots(IslandConfig, 1)
	local fog = locked * 3 + 1 + #IslandConfig.Lobes -- three puffs a slot, a sign a garden (level 1, the most)
	local total = land + fog
	assert(total <= IslandConfig.MaxGrowthParts, "growth parts " .. total)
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
	assert(
		b.island.items.Junk == nil and b.island.items.Fountain == DecorConfig.MaxOwned + Transfer.REFUND_ROOM
	)
	local lamps = Island.placedCount(b.island, "Lamp")
	assert(lamps == 2, "more lamps placed than owned: " .. lamps)
	assert(b.island.decor["50"] == nil and b.island.decor.x == nil, "bad slots kept")

	local wrong = DataSchema.template()
	wrong.island = "nope" :: any
	local w = DataSchema.load(wrong)
	assert(w and w.island.level == 1)
	assert(DataSchema.view(fresh).island ~= nil, "view lacks island")
end

local function slotXY(n: number): (number, number, number)
	return Island.slotOffset(IslandConfig, n)
end

tests["Island slots: D49 every garden slot sits on the land, its decor clear of the edge"] = function()
	assert(IslandConfig.FullRadius * 2 >= 220, "the home is smaller than a Sky World top")
	local land = Island.landSpots(IslandConfig, 0, 0, 0, 1, 0)
	for n = 3, Island.slots(IslandConfig, IslandConfig.MaxLevel) do
		local reach = IslandConfig.MaxDecorReach * Island.slotScale(IslandConfig, n)
		local out, across = slotXY(n)
		local inside = false
		for _, c in land do
			if math.sqrt((out - c.x) ^ 2 + (across - c.z) ^ 2) + reach <= c.r then
				inside = true
			end
		end
		assert(inside, ("slot %d at %.0f, %.0f hangs off the land"):format(n, out, across))
	end
end

tests["Island slots: D49 decor spreads over all five gardens, from level 2"] = function()
	local seen = {}
	for n = 3, Island.slots(IslandConfig, IslandConfig.MaxLevel) do
		local _, _, garden = slotXY(n)
		seen[garden] = (seen[garden] or 0) + 1
	end
	for g = 1, 1 + #IslandConfig.Lobes do
		assert((seen[g] or 0) >= 4, "garden " .. g .. " has " .. tostring(seen[g]) .. " slots")
	end
	local _, _, g3 = slotXY(3)
	local _, _, g4 = slotXY(4)
	assert(Island.slots(IslandConfig, 2) >= 4 and g3 ~= g4, "level 2 decor sits in one garden")
end

tests["Island slots: far enough apart that decor never overlaps"] = function()
	local maxSlots = Island.slots(IslandConfig, IslandConfig.MaxLevel)
	for a = 1, maxSlots do
		for b = a + 1, maxSlots do
			local ax, ay = slotXY(a)
			local bx, by = slotXY(b)
			local need = IslandConfig.MaxDecorReach
				* (Island.slotScale(IslandConfig, a) + Island.slotScale(IslandConfig, b))
			if a <= 2 and b <= 2 then
				need = 9 -- the two home top slots keep the small items
			end
			local gap = math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
			assert(gap >= need, ("slots %d and %d only %.1f apart"):format(a, b, gap))
		end
	end
end

tests["Island slots: the home top slots miss the plots, spawn pad and sign"] = function()
	-- {outward, right, half width} of each thing on the home top (measured in Studio)
	local things = {
		{ 3, -7, 2.75 },
		{ 3, 0, 2.75 },
		{ 3, 7, 2.75 },
		{ 10, -7, 2.75 },
		{ 10, 0, 2.75 },
		{ 10, 7, 2.75 },
		{ -9, 0, 3 }, -- spawn pad
		{ -9, -5, 0.6 }, -- sign post
	}
	for n = 1, 2 do
		local out, across = slotXY(n)
		assert(math.sqrt(out ^ 2 + across ^ 2) <= 14, "top slot near the edge")
		for _, t in things do
			local dx = math.max(0, math.abs(out - t[1]) - t[3])
			local dy = math.max(0, math.abs(across - t[2]) - t[3])
			assert(math.sqrt(dx ^ 2 + dy ^ 2) >= 3, ("top slot %d too close to %d,%d"):format(n, t[1], t[2]))
		end
	end
end

tests["Island: the home top's tree stands clear of every decor slot, plot, pad and castle piece"] = function()
	-- Emile, 2026-12-16: "There is a tree that is in the way of a decor slot".
	-- The place's tree stood at about (-7, 11), on top slot 2 (-7, 12).
	local spot = IslandConfig.TopTreeSpot
	local TREE = 3 -- the tree's canopy reaches about 3 studs from its trunk
	local function far(x: number, y: number, need: number, what: string)
		local gap = math.sqrt((spot.out - x) ^ 2 + (spot.across - y) ^ 2)
		assert(gap >= need, ("the tree is %.1f studs from %s"):format(gap, what))
	end
	far(-7, 12, 9, "its old place on top slot 2")
	for n = 1, Island.slots(IslandConfig, IslandConfig.MaxLevel) do
		local out, across = slotXY(n)
		far(out, across, IslandConfig.MaxDecorReach * Island.slotScale(IslandConfig, n) + TREE, "slot " .. n)
	end
	-- plots 1-7, the visitor pen and lock button, the spawn pad and sign (Studio, 2026-12-16)
	for _, t in
		{
			{ 3, -7 },
			{ 3, 0 },
			{ 3, 7 },
			{ 10, -7 },
			{ 10, 0 },
			{ 10, 7 },
			{ 4.5, 13 },
			{ -3, 6 },
			{ -1.5, -10.5 },
			{ -9, 0 },
			{ -9, -5 },
		}
	do
		far(t[1], t[2], 3 + TREE + 1, ("the thing at %.1f, %.1f"):format(t[1], t[2]))
	end
	-- the starter cloud floats in front of the spawn pad, on the inward side
	assert(spot.out > -9, "the tree stays out of the starter cloud's patch")
	local KingdomConfig = require("../src/shared/Config/KingdomConfig")
	for _, p in KingdomConfig.Pieces do
		if p.d and p.angle then
			local a = math.rad(p.angle)
			far(p.d * math.cos(a), p.d * math.sin(a), 18, "the " .. p.id)
		end
	end
	local d = math.sqrt(spot.out ^ 2 + spot.across ^ 2)
	assert(math.abs(d - KingdomConfig.WallRadius) >= 8, "the tree is on the castle walls")
end

tests["Island features: D51 garden decor stays clear of the castle and its walls"] = function()
	local KingdomConfig = require("../src/shared/Config/KingdomConfig")
	-- rough footprint radius of each free-standing castle piece
	local size = {
		Keep = 16,
		Gatehouse = 12,
		Lookout = 6,
		Stable = 11,
		Moat = 8,
		Drawbridge = 9,
		Terrace = 10,
		Workshop = 9,
	}
	for n = 3, Island.slots(IslandConfig, IslandConfig.MaxLevel) do
		local reach = IslandConfig.MaxDecorReach * Island.slotScale(IslandConfig, n)
		local out, across = slotXY(n)
		local d = math.sqrt(out * out + across * across)
		assert(math.abs(d - KingdomConfig.WallRadius) >= reach + 2, "slot " .. n .. " on the castle walls")
		for _, p in KingdomConfig.Pieces do
			local r = size[p.id]
			if r then
				local a = math.rad(p.angle)
				local px, py = p.d * math.cos(a), p.d * math.sin(a)
				local gap = math.sqrt((out - px) ^ 2 + (across - py) ^ 2)
				assert(gap >= r + reach, ("slot %d sits on the %s (%.1f)"):format(n, p.id, gap))
			end
		end
	end
end

tests["Decor: every item has a shape within the part budget and the slot spacing"] = function()
	for id, item in DecorConfig.Items do
		local shape = DecorShapes.Items[id]
		assert(shape, "no shape for " .. id)
		assert(#shape <= IslandConfig.MaxDecorParts, id .. " has " .. #shape .. " parts")
		assert(
			DecorShapes.reach(shape) <= IslandConfig.MaxDecorReach,
			id .. " reaches " .. DecorShapes.reach(shape)
		)
		assert(type(item.icon) == "string" and #item.icon > 0, id .. " has no icon")
		for _, piece in shape do
			assert(DecorShapes.COLORS[piece.color], id .. " uses unknown colour " .. piece.color)
		end
	end
	for id in DecorShapes.Items do
		assert(DecorConfig.Items[id], "shape without an item: " .. id)
	end
	local worst = Island.slots(IslandConfig, IslandConfig.MaxLevel) * IslandConfig.MaxDecorParts
	assert(worst <= 400, "decor could reach " .. worst .. " parts")
end

tests["Decor: the next empty spot fills from the lowest slot"] = function()
	local data = rich()
	Island.buy(data, "Lamp", DecorConfig)
	Island.buy(data, "Lamp", DecorConfig)
	assert(Island.firstEmptySlot(data.island, IslandConfig) == 1)
	Island.place(data, 1, "Lamp", IslandConfig, DecorConfig)
	assert(Island.firstEmptySlot(data.island, IslandConfig) == 2)
	Island.place(data, 2, "Lamp", IslandConfig, DecorConfig)
	assert(Island.firstEmptySlot(data.island, IslandConfig) == nil, "level 1 has two slots")
end

tests["Floating clouds: the most caught Cloud Book entries, most first, at most the cap"] = function()
	local data = DataSchema.template()
	assert(#Island.floatingClouds(data, 12) == 0)
	data.book["Sunny:Normal"] = 9
	data.book["Rainy:Golden"] = 2
	data.book["Windy:Normal"] = 2
	data.book["Junk"] = 50
	data.book["Moon:Normal"] = 0
	local list = Island.floatingClouds(data, 12)
	assert(#list == 3, "count " .. #list)
	assert(list[1].cloudType == "Sunny" and list[1].variant == "Normal")
	assert(list[2].cloudType == "Rainy" and list[2].variant == "Golden", "ties go by name")
	for i = 1, 20 do
		data.book["T" .. i .. ":Normal"] = 1
	end
	assert(#Island.floatingClouds(data, IslandConfig.FloatingClouds) == IslandConfig.FloatingClouds)
end

tests["Island: every level from 2 builds one building (D37)"] = function()
	local seen = {}
	for level = 1, IslandConfig.MaxLevel do
		local b = Island.buildingAt(IslandConfig, level)
		if level == 1 then
			assert(b == nil, "level 1 builds nothing")
		else
			assert(b, "level " .. level .. " builds something")
			assert(not seen[b.id], b.id .. " appears once")
			seen[b.id] = true
			assert(#b.name > 0 and #b.text > 0 and #b.icon > 0, b.id .. " has a name, icon and text")
			assert(#b.text <= 60, b.id .. "'s text fits the Grow panel")
		end
	end
	assert(
		#Island.buildings(IslandConfig, IslandConfig.MaxLevel) == IslandConfig.MaxLevel - 1,
		"all built at the top"
	)
	assert(#Island.buildings(IslandConfig, 1) == 0, "none at level 1")
	assert(Island.has(IslandConfig, 4, "PenBarn") and not Island.has(IslandConfig, 3, "PenBarn"))
	assert(not Island.has(IslandConfig, 10, "Nope") and not Island.has(IslandConfig, "x", "PenBarn"))
end

return tests

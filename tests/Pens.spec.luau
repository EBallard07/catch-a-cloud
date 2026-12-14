--!strict
-- Cloud pens (D31 S2, PLAN.md section 26): rates, place and clear rules, the
-- hold cap, collecting once, loading, and pacing against island prices.
local Pens = require("../src/shared/Pens")
local PenConfig = require("../src/shared/Config/PenConfig")
local RarityConfig = require("../src/shared/Config/RarityConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local IslandConfig = require("../src/shared/Config/IslandConfig")
local WorldConfig = require("../src/shared/Config/WorldConfig")
local DataSchema = require("../src/shared/DataSchema")

local tests = {}
local ctx: any = { cfg = PenConfig, cloudTypes = CloudTypes, rarity = RarityConfig }
local T0 = 1_800_000_000

local function save(level: number?)
	local d: any = DataSchema.template()
	d.island.level = level or 1
	return d
end

tests["Pens: rate is world base x tier x variant"] = function()
	local meadow = Pens.rate(ctx, { type = "Sunny" })
	assert(meadow == PenConfig.BaseRate.Meadow, "a Common Sunny earns the Meadow base")
	local epicGold = Pens.rate(ctx, { type = "Sunny", variant = "Golden", tier = "Epic" })
	assert(
		epicGold
			== PenConfig.BaseRate.Meadow * PenConfig.VariantIncome.Golden * RarityConfig.Tiers.Epic.income
	)
	local candy = Pens.rate(ctx, { type = "CottonCandy" })
	assert(candy == PenConfig.BaseRate.CandySky, "world clouds earn their world's base")
	assert(Pens.rate(ctx, { type = "Nope" }) == 0 and Pens.rate(ctx, nil) == 0, "unknown clouds earn nothing")
	for id, def in CloudTypes :: any do
		if type(def) == "table" and def.enabled ~= false and def.world then
			assert(PenConfig.BaseRate[def.world], id .. " has a base rate for its world")
		end
	end
end

tests["Pens: open pens follow the island level"] = function()
	assert(Pens.count(PenConfig, 1) == 2, "two pens at level 1")
	local top = PenConfig.PensByLevel[#PenConfig.PensByLevel]
	assert(Pens.count(PenConfig, 99) == top, "the top level opens every hand-placed plot")
	assert(top < PenConfig.MaxPens, "a spot is left for the Extra Pen pass")
	assert(Pens.count(PenConfig, 99, 5) == PenConfig.MaxPens, "never past the max")
	assert(Pens.count(PenConfig, nil) == 2, "a bad level reads as level 1")
	for i = 2, #PenConfig.PensByLevel do
		assert(PenConfig.PensByLevel[i] >= PenConfig.PensByLevel[i - 1], "pens never go down a level")
	end
end

tests["Pens: place, swap and clear check everything first"] = function()
	local d = save(1)
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	local b = assert(DataSchema.addCloud(d, "Rainy", T0, 200, nil, "Rare"))
	assert(Pens.place(ctx, d, 1, a, T0), "place in pen 1")
	local ok, why = Pens.place(ctx, d, 2, a, T0)
	assert(not ok and why == "in_pen", "one pen per cloud")
	ok, why = Pens.place(ctx, d, 3, b, T0)
	assert(not ok and why == "locked" and d.pens["3"] == nil, "pen 3 is locked at level 1")
	ok, why = Pens.place(ctx, d, 2, "999", T0)
	assert(not ok and why == "no_cloud", "only owned clouds")
	-- swapping pays what the old cloud made
	local ok2, _, paid = Pens.place(ctx, d, 1, b, T0 + 10)
	assert(ok2 and paid == 10 and d.pens["1"].uid == b, "swap collects 10 s of a 1/s cloud")
	local ok3, _, paid3 = Pens.clear(ctx, d, 1, T0 + 12)
	assert(ok3 and paid3 == 2 * 5 and d.pens["1"] == nil, "clear collects 2 s of a Rare (5/s)")
	assert(not (Pens.clear(ctx, d, 1, T0 + 13)), "clearing an empty pen does nothing")
end

tests["Pens: a pen fills up to the hold and pays once"] = function()
	local d = save(1)
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	Pens.place(ctx, d, 1, a, T0)
	assert(Pens.held(ctx, d, d.pens["1"], T0 + 100) == 100, "100 s makes 100")
	local cap = PenConfig.HoldSeconds
	assert(
		Pens.held(ctx, d, d.pens["1"], T0 + cap * 50) == cap,
		"the hold caps it (offline days pay one hour)"
	)
	local paid = Pens.collect(ctx, d, 1, T0 + 100)
	assert(paid == 100, "collect pays")
	assert(Pens.collect(ctx, d, 1, T0 + 100) == 0, "a second collect at once pays nothing")
	assert(Pens.held(ctx, d, d.pens["1"], T0 + 90) == 0, "a clock going back pays nothing")
end

tests["Pens: fractions carry over, so slow clouds still pay"] = function()
	local d = save(1)
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	Pens.place(ctx, d, 1, a, T0)
	d.pens["1"].pending = 0.6
	assert(Pens.collect(ctx, d, 1, T0) == 0, "under one Sunbeam waits")
	assert(Pens.collect(ctx, d, 1, T0 + 1) == 1, "0.6 + 1 pays 1")
	assert(math.abs(d.pens["1"].pending - 0.6) < 1e-9, "the fraction stays")
end

tests["Pens: loading drops bad pens and keeps good ones"] = function()
	local d = save(1)
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	local raw = {
		["1"] = { uid = a, pending = 5, since = T0 + 999 },
		["2"] = { uid = a, pending = 1, since = T0 }, -- same cloud twice
		["3"] = { uid = a, pending = 1, since = T0 }, -- locked pen
		["x"] = { uid = a },
	}
	local pens = Pens.clean(raw, ctx, d, T0)
	assert(pens["1"] and pens["1"].since == T0, "a future clock is pulled back to now")
	assert(pens["2"] == nil and pens["3"] == nil and pens["x"] == nil, "bad pens dropped")
	local junk = Pens.clean({ ["1"] = { uid = "nope", pending = 0 / 0 } }, ctx, d, T0)
	assert(next(junk) == nil, "a pen of a cloud you don't own is dropped")
	assert(next(Pens.clean("bad", ctx, d, T0)) == nil, "junk reads as no pens")
end

-- Launch plan L6 (Emile approved 2026-12-14): Sunbeam prices follow
-- tools/economy-sim. Rough check here: a player buying level L has its pens
-- full of clouds from the newest world they can open by then (typical tier x3
-- at their net, size x1.6 from D52, quests about doubling pen income). Levels
-- 3 to 7 cost 1 to 15 minutes of that; levels 8 to 10 are where Sunbeams
-- start to set the pace, 15 to 90 minutes.
tests["Pens: island level prices follow pen income (launch plan L6)"] = function()
	local newest = {
		[3] = "CandySky",
		[4] = "StarryNight",
		[5] = "RainbowFalls",
		[6] = "SnowglobeHills",
		[7] = "BubbleBay",
		[8] = "BubbleBay",
		[9] = "BubbleBay",
		[10] = "BubbleBay",
	}
	for level = 3, 10 do
		local income = Pens.count(PenConfig, level - 1) * PenConfig.BaseRate[newest[level]] * 3 * 1.6 * 2
		local minutes = IslandConfig.Levels[level].sunbeams / income / 60
		local low, high = if level <= 7 then 1 else 15, if level <= 7 then 15 else 90
		assert(
			minutes >= low and minutes <= high,
			string.format("level %d takes %.1f min at %d/s", level, minutes, income)
		)
	end
end

tests["Pens: a cloud in a pen can't be traded and isn't offered"] = function()
	local Transfer = require("../src/shared/Transfer")
	local d = save(1)
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	Pens.place(ctx, d, 1, a, T0)
	local ok, why =
		Transfer.checkOffer(d, { clouds = { a }, decor = {}, items = {} }, DataSchema.transferConfig())
	assert(not ok and why == "in_pen", "a penned cloud was offered")
	assert(Transfer.pickClouds(d, { "Sunny:Normal:Common" }) == nil, "picked a penned cloud")
	local view = DataSchema.view(d)
	assert(view.cloudStacks["Sunny:Normal:Common"] == nil, "a penned cloud is not shown as free")
	assert(view.pens["1"].rate == 1 and view.penRate == 1 and view.penCount == 2, "view shows the pen")
	local loaded = assert(DataSchema.load(d))
	assert(loaded.pens["1"].uid == a, "pens survive a load")
end

-- Two-player test fix: a cloud snatched from a tow stayed in the owner's list.
tests["Pens: a cloud out on loan is not shown as free"] = function()
	local d = save(1)
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, "Epic"))
	local b = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, "Epic"))
	assert(DataSchema.view(d).cloudStacks["Sunny:Normal:Epic"] == 2, "both free with no loans")
	assert(
		DataSchema.view(d, { [a] = true }).cloudStacks["Sunny:Normal:Epic"] == 1,
		"the loaned one is hidden"
	)
	local both = DataSchema.view(d, { [a] = true, [b] = true })
	assert(both.cloudStacks["Sunny:Normal:Epic"] == nil, "no stack left when all are away")
end

-- D31 S7: quests and decor keep their worth as pens grow.
tests["Pens: quests pay at least a few minutes of pen income"] = function()
	local Quests = require("../src/shared/Quests")
	local ActivityConfig = require("../src/shared/Config/ActivityConfig")
	local qcfg: any = ActivityConfig.Quests
	assert(Quests.payout(qcfg, 25, 0) == 25, "no pens: the listed reward")
	assert(Quests.payout(qcfg, 25, 10) == 10 * qcfg.PenMinutes * 60, "pens: minutes of income")
	assert(
		Quests.payout(qcfg, 25, 0 / 0) == 25 and Quests.payout(qcfg, 25, "x") == 25,
		"a bad rate is no pens"
	)
end

tests["Pens: decor costs a few minutes of income where players buy it"] = function()
	local DecorConfig = require("../src/shared/Config/DecorConfig")
	local low, high = math.huge, 0
	for _, item in (DecorConfig :: any).Items do
		low, high = math.min(low, item.price), math.max(high, item.price)
	end
	local T = 2 -- typical tier multiplier at the start
	local start = Pens.count(PenConfig, 1) * PenConfig.BaseRate.Meadow * T
	-- L6: the top decor is a late buy (level 6, Snowglobe Hills pens; tier x3,
	-- size x1.6, quests doubling, as in the level check above)
	local late = Pens.count(PenConfig, 6) * PenConfig.BaseRate.SnowglobeHills * 3 * 1.6 * 2
	assert(low / start <= 60, "the first decor is within a minute at the start")
	local minutes = high / late / 60
	assert(
		minutes >= 3 and minutes <= 15,
		string.format("the top decor takes %.1f min late in the game", minutes)
	)
end

tests["Pens: the Extra Pen pass opens one more pen (D7)"] = function()
	local Boosts = require("../src/shared/Boosts")
	local RobuxConfig = require("../src/shared/Config/RobuxConfig")
	assert(Pens.count(PenConfig, 1, 1) == PenConfig.PensByLevel[1] + 1, "one more at level 1")
	assert(Pens.count(PenConfig, 1, -3) == PenConfig.PensByLevel[1], "a bad extra adds nothing")
	assert(
		PenConfig.PensByLevel[#PenConfig.PensByLevel] + (RobuxConfig :: any).MaxExtraPens == PenConfig.MaxPens,
		"MaxPens is the top level plus the pass"
	)
	assert(
		#PenConfig.ExtraPlotSpots == PenConfig.MaxPens - DataSchema.PLOT_COUNT,
		"a spot for each extra pen"
	)
	for _, at in PenConfig.ExtraPlotSpots do
		-- the pen's rim is 5.9 studs square: every corner stays on the 36-stud top,
		-- and it stays clear of the hand-placed plots (x -7, 0, 7; z 3 and 10)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local x, z = at[1] + sx * 2.95, at[3] + sz * 2.95
				assert(math.sqrt(x * x + z * z) <= 18, "the extra pen stays on the island top")
			end
		end
		for _, px in { -7, 0, 7 } do
			assert(math.abs(at[1] - px) >= 5.9, "the extra pen clears the plots")
		end
	end
	assert(Boosts.extraPens(RobuxConfig :: any, { ExtraPen = true }) == 0, "off (id 0) gives nothing")
	local on: any = table.clone(RobuxConfig :: any)
	on.Passes = table.clone(on.Passes)
	on.Passes.ExtraPen = table.clone(on.Passes.ExtraPen)
	on.Passes.ExtraPen.id = 1
	assert(Boosts.extraPens(on, { ExtraPen = true }) == 1, "once on, the pass gives one pen")

	local d = save(1)
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	local open = PenConfig.PensByLevel[1]
	local extraKey = tostring(open + 1)
	local withPass = table.clone(ctx)
	withPass.extra = 1
	assert(Pens.open(withPass, d) == open + 1 and Pens.open(ctx, d) == open, "open counts the pass")
	local ok = Pens.place(ctx, d, extraKey, a, T0)
	assert(not ok, "without the pass the extra pen is locked")
	ok = Pens.place(withPass, d, extraKey, a, T0)
	assert(ok, "with the pass the extra pen takes a cloud")
	-- loading keeps it (ownership is checked after load)
	local kept = Pens.clean(d.pens, ctx, d, T0 + 10, 1)
	assert(kept[extraKey], "a pass pen survives loading")
	assert(next(Pens.clean(d.pens, ctx, d, T0 + 10)) == nil, "without passPens it is dropped")
	-- the pass gone: it can't be collected but can be emptied, paying nothing
	d.pens = kept
	local paid = Pens.collect(ctx, d, extraKey, T0 + 100)
	assert(paid == 0, "a locked pass pen pays nothing")
	local cleared, _, got = Pens.clear(ctx, d, extraKey, T0 + 100)
	assert(cleared and got == 0 and d.pens[extraKey] == nil, "it can still be emptied")
	assert(not (Pens.clear(ctx, d, "99", T0)), "slots past the max are refused")
end

tests["Pens: island buildings lengthen the hold and boost variants (D37)"] = function()
	local Island = require("../src/shared/Island")
	-- the levels in PenConfig match the buildings in IslandConfig
	assert(Island.buildingAt(IslandConfig, PenConfig.HoldSteps[1].level).id == "PenBarn", "Pen Barn level")
	assert(
		Island.buildingAt(IslandConfig, PenConfig.HoldSteps[2].level).id == "SkyPalace",
		"Sky Palace level"
	)
	assert(
		Island.buildingAt(IslandConfig, PenConfig.VariantBoost.level).id == "UpperTier",
		"Upper Tier level"
	)
	assert(Pens.holdSeconds(PenConfig, 1) == 3600 and Pens.holdSeconds(PenConfig, 3) == 3600)
	assert(Pens.holdSeconds(PenConfig, 4) == 7200 and Pens.holdSeconds(PenConfig, 9) == 7200)
	assert(Pens.holdSeconds(PenConfig, 10) == 10800, "the palace holds 3 hours")
	assert(Pens.holdSeconds(PenConfig, nil) == 3600, "a bad level holds the base")

	local gold = { type = "Sunny", variant = "Golden" }
	local base = Pens.rate(ctx, gold, 7)
	assert(Pens.rate(ctx, gold, 8) == base * PenConfig.VariantBoost.mult, "the Upper Tier boosts Golden")
	assert(
		Pens.rate(ctx, { type = "Sunny" }, 8) == Pens.rate(ctx, { type = "Sunny" }, 1),
		"Normal clouds unchanged"
	)
	assert(Pens.rate(ctx, gold) == base, "no level, no boost")

	-- a level 4 pen keeps filling past the first hour
	local d = save(4)
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	assert(Pens.place(ctx, d, "1", a, T0))
	local rate = Pens.rate(ctx, d.clouds[a], 4)
	local held = Pens.held(ctx, d, d.pens["1"], T0 + 3 * 3600)
	assert(held == rate * 7200, "capped at 2 hours on a level 4 island")
end

tests["D39: ranch pens open with their world and pay a bonus for its own clouds"] = function()
	local d: any = DataSchema.template()
	local candy, starry
	for id, def in CloudTypes do
		if def.world == "CandySky" and not candy then
			candy = id
		elseif def.world == "StarryNight" and not starry then
			starry = id
		end
	end
	assert(candy and starry, "test needs Candy Sky and Starry Night clouds")
	d.clouds["1"] = { type = candy }
	d.clouds["2"] = { type = starry }
	local key = Pens.ranchKey("CandySky", 1)
	local ok, why = Pens.place(ctx, d, key, "1", 0)
	assert(not ok and why == "locked", "a ranch pen opened before its world")
	d.worlds = { CandySky = true }
	assert(Pens.place(ctx, d, key, "1", 0), "the ranch pen didn't open with its world")
	assert(Pens.place(ctx, d, Pens.ranchKey("CandySky", 2), "2", 0))
	local own = Pens.penRate(ctx, d.clouds["1"], key, 1)
	assert(
		math.abs(own - Pens.rate(ctx, d.clouds["1"], 1) * (1 + PenConfig.Ranch.homeBonus)) < 1e-9,
		"no home bonus"
	)
	local other = Pens.penRate(ctx, d.clouds["2"], Pens.ranchKey("CandySky", 2), 1)
	assert(other == Pens.rate(ctx, d.clouds["2"], 1), "a visiting cloud got the bonus")
	local paid = Pens.collect(ctx, d, key, 100)
	assert(paid == math.floor(own * 100), "ranch pen paid " .. paid)
	assert(not Pens.place(ctx, d, Pens.ranchKey("CandySky", PenConfig.Ranch.pens + 1), "2", 0), "a third pen")
	assert(not Pens.place(ctx, d, "Nowhere:1", "2", 0), "a ranch in a world that has none")
	assert(Pens.firstEmpty(ctx, d) == "1", "towed clouds still dock at home first")
end

tests["D39: ranch pens survive a reload only in opened worlds"] = function()
	local d: any = DataSchema.template()
	d.clouds["1"] = { type = "Sunny" }
	d.clouds["2"] = { type = "Sunny" }
	d.worlds = { CandySky = true }
	local raw = {
		["CandySky:1"] = { uid = "1", pending = 5, since = 0 },
		["BubbleBay:1"] = { uid = "2", pending = 5, since = 0 },
	}
	local out = Pens.clean(raw, ctx, d, 10)
	assert(out["CandySky:1"] and out["CandySky:1"].uid == "1", "the open ranch pen was dropped")
	assert(out["BubbleBay:1"] == nil, "a ranch pen in a shut world was kept")
	assert(PenConfig.Ranch.pens * #PenConfig.Ranch.worlds >= 10, "five worlds add ten pens")
end

return tests

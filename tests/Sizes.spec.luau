--!strict
-- Cloud sizes (D52) and the four new upgrades (D53), Emile approved 2026-12-14.
local Sizes = require("../src/shared/Sizes")
local SizeConfig = require("../src/shared/Config/SizeConfig")
local Transfer = require("../src/shared/Transfer")
local DataSchema = require("../src/shared/DataSchema")
local Pens = require("../src/shared/Pens")
local Fuse = require("../src/shared/Fuse")
local Tow = require("../src/shared/Tow")
local Economy = require("../src/shared/Economy")
local PenConfig = require("../src/shared/Config/PenConfig")
local RarityConfig = require("../src/shared/Config/RarityConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local TowConfig = require("../src/shared/Config/TowConfig")
local UpgradeConfig = require("../src/shared/Config/UpgradeConfig")

local cfg = SizeConfig :: any
local tests = {}

tests["Sizes: five sizes, each rarer, harder and better paid than the last"] = function()
	assert(#cfg.Order == 5, "five sizes")
	assert(cfg.Order[1] == cfg.PlainSize, "the plain size is the smallest")
	local last: any = nil
	for _, id in cfg.Order do
		local def = cfg.Sizes[id]
		assert(def and def.id == id, id .. " is defined")
		if last then
			assert(def.weight < last.weight, id .. " is rarer")
			assert(def.income > last.income, id .. " earns more")
			assert(def.wobble > last.wobble, id .. " wobbles more")
			assert(def.hitRadius <= last.hitRadius, id .. " has no bigger target")
			assert(def.band[1] >= last.band[1], id .. " roams further out")
		end
		assert(def.band[1] < def.band[2] and def.band[2] <= 1, id .. " band is sane")
		last = def
	end
	assert(cfg.Sizes.King.maxPerArea == 1, "one King at a time per island")
end

tests["Sizes: the roll walks the weights and skips capped sizes"] = function()
	assert(Sizes.roll(cfg, 0) == "Little", "bottom is Little")
	assert(Sizes.roll(cfg, 0.999999) == "King", "top is King")
	assert(Sizes.roll(cfg, 0 / 0) == "Little", "NaN rolls Little")
	assert(Sizes.roll(cfg, 0.999999, { King = 1 }) == "Giant", "a King already out: the top is Giant")
	assert(Sizes.roll(cfg, 0.999999, { King = 0 }) == "King", "no King out yet")
	local seen = {}
	for i = 0, 999 do
		seen[Sizes.roll(cfg, i / 1000, { King = 1 })] = true
	end
	assert(not seen.King, "never a second King")
	assert(seen.Giant and seen.Little, "the other sizes still roll")
	local sum = 0
	for _, p in Sizes.chances(cfg) do
		sum += p
	end
	assert(math.abs(sum - 1) < 1e-9, "chances add to 1")
end

tests["Sizes: old and odd values read as Little; Little is never saved"] = function()
	assert(Sizes.of(cfg, nil) == "Little" and Sizes.of(cfg, "Huge") == "Little")
	assert(Sizes.toSave(cfg, "Little") == nil and Sizes.toSave(cfg, "Giant") == "Giant")
	assert(Sizes.incomeMultiplier(nil, "King") == 1, "no size config means no size income")
	assert(Sizes.label(cfg, nil, "Sunny Cloud") == "Sunny Cloud")
	assert(Sizes.label(cfg, "Giant", "Sunny Cloud") == "Giant Sunny Cloud")
end

tests["Sizes: Steady Hands calms the wobble and is capped"] = function()
	local w0, h0 = Sizes.trackTuning(cfg, "King", 0)
	assert(w0 == cfg.Sizes.King.wobble and h0 == cfg.Sizes.King.hitRadius)
	local w3 = Sizes.trackTuning(cfg, "King", 0.3)
	assert(math.abs(w3 - cfg.Sizes.King.wobble * 0.7) < 1e-9, "30% calmer")
	local wMax = Sizes.trackTuning(cfg, "Little", 5)
	assert(wMax > 0, "never a still target")
end

tests["Sizes: stack keys keep old keys and add the size for bigger clouds"] = function()
	assert(Transfer.stackKey({ type = "Sunny" }) == "Sunny:Normal:Common", "an old Little key is unchanged")
	local key = Transfer.stackKey({ type = "Sunny", variant = "Golden", tier = "Epic", size = "Giant" })
	assert(key == "Sunny:Golden:Epic:Giant", key)
	local t, v, r, z = Transfer.parseStack(key)
	assert(t == "Sunny" and v == "Golden" and r == "Epic" and z == "Giant")
	local t3, _, _, z3 = Transfer.parseStack("Sunny:Normal:Common")
	assert(t3 == "Sunny" and z3 == nil)
	assert(Transfer.parseStack("Sunny") == nil, "malformed")
end

tests["Sizes: saves keep the size, refuse unknown ones and save Little as nil"] = function()
	local d: any = DataSchema.template()
	local big = DataSchema.addCloud(d, "Sunny", 1, 100, nil, nil, nil, "Giant")
	assert(big and d.clouds[big].size == "Giant")
	local little = DataSchema.addCloud(d, "Sunny", 1, 100, nil, nil, nil, "Little")
	assert(little and d.clouds[little].size == nil, "Little is not written")
	assert(DataSchema.addCloud(d, "Sunny", 1, 100, nil, nil, nil, "Huge") == nil, "unknown size refused")
	assert(DataSchema.validate(d), "a save with sizes is valid")
	d.clouds[big].size = "Huge"
	assert(not DataSchema.validate(d), "a bad size is caught")
end

tests["Sizes: trades and gifts carry the size; an unknown size arrives as Little"] = function()
	local d: any = DataSchema.template()
	local uid = DataSchema.addCloud(d, "Sunny", 1, 100, nil, "Rare", nil, "King") :: string
	local b = Transfer.bundleOf(d, { clouds = { uid }, decor = {}, items = {} })
	assert(b.clouds[1].size == "King")
	local tc = DataSchema.transferConfig()
	local clean = Transfer.cleanBundle(b, tc) :: any
	assert(clean.clouds[1].size == "King", "kept through cleaning")
	local odd = Transfer.cleanBundle({ clouds = { { type = "Sunny", size = "Huge" } } }, tc) :: any
	assert(odd.clouds[1].size == nil, "unknown size reads as Little, the cloud is kept")
	local other: any = DataSchema.template()
	Transfer.add(other, b, tc, DataSchema.addCloud, 1, 100)
	local _, got = next(other.clouds)
	assert(got.size == "King" and got.tier == "Rare", "received with its size")
	local picked = Transfer.pickClouds(d, { "Sunny:Normal:Rare:King" })
	assert(picked and picked[1] == uid, "offered by its sized key")
	assert(Transfer.pickClouds(d, { "Sunny:Normal:Rare" }) == nil, "the Little key never takes a King")
end

tests["Sizes: pen income multiplies size, rarity and Pen Polish"] = function()
	local ctx: any = { cfg = PenConfig, cloudTypes = CloudTypes, rarity = RarityConfig, sizes = SizeConfig }
	local base = Pens.rate(ctx, { type = "Sunny" })
	local king = Pens.rate(ctx, { type = "Sunny", size = "King", tier = "Epic" })
	assert(king == base * cfg.Sizes.King.income * RarityConfig.Tiers.Epic.income)
	local old: any = { cfg = PenConfig, cloudTypes = CloudTypes, rarity = RarityConfig }
	assert(Pens.rate(old, { type = "Sunny", size = "King" }) == base, "no size config, no size income")
	local polished = table.clone(ctx)
	polished.polish = 1.5
	assert(Pens.rate(polished, { type = "Sunny" }) == base * 1.5)
	local d: any = DataSchema.template()
	assert(DataSchema.polishOf(d) == 1)
	d.upgrades.polish = 5
	assert(DataSchema.polishOf(d) == UpgradeConfig.polish.tiers[5].effect)
end

tests["Sizes: fusing keeps the size and never mixes sizes"] = function()
	local d: any = DataSchema.template()
	for _ = 1, 3 do
		DataSchema.addCloud(d, "Sunny", 1, 100, nil, nil, nil, "Big")
	end
	DataSchema.addCloud(d, "Sunny", 1, 100, nil, nil, nil, nil)
	local uid, tier = Fuse.fuse(RarityConfig :: any, d, "Sunny:Normal:Common:Big", 2)
	assert(uid and tier == "Uncommon")
	assert(d.clouds[uid].size == "Big", "the fused cloud keeps its size")
	local _, why = Fuse.fuse(RarityConfig :: any, d, "Sunny:Normal:Common", 3)
	assert(why == "not_enough", "one Little cloud left; Bigs never stood in")
end

tests["Upgrades: four new tracks of five levels, old saves start them at 0"] = function()
	for _, id in DataSchema.NEW_UPGRADES do
		local up = (UpgradeConfig :: any)[id]
		assert(up and #up.tiers == 5, id .. " has five levels")
		local last = 0
		for _, tier in up.tiers do
			assert(tier.sunbeams > last, id .. " costs rise")
			assert(tier.shown, id .. " says what it does")
			last = tier.sunbeams
		end
	end
	local raw: any = DataSchema.template()
	for _, id in DataSchema.NEW_UPGRADES do
		raw.upgrades[id] = nil
	end
	local data = DataSchema.load(raw) :: any
	assert(data, "an older save loads")
	for _, id in DataSchema.NEW_UPGRADES do
		assert(data.upgrades[id] == 0, id .. " starts at 0")
	end
	assert(Economy.buyUpgrade(data, "tow", UpgradeConfig) == false, "no Sunbeams yet")
	data.currency, data.fluff = 1000, 50
	assert(Economy.buyUpgrade(data, "tow", UpgradeConfig) == true and data.upgrades.tow == 1)
end

tests["Upgrades: Tow Rope raises the rope's limit up to eight"] = function()
	local list = {}
	local top = TowConfig.Max + (TowConfig :: any).MaxExtra
	assert(UpgradeConfig.tow.tiers[5].effect == (TowConfig :: any).MaxExtra, "the top level fills the rope")
	assert(#TowConfig.Spots >= top, "a spot for every towed cloud")
	for i = 1, top do
		assert(Tow.add(TowConfig :: any, list, tostring(i), top), "room for " .. i)
	end
	assert(not Tow.add(TowConfig :: any, list, "x", top), "full at the top")
	local plain = {}
	for i = 1, TowConfig.Max do
		Tow.add(TowConfig :: any, plain, tostring(i))
	end
	assert(not Tow.add(TowConfig :: any, plain, "x"), "no upgrade: the old limit")
end

tests["Sizes: the Cloud Book's biggest-size record is checked on load"] = function()
	local raw: any = DataSchema.template()
	raw.bookSizes = { Sunny = "Giant", Nope = "King", Rainy = "Huge" }
	local data = DataSchema.load(raw) :: any
	assert(data and data.bookSizes.Sunny == "Giant")
	assert(data.bookSizes.Nope == nil and data.bookSizes.Rainy == nil, "bad records dropped")
	local old: any = DataSchema.template()
	old.bookSizes = nil
	local loaded = DataSchema.load(old) :: any
	assert(loaded and type(loaded.bookSizes) == "table", "older saves get an empty record")
end

return tests

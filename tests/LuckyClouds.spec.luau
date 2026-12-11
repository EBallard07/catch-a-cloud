--!strict
-- Clouds caught with paid luck (D7, Robux war room 2026-12-10): the lucky
-- mark is saved, survives gifts, trades, refunds and fusing, and a lucky
-- cloud is skipped when either player may not trade paid items.
local Boosts = require("../src/shared/Boosts")
local DataConfig = require("../src/shared/Config/DataConfig")
local DataSchema = require("../src/shared/DataSchema")
local Fuse = require("../src/shared/Fuse")
local RarityConfig = require("../src/shared/Config/RarityConfig")
local Transfer = require("../src/shared/Transfer")

local tests = {}
local NOW = 1_800_000_000
local CAP = DataConfig.CollectionCap
local cfg = DataSchema.transferConfig()

tests["LuckyClouds: addCloud keeps the mark only when true"] = function()
	local d: any = DataSchema.template()
	local lucky = assert(DataSchema.addCloud(d, "Sunny", NOW, CAP, nil, "Rare", true))
	local plain = assert(DataSchema.addCloud(d, "Sunny", NOW, CAP, nil, "Rare", false))
	assert(d.clouds[lucky].lucky == true, "the lucky mark was lost")
	assert(d.clouds[plain].lucky == nil, "a plain cloud got a mark")
	assert(DataSchema.validate(d), "a save with a lucky cloud didn't validate")
end

tests["LuckyClouds: a save with a broken mark is caught"] = function()
	local d: any = DataSchema.template()
	local uid = assert(DataSchema.addCloud(d, "Sunny", NOW, CAP, nil, nil, true))
	d.clouds[uid].lucky = "yes"
	local ok, why = DataSchema.validate(d)
	assert(not ok and why == "bad_cloud_entry", "a broken lucky mark passed: " .. tostring(why))
end

tests["LuckyClouds: the mark travels with a cloud and comes back on a refund"] = function()
	local a: any, b: any = DataSchema.template(), DataSchema.template()
	assert(DataSchema.addCloud(a, "Sunny", NOW, CAP, nil, "Epic", true))
	local offer = assert(Transfer.pickClouds(a, { "Sunny:Normal:Epic" }))
	local full = { clouds = offer, decor = {}, items = {} }
	assert(Transfer.checkOffer(a, full, cfg), "offer refused")
	local entry = Transfer.take(a, full, "g1", 2, "gift", NOW)
	local bundle = assert(Transfer.cleanBundle(entry.bundle, cfg))
	assert(Transfer.receive(b, "g1", bundle, cfg, DataSchema.addCloud, NOW, CAP))
	local _, got = next(b.clouds)
	assert(got and got.lucky == true, "the receiver's cloud lost its lucky mark")
	local c: any = DataSchema.template()
	assert(DataSchema.addCloud(c, "Rainy", NOW, CAP, nil, nil, true))
	local o2 = { clouds = assert(Transfer.pickClouds(c, { "Rainy:Normal:Common" })), decor = {}, items = {} }
	Transfer.take(c, o2, "g2", 3, "gift", NOW)
	assert(Transfer.refund(c, "g2", cfg, DataSchema.addCloud, NOW, CAP), "refund failed")
	local _, back = next(c.clouds)
	assert(back and back.lucky == true, "a refunded cloud lost its lucky mark")
end

tests["LuckyClouds: a forged mark in a bundle is dropped, not kept"] = function()
	local bundle = assert(Transfer.cleanBundle({ clouds = { { type = "Sunny", lucky = "x" } } }, cfg))
	assert(bundle.clouds[1].lucky == nil, "a non-true mark was kept")
end

tests["LuckyClouds: lucky clouds are skipped when they may not move"] = function()
	local d: any = DataSchema.template()
	assert(DataSchema.addCloud(d, "Sunny", NOW, CAP, nil, nil, true))
	local away = Boosts.union(nil, Boosts.luckyUids(d))
	local picked, why = Transfer.pickClouds(d, { "Sunny:Normal:Common" }, away)
	assert(picked == nil and why == "no_cloud", "a lucky cloud was picked while blocked")
	assert(DataSchema.addCloud(d, "Sunny", NOW, CAP, nil, nil))
	local ok = Transfer.pickClouds(d, { "Sunny:Normal:Common" }, away)
	assert(ok and d.clouds[ok[1]].lucky == nil, "the plain cloud of the same kind wasn't picked")
end

tests["LuckyClouds: a fused cloud made from a lucky one stays lucky"] = function()
	local d: any = DataSchema.template()
	d.island.level = 3
	assert(DataSchema.addCloud(d, "Sunny", NOW, 999, nil, "Rare", true))
	assert(DataSchema.addCloud(d, "Sunny", NOW, 999, nil, "Rare"))
	assert(DataSchema.addCloud(d, "Sunny", NOW, 999, nil, "Rare"))
	local uid = assert(Fuse.fuse(RarityConfig :: any, d, "Sunny:Normal:Rare", NOW))
	assert(d.clouds[uid].lucky == true, "fusing washed off the lucky mark")
	local e: any = DataSchema.template()
	e.island.level = 3
	for _ = 1, 3 do
		assert(DataSchema.addCloud(e, "Rainy", NOW, 999, nil, "Rare"))
	end
	local plain = assert(Fuse.fuse(RarityConfig :: any, e, "Rainy:Normal:Rare", NOW))
	assert(e.clouds[plain].lucky == nil, "a fused plain cloud got a mark")
end

return tests

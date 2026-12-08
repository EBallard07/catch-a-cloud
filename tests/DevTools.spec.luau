-- Gate tests for D28a (PLAN.md section 23): developer access and tools.
local DevTools = require("../src/shared/DevTools")
local DataSchema = require("../src/shared/DataSchema")
local DecorConfig = require("../src/shared/Config/DecorConfig")
local VariantConfig = require("../src/shared/Config/VariantConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")

local tests = {}

tests["Dev access: only the secret code from the place unlocks the tools"] = function()
	assert(DevTools.devCode(nil) == nil, "no DevCode module gave access")
	assert(DevTools.devCode({ code = "short", version = 1 }) == nil, "a short code was accepted")
	assert(DevTools.devCode({ code = "LongEnoughCode", version = 0 }) == nil, "version 0 was accepted")
	assert(
		DevTools.devCode({ code = "LongEnoughCode", version = 1.5 }) == nil,
		"a broken version was accepted"
	)
	local cfg = DevTools.devCode({ code = "Sky Secret 42", version = 2 })
	assert(cfg and cfg.code == "SKYSECRET42" and cfg.version == 2, "a good code was refused")
	assert(DevTools.isDevCode(cfg, "skysecret42"), "the code is not case-insensitive like other codes")
	assert(DevTools.isDevCode(cfg, " Sky-Secret 42 "), "spaces and dashes broke the code")
	assert(not DevTools.isDevCode(cfg, "SKYSECRET4"), "a near miss unlocked the tools")
	assert(not DevTools.isDevCode(cfg, 42), "a number unlocked the tools")
	assert(not DevTools.isDevCode(nil, "SKYSECRET42"), "no code in the place still unlocked")
	local data = DataSchema.template()
	assert(data.devAccess == 0, "a new save starts with the tools")
	assert(not DevTools.hasAccess(data, cfg), "a new save has the tools")
	data.devAccess = 2
	assert(DevTools.hasAccess(data, cfg), "an unlocked save lost the tools")
	assert(
		not DevTools.hasAccess(data, DevTools.devCode({ code = "Sky Secret 42", version = 3 })),
		"raising the version did not take access away"
	)
	assert(not DevTools.hasAccess(data, nil), "removing DevCode did not turn the tools off")
	data.devAccess = -1
	local fixed = assert(DataSchema.load(data))
	assert(fixed.devAccess == 0, "a broken devAccess was kept")
end

tests["Dev tools: max money and unlock everything leave a valid save"] = function()
	local data = DataSchema.template()
	DevTools.maxMoney(data, 1e9)
	assert(data.currency == 1e9 and data.fluff == 1e9)
	local worlds = { Meadow = {}, CandySky = {}, StarryNight = {} }
	local added = DevTools.unlockAll(data, {
		worlds = worlds,
		hub = "Meadow",
		cloudTypes = CloudTypes,
		variants = VariantConfig.Order,
		decorItems = DecorConfig.Items,
		decorMaxOwned = DecorConfig.MaxOwned,
		collectionCap = 200,
		now = 1000,
		addCloud = DataSchema.addCloud,
	})
	assert(
		data.worlds.CandySky and data.worlds.StarryNight and data.worlds.Meadow == nil,
		"worlds not opened"
	)
	for id in DecorConfig.Items do
		assert((data.island.items[id] or 0) >= 1, "missing decor " .. id)
	end
	local kinds = 0
	for _, def in CloudTypes do
		if def.enabled ~= false then
			kinds += 1
		end
	end
	assert(added == kinds * #VariantConfig.Order, "added " .. added)
	assert(data.book["Sunny:Golden"] == 1, "book not filled")
	assert(DataSchema.validate(data))
	local again = DevTools.unlockAll(data, {
		worlds = worlds,
		hub = "Meadow",
		cloudTypes = CloudTypes,
		variants = VariantConfig.Order,
		decorItems = DecorConfig.Items,
		decorMaxOwned = DecorConfig.MaxOwned,
		collectionCap = 200,
		now = 1000,
		addCloud = DataSchema.addCloud,
	})
	assert(again == 0, "unlocking twice added clouds again")
end

tests["Dev: unlock gives one of every collectable, Robux looks too"] = function()
	local CollectableConfig = require("../src/shared/Config/CollectableConfig")
	local d = DataSchema.template()
	d.shop.owned.CloudHat = 5
	local n = DevTools.unlockCollectables(d, CollectableConfig.Items)
	for id, item in CollectableConfig.Items do
		if item.kind == "Pet" then
			assert(d.shop.owned[id] == nil, id .. " pets come from unlockAll")
		else
			assert((d.shop.owned[id] or 0) >= 1, id .. " missing")
		end
	end
	assert(d.shop.owned.CloudHat == 5, "kept count lowered")
	assert(DevTools.unlockCollectables(d, CollectableConfig.Items) == 0 and n > 0)
end

return tests

-- Gate tests for D28a (PLAN.md section 23): developer access and tools.
local DevTools = require("../src/shared/DevTools")
local DataSchema = require("../src/shared/DataSchema")
local DecorConfig = require("../src/shared/Config/DecorConfig")
local VariantConfig = require("../src/shared/Config/VariantConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")

local tests = {}

local function access(over: { [string]: any }): any
	local a =
		{ isStudio = false, userId = 5, creatorType = "User", creatorId = 7, groupRank = nil, allowList = {} }
	for k, v in over do
		a[k] = v
	end
	return a
end

tests["Dev access: only the creator, the group owner, the allow list or Studio"] = function()
	assert(not DevTools.isDeveloper(access({})), "a random player got dev tools")
	assert(DevTools.isDeveloper(access({ userId = 7 })), "the creator was refused")
	assert(DevTools.isDeveloper(access({ isStudio = true })), "Studio testing was refused")
	assert(DevTools.isDeveloper(access({ allowList = { 3, 5 } })), "the allow list was ignored")
	assert(
		not DevTools.isDeveloper(access({ creatorType = "Group", groupRank = 254 })),
		"a group admin got owner tools"
	)
	assert(
		DevTools.isDeveloper(access({ creatorType = "Group", groupRank = 255 })),
		"the group owner was refused"
	)
	assert(
		not DevTools.isDeveloper(access({ creatorId = 0, userId = 0 })),
		"an unsaved place gave everyone tools"
	)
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

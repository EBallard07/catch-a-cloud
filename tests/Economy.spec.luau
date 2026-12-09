local DataSchema = require("../src/shared/DataSchema")
local Economy = require("../src/shared/Economy")
local UpgradeConfig = require("../src/shared/Config/UpgradeConfig")

local tests = {}

local function input(overrides: { [string]: any }): any
	local base = {
		baseFluff = 3,
		isStarter = false,
		priorCatches = 5,
		lastFluffAt = nil,
		now = 1000,
		recatchSeconds = 120,
		collectionFull = false,
		fullBonus = 2,
	}
	for k, v in overrides do
		base[k] = v
	end
	return base
end

tests["Economy: a normal catch pays the type's fluff"] = function()
	assert(Economy.fluffForCatch(input({})) == 3, "expected 3")
end

tests["Economy: the starter cloud pays only on the very first catch"] = function()
	assert(Economy.fluffForCatch(input({ isStarter = true, priorCatches = 0 })) == 3, "first catch unpaid")
	assert(Economy.fluffForCatch(input({ isStarter = true, priorCatches = 1 })) == 0, "starter farmed")
end

tests["Economy: the same cloud pays at most once per recatch window"] = function()
	assert(Economy.fluffForCatch(input({ lastFluffAt = 1000 - 60 })) == 0, "paid inside the window")
	assert(Economy.fluffForCatch(input({ lastFluffAt = 1000 - 120 })) == 3, "unpaid at the window edge")
	assert(Economy.fluffForCatch(input({ lastFluffAt = 1000 - 500 })) == 3, "unpaid after the window")
end

tests["Economy: a full collection adds the bonus"] = function()
	assert(Economy.fluffForCatch(input({ collectionFull = true })) == 5, "expected 3 + 2")
end

tests["Economy: a full collection inside the window still pays nothing"] = function()
	assert(
		Economy.fluffForCatch(input({ collectionFull = true, lastFluffAt = 990 })) == 0,
		"bonus bypassed limit"
	)
end

tests["Economy: broken fluff values pay nothing"] = function()
	assert(Economy.fluffForCatch(input({ baseFluff = 0 / 0 })) == 0, "NaN paid")
	assert(Economy.fluffForCatch(input({ baseFluff = -4 })) == 0, "negative paid")
	assert(Economy.fluffForCatch(input({ baseFluff = 2.7 })) == 2, "fraction not floored")
end

tests["Economy: addToBalance adds, spends and caps"] = function()
	assert(Economy.addToBalance(10, 5, 100) == 15, "add")
	assert(Economy.addToBalance(10, -10, 100) == 0, "spend to zero")
	assert(Economy.addToBalance(90, 50, 100) == 100, "not capped")
end

tests["Economy: addToBalance refuses overspending and bad numbers"] = function()
	assert(Economy.addToBalance(5, -6, 100) == nil, "allowed going negative")
	assert(Economy.addToBalance(5, 0 / 0, 100) == nil, "accepted NaN")
	assert(Economy.addToBalance(5, math.huge, 100) == nil, "accepted infinity")
	assert(Economy.addToBalance(5, 1.5, 100) == nil, "accepted a fraction")
end

local function rich(): any
	local data = DataSchema.template()
	data.currency = 10_000
	data.fluff = 10_000
	return data
end

tests["Economy: buying an upgrade pays both costs and raises the level"] = function()
	local data = rich()
	local tier = UpgradeConfig.net.tiers[1]
	assert(Economy.buyUpgrade(data, "net", UpgradeConfig))
	assert(data.upgrades.net == 1, "level not raised")
	assert(data.currency == 10_000 - tier.sunbeams and data.fluff == 10_000 - tier.fluff, "wrong cost")
end

tests["Economy: an upgrade needs both Sunbeams and fluff"] = function()
	local data = rich()
	data.fluff = 0
	local ok, err = Economy.buyUpgrade(data, "net", UpgradeConfig)
	assert(not ok and err == "cant_afford", tostring(err))
	assert(data.currency == 10_000 and data.upgrades.net == 0, "refused purchase changed the save")
end

tests["Economy: unknown upgrades are refused"] = function()
	local data = rich()
	assert(select(2, Economy.buyUpgrade(data, "rocket", UpgradeConfig)) == "bad_upgrade", "unknown id")
	assert(
		select(2, Economy.buyUpgrade(data, "plots", UpgradeConfig)) == "bad_upgrade",
		"retired plots upgrade (D31)"
	)
	assert(select(2, Economy.buyUpgrade(data, 5, UpgradeConfig)) == "bad_upgrade", "non-string id")
end

tests["Economy: upgrade effects by level"] = function()
	assert(Economy.upgradeEffect(UpgradeConfig.net, 0, 1) == 1, "level 0 not default")
	assert(Economy.upgradeEffect(UpgradeConfig.net, 2, 1) == UpgradeConfig.net.tiers[2].effect, "level 2")
	assert(
		Economy.upgradeEffect(UpgradeConfig.net, 99, 1)
			== UpgradeConfig.net.tiers[#UpgradeConfig.net.tiers].effect,
		"past max"
	)
	assert(Economy.upgradeEffect(UpgradeConfig.net, "x", 1) == 1, "broken level")
end

return tests

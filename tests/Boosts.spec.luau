--!strict
-- Paid boosts and their guardrails (D7, Robux war room 2026-12-10).
local Boosts = require("../src/shared/Boosts")
local RobuxConfig = require("../src/shared/Config/RobuxConfig")

local tests = {}

local OPEN = { randomRestricted = false, paidTradingAllowed = true }

-- A copy of the config with every pass and product switched on (ids > 0).
-- A copy of the config with every pass and product switched off (ids 0).
local function offConfig(): any
	local cfg = table.clone(RobuxConfig :: any)
	cfg.Passes = {}
	for id, pass in (RobuxConfig :: any).Passes do
		cfg.Passes[id] = table.clone(pass)
		cfg.Passes[id].id = 0
	end
	cfg.Products = {}
	for id, product in (RobuxConfig :: any).Products do
		cfg.Products[id] = table.clone(product)
		cfg.Products[id].id = 0
	end
	return cfg
end

local function onConfig(): any
	local cfg = table.clone(RobuxConfig :: any)
	cfg.Passes = {}
	for id, pass in (RobuxConfig :: any).Passes do
		cfg.Passes[id] = table.clone(pass)
		cfg.Passes[id].id = 1000
	end
	cfg.Products = {}
	for id, product in (RobuxConfig :: any).Products do
		cfg.Products[id] = table.clone(product)
		cfg.Products[id].id = 2000
	end
	return cfg
end

-- Launch plan L2 (2026-12-14): only these three passes are on at launch.
local LAUNCH_PASSES = { DoubleSunbeams = true, VIP = true, SupporterPack = true }

tests["Boosts: only the three launch passes are on, every product is off"] = function()
	for id, pass in (RobuxConfig :: any).Passes do
		if LAUNCH_PASSES[id] then
			assert(pass.id > 0, id .. " launch pass has no id")
		else
			assert(pass.id == 0, id .. " pass is switched on in config")
		end
	end
	for id, product in (RobuxConfig :: any).Products do
		assert(product.id == 0, id .. " product is switched on in config")
	end
end

tests["Boosts: with everything off, owning a pass changes nothing"] = function()
	local cfg = offConfig()
	local owned = { LuckyCatch = true, DoubleSunbeams = true, FastPens = true, ExtraPen = true }
	assert(Boosts.paidLuck(cfg, owned, 1e9, 0, OPEN) == 1, "luck from an off pass")
	assert(Boosts.sunbeamMultiplier(cfg, owned) == 1, "Sunbeams from an off pass")
	assert(Boosts.penRate(cfg, owned) == 1, "pen rate from an off pass")
	assert(Boosts.extraPens(cfg, owned) == 0, "a pen from an off pass")
end

tests["Boosts: Lucky Catch and Server Luck stack up to the cap"] = function()
	local cfg = onConfig()
	assert(Boosts.paidLuck(cfg, {}, nil, 0, OPEN) == 1, "luck with nothing bought")
	assert(Boosts.paidLuck(cfg, { LuckyCatch = true }, nil, 0, OPEN) == 1.5, "Lucky Catch alone")
	assert(Boosts.paidLuck(cfg, {}, 100, 50, OPEN) == 2, "Server Luck alone")
	assert(Boosts.paidLuck(cfg, {}, 100, 100, OPEN) == 1, "Server Luck after it ended")
	local both = Boosts.paidLuck(cfg, { LuckyCatch = true }, 100, 50, OPEN)
	assert(both == cfg.MaxPaidLuck, "both together pass the cap: " .. both)
end

tests["Boosts: a player restricted from paid random items gets no paid luck"] = function()
	local cfg = onConfig()
	local luck = Boosts.paidLuck(cfg, { LuckyCatch = true }, 100, 50, Boosts.STRICT_POLICY)
	assert(luck == 1, "restricted player got paid luck " .. luck)
end

tests["Boosts: a config typo can't pass a cap or go below 1"] = function()
	local cfg = onConfig()
	cfg.Passes.LuckyCatch.luck = 50
	cfg.Passes.DoubleSunbeams.sunbeams = 10
	cfg.Passes.FastPens.penRate = 0.2
	cfg.Passes.ExtraPen.pens = 9
	local owned = { LuckyCatch = true, DoubleSunbeams = true, FastPens = true, ExtraPen = true }
	assert(Boosts.paidLuck(cfg, owned, nil, 0, OPEN) == cfg.MaxPaidLuck, "luck over the cap")
	assert(Boosts.sunbeamMultiplier(cfg, owned) == cfg.MaxSunbeams, "Sunbeams over the cap")
	assert(Boosts.penRate(cfg, owned) == 1, "a pen rate below 1")
	assert(Boosts.extraPens(cfg, owned) == cfg.MaxExtraPens, "pens over the cap")
end

tests["Boosts: Server Luck time stacks up to the most minutes"] = function()
	local cfg = onConfig()
	local first = Boosts.extendServerLuck(cfg, nil, 0)
	assert(first == 15 * 60, "one buy runs 15 minutes")
	local second = Boosts.extendServerLuck(cfg, first, 60)
	assert(second == 30 * 60, "a second buy adds 15 minutes")
	local t = nil
	for _ = 1, 10 do
		t = Boosts.extendServerLuck(cfg, t, 0)
	end
	assert(t == cfg.MaxServerLuckMinutes * 60, "stacked past the most minutes")
end

tests["Boosts: lucky clouds move only between players allowed to trade paid items"] = function()
	assert(Boosts.luckyMayMove(OPEN, OPEN), "two allowed players")
	assert(not Boosts.luckyMayMove(OPEN, Boosts.STRICT_POLICY), "the receiver may not")
	assert(not Boosts.luckyMayMove(Boosts.STRICT_POLICY, OPEN), "the giver may not")
end

tests["Boosts: lucky uids and union"] = function()
	local data = { clouds = { ["1"] = { lucky = true }, ["2"] = {}, ["3"] = { lucky = true } } }
	local lucky = Boosts.luckyUids(data)
	assert(lucky["1"] and lucky["3"] and not lucky["2"], "lucky set")
	local both = Boosts.union({ ["7"] = true }, lucky)
	assert(both["7"] and both["1"] and both["3"], "union keeps both")
	assert(next(Boosts.union(nil, nil)) == nil, "union of nothing is empty")
end

tests["Boosts: odds add up to 100% and paid luck moves them up"] = function()
	local RarityConfig = require("../src/shared/Config/RarityConfig")
	local rarity = RarityConfig :: any
	for _, luck in { 1, 1.5, 2, 5, 10 } do
		local sum = 0
		for _, row in Boosts.odds(rarity, luck) do
			sum += row.percent
		end
		assert(math.abs(sum - 100) < 1e-9, "odds sum to " .. sum .. " at luck " .. luck)
	end
	local base = Boosts.odds(rarity, 1)
	local lucky = Boosts.odds(rarity, 2)
	assert(base[1].id == "Common" and base[1].percent == 60, "Common is 60% with no luck")
	assert(lucky[1].percent < base[1].percent, "luck didn't lower Common")
	assert(lucky[#lucky].percent > base[#base].percent, "luck didn't raise the top tier")
	assert(Boosts.odds(rarity, 0.2)[1].percent == 60, "luck below 1 made rare clouds rarer")
end

tests["Boosts: percentages read cleanly"] = function()
	local cases = {
		{ 60, "60%" },
		{ 25, "25%" },
		{ 4, "4%" },
		{ 4.5, "4.5%" },
		{ 0.9, "0.9%" },
		{ 0.09, "0.09%" },
		{ 0.01, "0.01%" },
		{ 0.0123, "0.012%" },
		{ 100, "100%" },
		{ 0, "0%" },
	}
	for _, c in cases do
		local got = Boosts.formatPercent(c[1])
		assert(got == c[2], tostring(c[1]) .. " read as " .. got)
	end
	local line = Boosts.oddsLine(require("../src/shared/Config/RarityConfig") :: any, 1)
	assert(string.find(line, "Secret 0.01%", 1, true), "odds line: " .. line)
end

tests["Boosts: pen boost is Fast Pens times 2x Sunbeams, and Sunbeams round down"] = function()
	local cfg = onConfig()
	assert(Boosts.penBoost(cfg, {}) == 1, "pen boost with nothing")
	assert(Boosts.penBoost(cfg, { FastPens = true }) == 1.5, "Fast Pens alone")
	assert(Boosts.penBoost(cfg, { DoubleSunbeams = true }) == 2, "2x Sunbeams alone")
	assert(Boosts.penBoost(cfg, { FastPens = true, DoubleSunbeams = true }) == 3, "both")
	assert(Boosts.sunbeams(cfg, { DoubleSunbeams = true }, 75) == 150, "2x quest reward")
	assert(Boosts.sunbeams(cfg, {}, 75) == 75, "no pass, same reward")
	assert(Boosts.sunbeams(cfg, { DoubleSunbeams = true }, -5) == 0, "never negative")
	assert(Boosts.sunbeams(offConfig(), { DoubleSunbeams = true }, 75) == 75, "off pass doubled")
end

tests["Boosts: a pen boost raises the pen rate and its hold together"] = function()
	local Pens = require("../src/shared/Pens")
	local DataSchema = require("../src/shared/DataSchema")
	local base = DataSchema.penCtx() :: any
	local boosted = table.clone(base)
	boosted.boost = 3
	local entry = { type = "Sunny", caughtAt = 0 }
	local r1, r3 = Pens.rate(base, entry), Pens.rate(boosted, entry)
	assert(r1 > 0 and math.abs(r3 - r1 * 3) < 1e-9, "boosted rate " .. r3 .. " vs " .. r1)
	local data = { clouds = { ["1"] = entry } }
	local pen = { uid = "1", pending = 0, since = 0 }
	local held1 = Pens.held(base, data, pen, 1e9)
	local held3 = Pens.held(boosted, data, pen, 1e9)
	assert(math.abs(held3 - held1 * 3) < 1e-6, "the hold didn't grow with the rate")
end

tests["Boosts: the VIP chest comes once a day, scales with pens, and never when off"] = function()
	local cfg = onConfig()
	local vip = cfg.Passes.VIP
	local s, f = Boosts.vipChest(cfg, { VIP = true }, nil, 100, 0)
	assert(s == vip.chestSunbeams and f == vip.chestFluff, "first chest")
	assert(Boosts.vipChest(cfg, { VIP = true }, 100, 100, 0) == nil, "a second chest the same day")
	assert(Boosts.vipChest(cfg, { VIP = true }, 99, 100, 0) ~= nil, "no chest the next day")
	assert(Boosts.vipChest(cfg, { VIP = true }, "junk", 100, 0) ~= nil, "junk day blocked the chest")
	local big = Boosts.vipChest(cfg, { VIP = true }, nil, 100, 50)
	assert(big == vip.chestPenMinutes * 60 * 50, "chest didn't follow pen income: " .. tostring(big))
	assert(Boosts.vipChest(cfg, {}, nil, 100, 0) == nil, "a chest without VIP")
	assert(Boosts.vipChest(offConfig(), { VIP = true }, nil, 100, 0) == nil, "a chest while VIP is off")
end

tests["Boosts: tags show only for owned, switched-on passes"] = function()
	local cfg = onConfig()
	assert(Boosts.tagFor(cfg, {}) == nil, "a tag with nothing owned")
	assert(Boosts.tagFor(cfg, { VIP = true }) == cfg.Passes.VIP.tag, "VIP tag")
	local both = Boosts.tagFor(cfg, { VIP = true, SupporterPack = true })
	assert(
		both and string.find(both, "VIP", 1, true) and string.find(both, "Supporter", 1, true),
		"both tags"
	)
	assert(Boosts.tagFor(offConfig(), { VIP = true }) == nil, "a tag while VIP is off")
end

return tests

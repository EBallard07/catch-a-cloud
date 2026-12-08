--!strict
-- Rarity rolls (D31 S1, PLAN.md section 26).
local Rarity = require("../src/shared/Rarity")
local RarityConfig = require("../src/shared/Config/RarityConfig")

local cfg = RarityConfig :: any
local tests = {}

tests["Rarity: every tier in Order has a definition and positive weight"] = function()
	assert(#cfg.Order == 7, "seven tiers")
	local lastIncome = 0
	for _, id in cfg.Order do
		local t = cfg.Tiers[id]
		assert(t and t.weight > 0, id .. " has a weight")
		assert(t.income > lastIncome, id .. " earns more than the tier below")
		lastIncome = t.income
	end
	assert(cfg.Tiers[cfg.StarterTier], "starter tier exists")
end

tests["Rarity: the roll walks the weights in order"] = function()
	assert(Rarity.roll(cfg, 0, 1) == "Common", "bottom of the range is Common")
	assert(Rarity.roll(cfg, 0.999999, 1) == "Secret", "top of the range is Secret")
	assert(Rarity.roll(cfg, 1, 1) == "Secret", "u = 1 is clamped, not out of range")
	assert(Rarity.roll(cfg, -5, 1) == "Common", "negative u is clamped")
	assert(Rarity.roll(cfg, 0 / 0, 1) == "Common", "NaN rolls Common")
end

tests["Rarity: Luck shifts odds upward and never below the base"] = function()
	local base = Rarity.chances(cfg, 1)
	local lucky = Rarity.chances(cfg, 3)
	assert(lucky.Common < base.Common, "Luck lowers the Common chance")
	assert(lucky.Legendary > base.Legendary, "Luck raises Legendary")
	local low = Rarity.chances(cfg, 0.2)
	assert(math.abs(low.Common - base.Common) < 1e-9, "Luck below 1 counts as 1")
	local sum = 0
	for _, c in lucky do
		sum += c
	end
	assert(math.abs(sum - 1) < 1e-9, "chances add up to 1")
end

tests["Rarity: a roll matches the chances over many draws"] = function()
	local counts = {}
	local n = 20000
	for i = 1, n do
		local tier = Rarity.roll(cfg, (i - 0.5) / n, 1)
		counts[tier] = (counts[tier] or 0) + 1
	end
	local chances = Rarity.chances(cfg, 1)
	assert(math.abs(counts.Common / n - chances.Common) < 0.001, "Common share matches")
	assert(math.abs(counts.Rare / n - chances.Rare) < 0.001, "Rare share matches")
end

tests["Rarity: unknown tiers read as Common and next stops at the top"] = function()
	assert(Rarity.of(cfg, nil) == "Common", "missing tier is Common")
	assert(Rarity.of(cfg, "Shiny") == "Common", "unknown tier is Common")
	assert(Rarity.incomeMultiplier(cfg, "Epic") == cfg.Tiers.Epic.income, "income multiplier")
	assert(Rarity.next(cfg, "Common") == "Uncommon", "Common fuses up to Uncommon")
	assert(Rarity.next(cfg, "Secret") == nil, "Secret is the top")
	assert(Rarity.rank(cfg, "Mythic") == 6, "rank")
end

return tests

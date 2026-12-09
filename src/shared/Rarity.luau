--!strict
-- Rarity rules (D31 S1, PLAN.md section 26). Pure Luau: the config is passed
-- in, so Lune can test every rule. The server rolls; the client only reads.

local Rarity = {}

export type Config = {
	Order: { string },
	Tiers: { [string]: { weight: number, income: number, fluff: number } },
	StarterTier: string,
}

-- Is this a real tier name?
function Rarity.isTier(cfg: Config, tier: any): boolean
	return type(tier) == "string" and cfg.Tiers[tier] ~= nil
end

-- The tier a cloud has; a missing or unknown tier reads as the lowest.
function Rarity.of(cfg: Config, tier: any): string
	return if Rarity.isTier(cfg, tier) then tier else cfg.Order[1]
end

-- 1 for the lowest tier, #Order for the highest.
function Rarity.rank(cfg: Config, tier: any): number
	local id = Rarity.of(cfg, tier)
	return table.find(cfg.Order, id) or 1
end

-- Each tier's weight after Luck. Luck below 1 counts as 1, so nothing can
-- make rare clouds rarer than a starter net does.
function Rarity.weights(cfg: Config, luck: number?): { number }
	local l = math.max(1, if type(luck) == "number" and luck == luck then luck else 1)
	local out = {}
	for i, id in cfg.Order do
		local w = cfg.Tiers[id].weight
		out[i] = if i == 1 then w else w * l
	end
	return out
end

-- Rolls a tier from `u` in [0, 1). The caller supplies `u` (math.random on the
-- server, fixed values in tests) so the roll is deterministic when tested.
function Rarity.roll(cfg: Config, u: number, luck: number?): string
	local weights = Rarity.weights(cfg, luck)
	local total = 0
	for _, w in weights do
		total += w
	end
	local pick = math.clamp(if u == u then u else 0, 0, 0.999999999) * total
	for i, w in weights do
		if pick < w then
			return cfg.Order[i]
		end
		pick -= w
	end
	return cfg.Order[1]
end

-- The chance of each tier, 0 to 1, for display ("1 in 1,000").
function Rarity.chances(cfg: Config, luck: number?): { [string]: number }
	local weights = Rarity.weights(cfg, luck)
	local total = 0
	for _, w in weights do
		total += w
	end
	local out = {}
	for i, id in cfg.Order do
		out[id] = weights[i] / total
	end
	return out
end

function Rarity.incomeMultiplier(cfg: Config, tier: any): number
	return cfg.Tiers[Rarity.of(cfg, tier)].income
end

function Rarity.fluffMultiplier(cfg: Config, tier: any): number
	return cfg.Tiers[Rarity.of(cfg, tier)].fluff
end

-- The tier above, or nil at the top (fusing, S6).
function Rarity.next(cfg: Config, tier: any): string?
	return cfg.Order[Rarity.rank(cfg, tier) + 1]
end

return Rarity

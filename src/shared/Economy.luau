--!strict
-- Pure economy rules (D4, D17): catch rewards with anti-farm limits and safe
-- balance math. No Roblox globals, so Lune tests every rule. EconomyService is
-- the only caller that applies these to a save.

local Economy = {}

export type CatchRewardInput = {
	baseFluff: number, -- fluff this cloud type pays (CloudTypes.fluff)
	isStarter: boolean, -- the easy cloud by spawn
	priorCatches: number, -- catches this player made before this one (all time)
	lastFluffAt: number?, -- when this cloud last paid this player fluff, if ever
	now: number,
	recatchSeconds: number, -- EconomyConfig.FluffRecatchSeconds
	collectionFull: boolean, -- the catch could not join the collection
	fullBonus: number, -- EconomyConfig.CollectionFullBonusFluff
}

-- Fluff for one successful catch.
--   * The starter cloud pays only on a player's very first catch, so it can't be farmed.
--   * The same cloud pays at most once per `recatchSeconds` for each player.
--   * A catch that can't join a full collection pays a small bonus instead.
function Economy.fluffForCatch(input: CatchRewardInput): number
	if input.isStarter and input.priorCatches > 0 then
		return 0
	end
	local last = input.lastFluffAt
	if last ~= nil and input.now - last < input.recatchSeconds then
		return 0
	end
	local fluff = input.baseFluff
	if input.collectionFull then
		fluff += input.fullBonus
	end
	if fluff ~= fluff then
		return 0
	end
	return math.max(0, math.floor(fluff))
end

-- Adds `delta` (may be negative) to a balance. Returns the new balance, or nil
-- if the input is not a safe whole number or the result would leave 0..max.
function Economy.addToBalance(balance: number, delta: number, max: number): number?
	for _, n in { balance, delta } do
		if type(n) ~= "number" or n ~= n or math.abs(n) == math.huge or n ~= math.floor(n) then
			return nil
		end
	end
	local result = balance + delta
	if result < 0 then
		return nil
	end
	return math.min(result, max)
end

type Tier = { sunbeams: number, fluff: number, effect: number }
type Upgrade = { tiers: { Tier } }

-- The effect of an upgrade at `level`, or `default` at level 0 or for a broken level.
function Economy.upgradeEffect(upgrade: Upgrade, level: any, default: number): number
	if type(level) ~= "number" or level < 1 then
		return default
	end
	local tier = upgrade.tiers[math.min(math.floor(level), #upgrade.tiers)]
	return if tier then tier.effect else default
end

-- Buys the next tier of `upgradeId`. Checks everything first, then pays both
-- costs and raises the level. The plots upgrade also unlocks its plot.
function Economy.buyUpgrade(data: any, upgradeId: any, upgrades: { [string]: Upgrade }): (boolean, string?)
	local upgrade = type(upgradeId) == "string" and upgrades[upgradeId] or nil
	local level = upgrade and data.upgrades[upgradeId]
	if not upgrade or type(level) ~= "number" then
		return false, "bad_upgrade"
	end
	local tier = upgrade.tiers[level + 1]
	if not tier then
		return false, "maxed"
	end
	local sunbeams = Economy.addToBalance(data.currency, -tier.sunbeams, math.huge)
	local fluff = Economy.addToBalance(data.fluff, -tier.fluff, math.huge)
	if sunbeams == nil or fluff == nil then
		return false, "cant_afford"
	end
	local plot = if upgradeId == "plots" then data.plots[tier.effect] else nil
	if upgradeId == "plots" and not plot then
		return false, "bad_upgrade"
	end

	data.currency = sunbeams
	data.fluff = fluff
	data.upgrades[upgradeId] = level + 1
	if plot then
		plot.unlocked = true
	end
	return true, nil
end

return Economy

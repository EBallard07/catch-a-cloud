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

return Economy

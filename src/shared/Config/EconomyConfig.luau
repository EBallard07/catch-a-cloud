--!strict
-- Economy numbers (D4, D17). All placeholders, tuned in playtests. Change values
-- here, not in code.

local EconomyConfig = {
	-- Cloud fluff per catch comes from each cloud type (CloudTypes.fluff).
	FluffRecatchSeconds = 120, -- the same cloud pays fluff at most this often per player
	CollectionFullBonusFluff = 2, -- extra fluff when a catch can't join a full collection

	MaxBalance = 1_000_000_000, -- hard ceiling for currency and fluff, guards against overflow
}

return EconomyConfig

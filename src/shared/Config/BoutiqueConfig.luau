--!strict
-- D54 (Emile approved 2026-12-14): the Sky Boutique stall sells existing Roblox
-- Marketplace avatar accessories (made by other creators) through Roblox's own
-- purchase prompt. Items are looks only: no gameplay effect, no save data.
--
-- Enabled stays false and Items stays empty until Emile says yes to the exact
-- item list (D54: "the stall's item list needs its own yes"). Claude proposes,
-- Emile approves, then the ids go in here and Enabled becomes true.

return {
	Enabled = false,
	-- { assetId = <Marketplace asset id>, note = "why it was picked" } in shelf order.
	-- An assetId of 0 is ignored.
	Items = {} :: { { assetId: number, note: string? } },
	MaxItems = 48, -- the shelf never grows past this
	InfoCacheSeconds = 600, -- how long a Marketplace answer is reused
	FailCacheSeconds = 60, -- how long a failed lookup is not retried
	MaxTryOns = 3, -- items one player can try on at once
	ListRate = { rate = 0.5, burst = 3 }, -- BoutiqueList calls per second, burst
	ActRate = { rate = 1, burst = 4 }, -- BoutiqueTryOn and BoutiqueTakeOff
}

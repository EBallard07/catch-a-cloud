--!strict
-- D54 (Emile approved 2026-12-14): the Sky Boutique stall sells existing Roblox
-- Marketplace avatar accessories (made by other creators) through Roblox's own
-- purchase prompt. Items are looks only: no gameplay effect, no save data.
--
-- The item list below is the one Emile approved on 2026-12-14 08:33 UTC
-- ("Approve all 15"). Any change to the list needs his yes again.

return {
	Enabled = true,
	-- { assetId = <Marketplace asset id>, note = "why it was picked" } in shelf order.
	-- An assetId of 0 is ignored.
	Items = {
		{ assetId = 119934643965525, note = "Starwisp, Roblox, free" },
		{ assetId = 376527500, note = "Orange Shades, Roblox, free" },
		{ assetId = 376526673, note = "Stylish Aviators, Roblox, free" },
		{ assetId = 10658698, note = "Umbrella Hat, Roblox" },
		{ assetId = 10479954039, note = "Fluffy Cloud Earmuffs White, Avaeta" },
		{ assetId = 10479980603, note = "Fluffy Cloud Earmuffs Blue, Avaeta" },
		{ assetId = 6564335857, note = "Cloud Circle Glasses, Sarabxlla" },
		{ assetId = 13777598273, note = "Pastel Blue Cloud Wings, DuckXander" },
		{ assetId = 13780569440, note = "Pastel Pink Cloud Wings, DuckXander" },
		{ assetId = 7797165788, note = "cloud bag 3.0, glowlez" },
		{ assetId = 5031622770, note = "Back Kite: Just Peachy, Aotrou" },
		{ assetId = 5031630104, note = "Back Kite: Mint Maze, Aotrou" },
		{ assetId = 14675226609, note = "Kawaii Bow Kite Lemon Yellow, Erythia" },
		{ assetId = 5197164602, note = "Frog Umbrella, Lukacors" },
		{ assetId = 7800146005, note = "Sun Necklace (Gold), Monkeybit29" },
	} :: { { assetId: number, note: string? } },
	MaxItems = 48, -- the shelf never grows past this
	InfoCacheSeconds = 600, -- how long a Marketplace answer is reused
	FailCacheSeconds = 60, -- how long a failed lookup is not retried
	MaxTryOns = 3, -- items one player can try on at once
	ListRate = { rate = 0.5, burst = 3 }, -- BoutiqueList calls per second, burst
	ActRate = { rate = 1, burst = 4 }, -- BoutiqueTryOn and BoutiqueTakeOff
}

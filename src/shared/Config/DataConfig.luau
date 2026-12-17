--!strict
-- Saving settings (D5). Change values here, not in code.

local DataConfig = {
	StoreName = "PlayerData", -- live DataStore used by published servers
	StudioStoreName = "PlayerData_Test", -- Studio always uses a separate store, so tests never touch real saves
	KeyPrefix = "Player_",

	OfflineCapSeconds = 2 * 60 * 60, -- D5: offline growth is capped at 2 hours
	CollectionCap = 200, -- most clouds one player can own (bounds profile size)

	-- W5 (Emile approved 2026-12-17): closed-alpha testers are every save that
	-- already exists when the Alpha flag ships, plus new saves first loaded
	-- before this moment (UTC seconds): when the game goes public. Emile,
	-- 2026-12-17: "I will go public at 2pm PST." Fri 2026-12-18 14:00 PT (22:00 UTC).
	AlphaCutoffUtc = 1797631200,

	LoadFailMessage = "We couldn't load your save. Please rejoin in a moment.",
	DataErrorMessage = "Something looks wrong with your save, so we stopped to keep it safe. Please rejoin.",
	SessionEndMessage = "Your save was opened on another server. Please rejoin.",
}

return DataConfig

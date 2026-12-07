--!strict
-- Saving settings (D5). Change values here, not in code.

local DataConfig = {
	StoreName = "PlayerData", -- live DataStore used by published servers
	StudioStoreName = "PlayerData_Test", -- Studio always uses a separate store, so tests never touch real saves
	KeyPrefix = "Player_",

	OfflineCapSeconds = 2 * 60 * 60, -- D5: offline growth is capped at 2 hours
	CollectionCap = 200, -- most clouds one player can own (bounds profile size)

	LoadFailMessage = "We couldn't load your save. Please rejoin in a moment.",
	DataErrorMessage = "Something looks wrong with your save, so we stopped to keep it safe. Please rejoin.",
	SessionEndMessage = "Your save was opened on another server. Please rejoin.",
}

return DataConfig

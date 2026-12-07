--!strict
-- Garden plants (D16). A plant grows only while its plot has a cloud of the
-- weather it needs. All numbers are placeholders, tuned in playtests.

export type PlantType = {
	id: string,
	displayName: string,
	weather: string, -- cloud type the plot needs: Sunny, Rainy or Windy
	price: number, -- Sunbeams per seed
	growSeconds: number, -- seconds from planted to ready with a matching cloud
	reward: number, -- Sunbeams paid on harvest
	starter: boolean, -- the cheap plant whose seeds can be free (see Garden.seedPrice)
	order: number, -- display order
}

local PlantTypes: { [string]: PlantType } = {
	SunMelon = {
		id = "SunMelon",
		displayName = "Sun Melon",
		weather = "Sunny",
		price = 5,
		growSeconds = 120,
		reward = 12,
		starter = true,
		order = 1,
	},
	RainLily = {
		id = "RainLily",
		displayName = "Rain Lily",
		weather = "Rainy",
		price = 15,
		growSeconds = 300,
		reward = 40,
		starter = false,
		order = 2,
	},
	BreezeBerry = {
		id = "BreezeBerry",
		displayName = "Breeze Berry",
		weather = "Windy",
		price = 30,
		growSeconds = 600,
		reward = 90,
		starter = false,
		order = 3,
	},
}

return PlantTypes

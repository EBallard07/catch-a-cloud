--!strict
-- Sky Worlds (D25, PLAN.md section 20). The Meadow is the hub: the shared
-- island and the home islands, always open. Other worlds are islands placed
-- in Workspace/World/Worlds/<id>, opened once with Sunbeams earned in play
-- (never Robux). Prices are placeholders, tuned from playtest telemetry.

export type World = {
	id: string,
	displayName: string,
	price: number, -- Sunbeams to open; 0 means always open
	order: number,
	tagline: string, -- one line on the unlock card
}

local WorldConfig = {
	Hub = "Meadow",
	Order = { "Meadow", "CandySky", "StarryNight" },
	Worlds = {
		Meadow = {
			id = "Meadow",
			displayName = "Cloud Meadow",
			price = 0,
			order = 1,
			tagline = "Home sweet sky.",
		},
		CandySky = {
			id = "CandySky",
			displayName = "Candy Sky",
			price = 1500,
			order = 2,
			tagline = "Cotton Candy and Bubblegum clouds float here!",
		},
		StarryNight = {
			id = "StarryNight",
			displayName = "Starry Night",
			price = 4000,
			order = 3,
			tagline = "Glowing Moon Clouds and Star Puffs come out at night!",
		},
	} :: { [string]: World },

	PortalRange = 14, -- studs from a portal's Gate the server accepts a trip
	TravelCooldown = 2, -- seconds between two trips by one player
	TouchRange = 7, -- the client asks to travel at this distance from a Gate
}

return WorldConfig

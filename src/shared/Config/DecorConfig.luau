--!strict
-- Island decor (D27 S5): items placed in an island's decor slots. Bought with
-- Sunbeams in the island shop, won from Giant Clouds or given as gifts; never
-- sold for Robux and never random for money. Each item is a model built from
-- parts from its shape in DecorShapes.luau, by IslandBuilder.

export type Item = {
	id: string,
	displayName: string,
	icon: string,
	price: number,
	points: number,
	order: number,
}

local DecorConfig = {
	Items = {
		Lamp = { id = "Lamp", displayName = "Sun Lamp", icon = "💡", price = 100, points = 10, order = 1 },
		FlowerArch = {
			id = "FlowerArch",
			displayName = "Flower Arch",
			icon = "🌸",
			price = 300,
			points = 25,
			order = 2,
		},
		Swing = {
			id = "Swing",
			displayName = "Cloud Swing",
			icon = "🪁",
			price = 500,
			points = 40,
			order = 3,
		},
		Fountain = {
			id = "Fountain",
			displayName = "Fountain",
			icon = "⛲",
			price = 9000,
			points = 60,
			order = 4,
		},
		CloudStatue = {
			id = "CloudStatue",
			displayName = "Cloud Statue",
			icon = "☁️",
			price = 15000,
			points = 90,
			order = 5,
		},
		RainbowArch = {
			id = "RainbowArch",
			displayName = "Rainbow Arch",
			icon = "🌈",
			price = 22500,
			points = 130,
			order = 6,
		},
		Treehouse = {
			id = "Treehouse",
			displayName = "Treehouse",
			icon = "🌳",
			price = 37500,
			points = 200,
			order = 7,
		},
		Lighthouse = {
			id = "Lighthouse",
			displayName = "Lighthouse",
			icon = "🗼",
			price = 62500,
			points = 300,
			order = 8,
		},
		CloudWhale = {
			id = "CloudWhale",
			displayName = "Cloud Whale",
			icon = "🐋",
			price = 100000,
			points = 450,
			order = 9,
		},
		-- D49 showpiece items. Prices and points are PLACEHOLDERS until tuned.
		Gazebo = {
			id = "Gazebo",
			displayName = "Cloud Gazebo",
			icon = "🛖",
			price = 40000,
			points = 500,
			order = 10,
		},
		HedgeMaze = {
			id = "HedgeMaze",
			displayName = "Hedge Maze",
			icon = "🌿",
			price = 55000,
			points = 580,
			order = 11,
		},
		Windmill = {
			id = "Windmill",
			displayName = "Sky Windmill",
			icon = "🌬️",
			price = 75000,
			points = 660,
			order = 12,
		},
		CloudFountain = {
			id = "CloudFountain",
			displayName = "Cloud Fountain",
			icon = "⛲",
			price = 95000,
			points = 740,
			order = 13,
		},
		BalloonDock = {
			id = "BalloonDock",
			displayName = "Balloon Dock",
			icon = "🎈",
			price = 120000,
			points = 820,
			order = 14,
		},
		StatueGarden = {
			id = "StatueGarden",
			displayName = "Statue Garden",
			icon = "🗿",
			price = 145000,
			points = 900,
			order = 15,
		},
		CrystalTree = {
			id = "CrystalTree",
			displayName = "Crystal Tree",
			icon = "💎",
			price = 175000,
			points = 980,
			order = 16,
		},
		Carousel = {
			id = "Carousel",
			displayName = "Cloud Carousel",
			icon = "🎠",
			price = 200000,
			points = 1060,
			order = 17,
		},
		Bandstand = {
			id = "Bandstand",
			displayName = "Bandstand",
			icon = "🎺",
			price = 225000,
			points = 1130,
			order = 18,
		},
		Topiary = {
			id = "Topiary",
			displayName = "Topiary Animals",
			icon = "🐇",
			price = 250000,
			points = 1200,
			order = 19,
		},
	} :: { [string]: Item },
	MaxOwned = 99, -- of one item
	MaxModelWidth = 16, -- studs across at scale 1, for Codex's Templates/Decor models (2 x IslandConfig.MaxDecorReach, D49)
}

return DecorConfig

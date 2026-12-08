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
			price = 900,
			points = 60,
			order = 4,
		},
		CloudStatue = {
			id = "CloudStatue",
			displayName = "Cloud Statue",
			icon = "☁️",
			price = 1500,
			points = 90,
			order = 5,
		},
		RainbowArch = {
			id = "RainbowArch",
			displayName = "Rainbow Arch",
			icon = "🌈",
			price = 2250,
			points = 130,
			order = 6,
		},
		Treehouse = {
			id = "Treehouse",
			displayName = "Treehouse",
			icon = "🌳",
			price = 3750,
			points = 200,
			order = 7,
		},
		Lighthouse = {
			id = "Lighthouse",
			displayName = "Lighthouse",
			icon = "🗼",
			price = 6250,
			points = 300,
			order = 8,
		},
		CloudWhale = {
			id = "CloudWhale",
			displayName = "Cloud Whale",
			icon = "🐋",
			price = 10000,
			points = 450,
			order = 9,
		},
	} :: { [string]: Item },
	MaxOwned = 99, -- of one item
	MaxModelWidth = 7, -- studs across, for Codex's Templates/Decor models (slots are 9 apart)
}

return DecorConfig

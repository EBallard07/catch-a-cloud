--!strict
-- Island decor (D27 S5): items placed in an island's decor slots. Bought with
-- Sunbeams in the island shop, won from Giant Clouds or given as gifts; never
-- sold for Robux and never random for money. Each item is a model built from
-- parts by tools/BuildDecor.luau into ReplicatedStorage/Templates/Decor/<id>.

export type Item = { id: string, displayName: string, price: number, points: number, order: number }

local DecorConfig = {
	Items = {
		Lamp = { id = "Lamp", displayName = "Sun Lamp", price = 40, points = 10, order = 1 },
		FlowerArch = { id = "FlowerArch", displayName = "Flower Arch", price = 120, points = 25, order = 2 },
		Swing = { id = "Swing", displayName = "Cloud Swing", price = 200, points = 40, order = 3 },
		Fountain = { id = "Fountain", displayName = "Fountain", price = 350, points = 60, order = 4 },
		CloudStatue = {
			id = "CloudStatue",
			displayName = "Cloud Statue",
			price = 600,
			points = 90,
			order = 5,
		},
		RainbowArch = {
			id = "RainbowArch",
			displayName = "Rainbow Arch",
			price = 900,
			points = 130,
			order = 6,
		},
		Treehouse = { id = "Treehouse", displayName = "Treehouse", price = 1500, points = 200, order = 7 },
		Lighthouse = { id = "Lighthouse", displayName = "Lighthouse", price = 2500, points = 300, order = 8 },
		CloudWhale = { id = "CloudWhale", displayName = "Cloud Whale", price = 4000, points = 450, order = 9 },
	} :: { [string]: Item },
	MaxOwned = 99, -- of one item
}

return DecorConfig

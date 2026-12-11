--!strict
-- Shop collectables (D28c, PLAN.md section 23). Prices are placeholders, tuned
-- in playtests. Models come from Codex at Templates/Collectables/<id>; until
-- then the game draws a simple stand-in. Effects are a "small edge" and are
-- capped below, whatever an item says. None of them touch the catch minigame.
--
-- kind: Movement, Pet or Cosmetic. slot: where it is worn (one item per
-- slot). D45 (Emile approved 2026-12-11): coils are movement items, so Movement
-- has three slots: jump (coils, slot key "coil" kept for old saves), speed and
-- glide. Pets have no slot: buying one adds that cloud to your collection, so
-- it can be picked in the Pets window like a caught one.
-- robuxProduct: a developer product id for a looks-only cosmetic (direct sale,
-- never random). 0 means off: Master creates the product, then fills it in.
-- Robux items are never tradeable or giftable.

export type Effect = { jump: number?, walkSpeed: number?, glideFall: number? }
export type Item = {
	id: string,
	kind: string,
	slot: string?,
	displayName: string,
	icon: string,
	order: number,
	sunbeams: number?, -- nil = not sold for Sunbeams
	fluff: number?,
	effect: Effect?,
	cloud: { type: string, variant: string? }?, -- Pet items
	robuxProduct: number?, -- Robux-only cosmetics
	stormOnly: boolean?, -- won from the Storm King only, never sold (D28e)
	prize: string?, -- D42: earned at the Plaza ("Obby prize", "Egg hunt prize"), never sold
	supporterOnly: boolean?, -- D7: comes with the Supporter Pack pass, never sold alone or traded
	theme: string?, -- D7 island theme: the Sky World whose Codex palette repaints your home island
	color: { number }?, -- stand-in colour (0..255 RGB) until Codex's model exists
}

local CollectableConfig = {
	Kinds = { "Movement", "Pet", "Cosmetic" },
	KindNames = { Movement = "Movement", Pet = "Pets", Cosmetic = "Looks" },
	-- D45: what each Movement slot is called in the shop and Inventory
	SlotNames = { coil = "Jump", speed = "Speed", glide = "Glide" },
	-- skin: D7 pet colour; theme: D7 home island colours
	Slots = { "coil", "speed", "glide", "trail", "aura", "hat", "skin", "theme" },
	MaxOwned = 99, -- of one item (spares can be traded or gifted)

	BaseWalkSpeed = 16,
	MaxWalkSpeed = 20,
	MaxJumpBoost = 0.35, -- +35 % jump height at most
	MinGlideFall = -12, -- studs per second: a glide never falls slower than this

	Items = {
		JumpCoil = {
			id = "JumpCoil",
			kind = "Movement",
			slot = "coil",
			displayName = "Jump Coil",
			icon = "🌀",
			-- shop picture (Codex Blender review 2026-12-07): the Gravity Coil
			-- thumbnail, for display only; the emoji shows until it loads
			image = "rbxthumb://type=Asset&id=16688968&w=150&h=150",
			order = 1,
			sunbeams = 600,
			effect = { jump = 0.15 },
			color = { 120, 200, 255 },
		},
		SuperCoil = {
			id = "SuperCoil",
			kind = "Movement",
			slot = "coil",
			displayName = "Super Coil",
			icon = "🌪️",
			image = "rbxthumb://type=Asset&id=150366274&w=150&h=150", -- Dual Gravity Coil
			order = 2,
			sunbeams = 4000,
			fluff = 200,
			effect = { jump = 0.3 },
			color = { 190, 140, 255 },
		},
		SpeedShoes = {
			id = "SpeedShoes",
			kind = "Movement",
			slot = "speed",
			displayName = "Speed Shoes",
			icon = "👟",
			order = 3,
			sunbeams = 1000,
			effect = { walkSpeed = 19 },
			color = { 255, 120, 120 },
		},
		Glider = {
			id = "Glider",
			kind = "Movement",
			slot = "glide",
			displayName = "Cloud Glider",
			icon = "🪁",
			order = 4,
			sunbeams = 3000,
			fluff = 100,
			effect = { glideFall = -12 },
			color = { 255, 230, 140 },
		},
		PetGoldenSunny = {
			id = "PetGoldenSunny",
			kind = "Pet",
			displayName = "Golden Sunny pet",
			icon = "🌟",
			order = 1,
			sunbeams = 2400,
			cloud = { type = "Sunny", variant = "Golden" },
		},
		PetRainbowCottonCandy = {
			id = "PetRainbowCottonCandy",
			kind = "Pet",
			displayName = "Rainbow Cotton Candy pet",
			icon = "🌈",
			order = 2,
			sunbeams = 6000,
			fluff = 300,
			cloud = { type = "CottonCandy", variant = "Rainbow" },
		},
		RainbowTrail = {
			id = "RainbowTrail",
			kind = "Cosmetic",
			slot = "trail",
			displayName = "Rainbow Trail",
			icon = "🌈",
			order = 1,
			sunbeams = 1600,
			color = { 255, 160, 220 },
		},
		StarAura = {
			id = "StarAura",
			kind = "Cosmetic",
			slot = "aura",
			displayName = "Star Aura",
			icon = "✨",
			order = 2,
			sunbeams = 3000,
			color = { 255, 240, 150 },
		},
		CloudHat = {
			id = "CloudHat",
			kind = "Cosmetic",
			slot = "hat",
			displayName = "Cloud Hat",
			icon = "☁️",
			order = 3,
			sunbeams = 1200,
			color = { 250, 250, 255 },
		},
		-- D42: Plaza prizes, earned free and never sold
		ObbyTrail = {
			id = "ObbyTrail",
			kind = "Cosmetic",
			slot = "trail",
			displayName = "Obby Star Trail",
			icon = "⭐",
			order = 6,
			prize = "Obby prize",
			color = { 255, 230, 120 },
		},
		ExplorerHat = {
			id = "ExplorerHat",
			kind = "Cosmetic",
			slot = "hat",
			displayName = "Sky Explorer Hat",
			icon = "🧭",
			order = 7,
			prize = "Egg hunt prize",
			color = { 120, 200, 170 },
		},
		StormAura = {
			id = "StormAura",
			kind = "Cosmetic",
			slot = "aura",
			displayName = "Storm Aura",
			icon = "⛈️",
			order = 5,
			stormOnly = true,
			color = { 150, 170, 255 },
		},
		SunCrown = {
			id = "SunCrown",
			kind = "Cosmetic",
			slot = "hat",
			displayName = "Sun Crown",
			icon = "👑",
			order = 4,
			robuxProduct = 0, -- off until Master creates the product
			color = { 255, 200, 60 },
		},
		-- D7 Robux looks (Robux war room 2026-12-10): looks only, never
		-- tradeable, 0 Island Score. Small looks 49 to 99 Robux, big looks 149
		-- to 249, cloud skins 99 to 199; the price lives on Roblox.
		HeartTrail = {
			id = "HeartTrail",
			kind = "Cosmetic",
			slot = "trail",
			displayName = "Heart Trail",
			icon = "💕",
			order = 10,
			robuxProduct = 0,
			color = { 255, 130, 180 },
		},
		MoonHalo = {
			id = "MoonHalo",
			kind = "Cosmetic",
			slot = "hat",
			displayName = "Moon Halo",
			icon = "🌙",
			order = 11,
			robuxProduct = 0,
			color = { 200, 220, 255 },
		},
		CometTrail = {
			id = "CometTrail",
			kind = "Cosmetic",
			slot = "trail",
			displayName = "Comet Trail",
			icon = "☄️",
			order = 12,
			robuxProduct = 0,
			color = { 140, 200, 255 },
		},
		GalaxyAura = {
			id = "GalaxyAura",
			kind = "Cosmetic",
			slot = "aura",
			displayName = "Galaxy Aura",
			icon = "🌌",
			order = 13,
			robuxProduct = 0,
			color = { 170, 120, 255 },
		},
		-- cloud skins: a new colour for the pet that follows you; it plays
		-- the same and is not a Cloud Book entry, variant or rarity
		SkinCandy = {
			id = "SkinCandy",
			kind = "Cosmetic",
			slot = "skin",
			displayName = "Candy Pet Skin",
			icon = "🍬",
			order = 20,
			robuxProduct = 0,
			color = { 255, 170, 210 },
		},
		SkinMidnight = {
			id = "SkinMidnight",
			kind = "Cosmetic",
			slot = "skin",
			displayName = "Midnight Pet Skin",
			icon = "🌃",
			order = 21,
			robuxProduct = 0,
			color = { 90, 100, 170 },
		},
		SkinMint = {
			id = "SkinMint",
			kind = "Cosmetic",
			slot = "skin",
			displayName = "Mint Pet Skin",
			icon = "🍃",
			order = 22,
			robuxProduct = 0,
			color = { 150, 235, 200 },
		},
		-- island themes (199 to 399 Robux): your home island in a Sky World's
		-- colours, from that world's Codex map palette. Looks only, 0 points.
		ThemeCandy = {
			id = "ThemeCandy",
			kind = "Cosmetic",
			slot = "theme",
			displayName = "Candy Sky Island",
			icon = "🍭",
			order = 40,
			robuxProduct = 0,
			theme = "CandySky",
			color = { 255, 184, 214 },
		},
		ThemeStarry = {
			id = "ThemeStarry",
			kind = "Cosmetic",
			slot = "theme",
			displayName = "Starry Night Island",
			icon = "🌠",
			order = 41,
			robuxProduct = 0,
			theme = "StarryNight",
			color = { 72, 64, 130 },
		},
		ThemeSnow = {
			id = "ThemeSnow",
			kind = "Cosmetic",
			slot = "theme",
			displayName = "Snowglobe Island",
			icon = "❄️",
			order = 42,
			robuxProduct = 0,
			theme = "SnowglobeHills",
			color = { 245, 250, 255 },
		},
		ThemeBubble = {
			id = "ThemeBubble",
			kind = "Cosmetic",
			slot = "theme",
			displayName = "Bubble Bay Island",
			icon = "🫧",
			order = 43,
			robuxProduct = 0,
			theme = "BubbleBay",
			color = { 252, 224, 166 },
		},
		-- the Supporter Pack's three looks: given with the pass, never sold alone
		SupporterTrail = {
			id = "SupporterTrail",
			kind = "Cosmetic",
			slot = "trail",
			displayName = "Supporter Trail",
			icon = "💖",
			order = 30,
			supporterOnly = true,
			color = { 255, 110, 160 },
		},
		SupporterAura = {
			id = "SupporterAura",
			kind = "Cosmetic",
			slot = "aura",
			displayName = "Supporter Aura",
			icon = "💗",
			order = 31,
			supporterOnly = true,
			color = { 255, 160, 200 },
		},
		SupporterHat = {
			id = "SupporterHat",
			kind = "Cosmetic",
			slot = "hat",
			displayName = "Supporter Bow",
			icon = "🎀",
			order = 32,
			supporterOnly = true,
			color = { 255, 120, 170 },
		},
	} :: { [string]: Item },
}

return CollectableConfig

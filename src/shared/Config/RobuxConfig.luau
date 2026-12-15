--!strict
-- Robux products (D6 to D8, Emile approved 2026-12-10 in the Robux war room).
-- An id of 0 = off. Since 2026-12-14 2x Sunbeams, VIP and Supporter Pack are live (L2). Emile creates each pass and product on Roblox (his own
-- yes), then fills the id in here. Prices live on Roblox, never in code: the
-- shop reads them live, so Roblox's managed pricing can change them.
--
-- Guardrails (DECISIONS.md, "Robux war room"): paid luck shows its odds before
-- purchase and while it runs; players Roblox restricts from paid random items
-- get no paid luck; a cloud caught with paid luck is marked "lucky" and can't
-- be traded by players who may not trade paid items; no pass ever touches
-- snatching, pen locks, immunity or take-back; caps below bound every boost.

export type Pass = {
	id: number, -- Roblox pass id; 0 = off
	displayName: string,
	icon: string,
	order: number,
	blurb: string,
	luck: number?, -- multiplies rarity weights above Common (with the net's luck)
	sunbeams: number?, -- multiplies Sunbeams earned
	penRate: number?, -- multiplies pen earnings
	pens: number?, -- extra pen slots
	tag: string?, -- a tag over the owner's head and before their chat name
	chestSunbeams: number?, -- VIP daily chest: at least this many Sunbeams...
	chestPenMinutes: number?, -- ...or this many minutes of the player's pen income, if more
	chestFluff: number?,
}

export type Product = {
	id: number, -- Roblox developer product id; 0 = off
	displayName: string,
	icon: string,
	order: number,
	blurb: string,
	luck: number?,
	minutes: number?,
}

local RobuxConfig = {
	Passes = {
		DoubleSunbeams = {
			id = 2120953952, -- live pass, created by Emile 2026-12-14 (launch plan L2)
			displayName = "2x Sunbeams",
			icon = "☀️",
			order = 1,
			blurb = "Double Sunbeams from pens, quests and catches, forever.",
			sunbeams = 2,
		},
		LuckyCatch = {
			id = 0,
			displayName = "Lucky Catch",
			icon = "🍀",
			order = 2,
			blurb = "Rarer clouds turn up more often, forever.",
			luck = 1.5,
		},
		FastPens = {
			id = 0,
			displayName = "Fast Pens",
			icon = "⏩",
			order = 3,
			blurb = "Your pens earn 1.5x Sunbeams.",
			penRate = 1.5,
		},
		ExtraPen = {
			id = 0,
			displayName = "Extra Pen",
			icon = "➕",
			order = 4,
			blurb = "One more pen on your island.",
			pens = 1,
		},
		VIP = {
			id = 2120850852, -- live pass, created by Emile 2026-12-14 (launch plan L2)
			displayName = "VIP",
			icon = "💎",
			order = 5,
			blurb = "A VIP name tag, chat colour and a daily chest of Sunbeams and fluff.",
			tag = "💎 VIP",
			chestSunbeams = 500,
			chestPenMinutes = 5,
			chestFluff = 15,
		},
		SupporterPack = {
			id = 2122075389, -- live pass, created by Emile 2026-12-14 (launch plan L2)
			displayName = "Supporter Pack",
			icon = "💖",
			order = 6,
			blurb = "Three looks and a Supporter name tag. Thank you!",
			tag = "💖 Supporter",
		},
	} :: { [string]: Pass },

	Products = {
		ServerLuck = {
			id = 0,
			displayName = "Server Luck",
			icon = "🌈",
			order = 1,
			blurb = "2x luck for everyone in this server for 15 minutes.",
			luck = 2,
			minutes = 15,
		},
	} :: { [string]: Product },

	-- Private servers (0 to 100 Robux a month): Roblox sells these on the
	-- game's page (Servers tab), never in game, and the price is set on the
	-- Creator Dashboard. `on` adds a plain info row to the Boosts tab once
	-- Emile turns private servers on there; nothing else in the game changes.
	PrivateServer = {
		on = false,
		displayName = "Private Server",
		icon = "🏝️",
		blurb = "Play with just your friends: on the game's page, under Servers.",
	},

	-- Caps: whatever a pass or product says, the game never goes past these.
	MaxPaidLuck = 2, -- all paid luck together, on top of the net's own luck
	MaxSunbeams = 2,
	MaxPenRate = 1.5,
	MaxExtraPens = 1,
	MaxServerLuckMinutes = 60, -- several Server Luck buys stack time up to this
}

return RobuxConfig

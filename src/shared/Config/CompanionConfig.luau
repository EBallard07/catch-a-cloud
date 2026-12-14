--!strict
-- D43 (Emile approved 2026-12-11): companion pets. They are not clouds:
-- small sky animals that follow you. Earned free, looks only, never sold,
-- never random and never traded (at first). Some are limited: offered only
-- while their event runs, then they come back in a later event, so nobody is
-- locked out for good. Models come from Codex at Templates/Companions/<id>;
-- until then the game draws a stand-in from `color` and `ears`.
--
-- goal kinds: eggs (Plaza Easter eggs found), worlds (Sky Worlds opened),
-- level (island level), book (Cloud Book entries), catches (all catches),
-- obby (Plaza obby cleared), event (catches in `world` while the event runs).
-- Event dates are UTC unix times; placeholders until Emile picks event dates.

export type Goal = { kind: string, n: number, world: string? }
export type Event = { name: string, starts: number, ends: number }
export type Companion = {
	id: string,
	displayName: string,
	icon: string,
	order: number,
	goal: Goal,
	how: string, -- shown in the Inventory under a pet you don't have yet
	event: Event?, -- limited pets only
	color: { number },
	accent: { number },
	ears: string, -- stand-in shape: "fox", "round", "long", "none", "wings"
}

local CompanionConfig = {
	CheckEvery = 5, -- seconds between the server's "did anyone earn one?" checks
	MaxShown = 8, -- companions drawn at once on a phone
	MaxDistance = 150,

	Order = {
		"SkyFox",
		"Puffin",
		"StarBunny",
		"BreezeKitten",
		"RainFrog",
		"SunBee",
		"SnowOwl",
		"BubbleOtter",
	},

	List = {
		SkyFox = {
			id = "SkyFox",
			displayName = "Sky Fox",
			icon = "🦊",
			order = 1,
			goal = { kind = "eggs", n = 10 },
			how = "Find all ten Plaza Easter eggs",
			color = { 255, 160, 90 },
			accent = { 255, 245, 235 },
			ears = "fox",
		},
		Puffin = {
			id = "Puffin",
			displayName = "Puffin",
			icon = "🐧",
			order = 2,
			goal = { kind = "worlds", n = 5 },
			how = "Open all five Sky Worlds",
			color = { 60, 60, 80 },
			accent = { 255, 150, 60 },
			ears = "wings",
		},
		StarBunny = {
			id = "StarBunny",
			displayName = "Star Bunny",
			icon = "🐰",
			order = 3,
			goal = { kind = "level", n = 10 },
			how = "Grow your island to level 10",
			color = { 235, 225, 255 },
			accent = { 255, 220, 120 },
			ears = "long",
		},
		BreezeKitten = {
			id = "BreezeKitten",
			displayName = "Breeze Kitten",
			icon = "🐱",
			order = 4,
			goal = { kind = "book", n = 30 },
			how = "Fill 30 Cloud Book entries",
			color = { 190, 230, 255 },
			accent = { 255, 255, 255 },
			ears = "fox",
		},
		RainFrog = {
			id = "RainFrog",
			displayName = "Rain Frog",
			icon = "🐸",
			order = 5,
			goal = { kind = "catches", n = 500 },
			how = "Catch 500 clouds",
			color = { 120, 210, 140 },
			accent = { 255, 255, 220 },
			ears = "round",
		},
		SunBee = {
			id = "SunBee",
			displayName = "Sun Bee",
			icon = "🐝",
			order = 6,
			goal = { kind = "obby", n = 1 },
			how = "Clear the Plaza obby",
			color = { 255, 210, 70 },
			accent = { 60, 50, 40 },
			ears = "wings",
		},
		-- limited: the first event pet. Launch plan L5 (Emile approved 2026-12-14):
		-- the Snow Festival runs launch day to 3 Jan, Pacific time (20 Dec 2026
		-- 08:00 UTC to 4 Jan 2027 08:00 UTC)
		SnowOwl = {
			id = "SnowOwl",
			displayName = "Snow Owl",
			icon = "🦉",
			order = 7,
			goal = { kind = "event", n = 40, world = "SnowglobeHills" },
			how = "Catch 40 clouds in Snowglobe Hills during the Snow Festival",
			event = { name = "Snow Festival", starts = 1797753600, ends = 1799049600 },
			color = { 245, 248, 255 },
			accent = { 180, 200, 230 },
			ears = "round",
		},
		-- limited: a later event (1 to 15 Apr 2027 UTC, kept by launch plan L5)
		BubbleOtter = {
			id = "BubbleOtter",
			displayName = "Bubble Otter",
			icon = "🦦",
			order = 8,
			goal = { kind = "event", n = 40, world = "BubbleBay" },
			how = "Catch 40 clouds in Bubble Bay during the Bubble Splash",
			event = { name = "Bubble Splash", starts = 1806537600, ends = 1807747200 },
			color = { 170, 120, 90 },
			accent = { 170, 230, 255 },
			ears = "round",
		},
	} :: { [string]: Companion },
}

return CompanionConfig

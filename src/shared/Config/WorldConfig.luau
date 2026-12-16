--!strict
-- Sky Worlds (D25, PLAN.md section 20; D26 six big worlds, section 21). The
-- Meadow is the hub: the shared island and the home islands, always open.
-- Other worlds are islands placed in Workspace/World/Worlds/<id>, opened once
-- with Sunbeams earned in play (never Robux). Prices are placeholders, tuned
-- from playtest telemetry.
--
-- Adding a world needs only this config (an entry, a free slot, a look and an
-- ambience), its cloud types, critters and quest, its art (a theme in
-- tools/BuildWorlds.luau) and tests. No code changes.

local function rgb(r: number, g: number, b: number): Color3?
	-- Color3 does not exist under Lune tests; config stays loadable there.
	if Color3 then
		return Color3.fromRGB(r, g, b)
	end
	return nil
end

-- A world's sky (client only, WorldLookController). Every Sky World sets every
-- key in WorldConfig.LookKeys; the Meadow's look is read from the place.
export type Look = {
	lighting: { [string]: any },
	atmosphere: { [string]: any },
	tint: Color3?,
	sea: Color3?, -- the cloud sea under the world (WorldAmbienceController)
}

export type World = {
	id: string,
	displayName: string,
	price: number?, -- 0 = always open (the hub); Sky Worlds have no price since D40
	-- D40 (Emile approved 2026-12-11): a Sky World opens when its three goals
	-- are done, never for Sunbeams. Kinds: catches (all clouds), worldCatches
	-- (clouds from `world`), level (island level), book (Cloud Book entries),
	-- critters (critters found), obby (the Plaza obby cleared, n = 1).
	goals: { { kind: string, n: number, world: string? } }?,
	order: number,
	tagline: string, -- one line on the unlock card
	slot: number?, -- ring slot, 1 to Slots (Sky Worlds only)
	accent: Color3?, -- portal glow and UI tint
	look: Look?, -- nil for the hub
	ambience: string?, -- one of WorldConfig.Ambiences (Sky Worlds only)
}

local WorldConfig = {
	Hub = "Meadow",
	Order = { "Meadow", "CandySky", "StarryNight", "RainbowFalls", "SnowglobeHills", "BubbleBay" },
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
			goals = { { kind = "catches", n = 15 }, { kind = "level", n = 2 }, { kind = "book", n = 5 } },
			order = 2,
			tagline = "Cotton Candy, Bubblegum and Sherbet Swirl clouds float here!",
			slot = 6, -- 198 degrees
			accent = rgb(255, 160, 210),
			look = {
				lighting = {
					ClockTime = 16.8,
					Ambient = rgb(150, 116, 140),
					OutdoorAmbient = rgb(176, 136, 168),
					ColorShift_Top = rgb(255, 205, 230),
				},
				atmosphere = { Color = rgb(255, 210, 234), Decay = rgb(255, 186, 220), Haze = 1.6 },
				tint = rgb(255, 232, 244),
				sea = rgb(255, 222, 238),
			},
			ambience = "sparkle",
		},
		StarryNight = {
			id = "StarryNight",
			displayName = "Starry Night",
			goals = {
				{ kind = "worldCatches", world = "CandySky", n = 25 },
				{ kind = "level", n = 3 },
				{ kind = "book", n = 10 },
			},
			order = 3,
			tagline = "Moon Clouds, Star Puffs and Nebula Clouds come out at night!",
			slot = 10, -- 342 degrees
			accent = rgb(150, 170, 255),
			look = {
				lighting = {
					ClockTime = 0.2, -- after midnight: the built-in sky shows its stars and moon
					Ambient = rgb(96, 102, 150),
					OutdoorAmbient = rgb(118, 124, 178),
					ColorShift_Top = rgb(180, 196, 255),
				},
				atmosphere = { Color = rgb(110, 122, 196), Decay = rgb(84, 92, 170), Haze = 0.6 },
				tint = rgb(232, 236, 255),
				sea = rgb(120, 128, 200),
			},
			ambience = "fireflies",
		},
		RainbowFalls = {
			id = "RainbowFalls",
			displayName = "Rainbow Falls",
			goals = {
				{ kind = "worldCatches", world = "StarryNight", n = 40 },
				{ kind = "level", n = 4 },
				{ kind = "critters", n = 3 },
			},
			order = 4,
			tagline = "Mist, Prism and Sunbow Clouds play in the rainbow spray!",
			slot = 2, -- 54 degrees
			accent = rgb(120, 200, 255),
			look = {
				lighting = {
					ClockTime = 10.5,
					Ambient = rgb(140, 150, 160),
					OutdoorAmbient = rgb(160, 175, 185),
					ColorShift_Top = rgb(230, 245, 255),
				},
				atmosphere = { Color = rgb(225, 240, 255), Decay = rgb(190, 220, 245), Haze = 2.2 },
				tint = rgb(240, 248, 255),
				sea = rgb(230, 242, 255),
			},
			ambience = "mist",
		},
		SnowglobeHills = {
			id = "SnowglobeHills",
			displayName = "Snowglobe Hills",
			goals = {
				{ kind = "worldCatches", world = "RainbowFalls", n = 50 },
				{ kind = "level", n = 5 },
				{ kind = "obby", n = 1 },
			},
			order = 5,
			tagline = "Snowflake, Sleet and Cocoa clouds drift over the snow!",
			slot = 4, -- 126 degrees
			accent = rgb(190, 225, 255),
			look = {
				lighting = {
					ClockTime = 13,
					Ambient = rgb(150, 160, 176),
					OutdoorAmbient = rgb(176, 186, 204),
					ColorShift_Top = rgb(235, 245, 255),
				},
				atmosphere = { Color = rgb(230, 238, 250), Decay = rgb(200, 214, 236), Haze = 1.8 },
				tint = rgb(240, 246, 255),
				sea = rgb(240, 246, 255),
			},
			ambience = "snow",
		},
		BubbleBay = {
			id = "BubbleBay",
			displayName = "Bubble Bay",
			goals = {
				{ kind = "worldCatches", world = "SnowglobeHills", n = 60 },
				{ kind = "level", n = 6 },
				{ kind = "critters", n = 6 },
			},
			order = 6,
			tagline = "Seafoam, Coral and Tide clouds bob above the bay!",
			slot = 8, -- 270 degrees
			accent = rgb(90, 220, 210),
			look = {
				lighting = {
					ClockTime = 14.5,
					Ambient = rgb(110, 150, 160),
					OutdoorAmbient = rgb(130, 176, 186),
					ColorShift_Top = rgb(190, 250, 245),
				},
				atmosphere = { Color = rgb(180, 236, 240), Decay = rgb(120, 200, 214), Haze = 1.4 },
				tint = rgb(226, 250, 250),
				sea = rgb(170, 232, 236),
			},
			ambience = "bubbles",
		},
	} :: { [string]: World },

	-- the keys every Sky World's look sets (and the Meadow's is read for)
	LookKeys = {
		lighting = { "ClockTime", "Ambient", "OutdoorAmbient", "ColorShift_Top" },
		atmosphere = { "Color", "Decay", "Haze" },
	},
	Ambiences = { "sparkle", "fireflies", "mist", "snow", "bubbles" },

	-- Layout (D26, Codex review): world centres on a ring around the hub
	Ring = 2000, -- studs from the hub centre to each world's centre
	Slots = 10, -- one every 36 degrees
	SlotStart = 18, -- degrees of slot 1
	GroundY = 52, -- top surface of every island
	Reach = 240, -- every part of a world lies within this many studs of its centre (flat)
	HubReach = 470, -- the same for the hub: the flower plaza (lobe tips reach 460)
	StreamingRadius = 600, -- Workspace.StreamingTargetRadius (default.project.json)
	MaxWorldParts = 1200, -- parts under World/Worlds/<id>, portal and spawn included

	-- Bounce clouds (D26): client only, no reward
	BounceMaxHeight = 45, -- studs; the speed is capped to reach at most this
	BounceCooldown = 0.8, -- seconds between two bounces

	-- D36: a home island is shown only while its owner is in the server
	HideFreeHomes = true, -- false brings back the old labelled "Free island" homes
	HomeFadeTime = 1.2, -- seconds a leaving owner's island takes to fade out
	HomeEvacuateMargin = 290, -- studs past the island top that count as standing on it (land and gate isles reach ~305)

	-- D36 (revised 2026-12-10, Master: "The plaza should be a completely separate
	-- world that you teleport to. Your home island is where you start. Each
	-- portal should be where the home slot islands are."): every home stands
	-- alone, far from the plaza and the other homes, ringed by portal islands.
	-- D38 made homes 220 studs wide, so the ring moved out past the Sky Worlds
	-- (about 1600 out) to keep homes out of each other's streaming range
	HomeRing = 3200, -- studs from the plaza centre to each home; 0 keeps homes where placed
	HomeReach = 310, -- every part of a home (its land, lobes, portal ring) lies within this (flat)
	PlazaName = "Grand Sky Plaza",
	HomePortals = {
		-- D40 (Emile approved 2026-12-11): gates spread far apart round the full
		-- island, each on its own islet past the edge, joined by a bridge
		-- Emile, 2026-12-11 23:36 UTC: "spread the portals out more"
		ring = 290, -- studs from the home centre to each portal island's centre
		islandRadius = 13,
		bridgeWidth = 6,
		-- angle in degrees from the home's front (the way its spawn faces);
		-- six gates evenly round the island, about 290 studs apart, each in a
		-- gap between two of the island's lobes (IslandConfig.Lobes)
		slots = {
			{ portal = "Plaza", angle = 0 },
			{ portal = "CandySky", angle = 60 },
			{ portal = "StarryNight", angle = -60 },
			{ portal = "RainbowFalls", angle = 120 },
			{ portal = "SnowglobeHills", angle = -120 },
			{ portal = "BubbleBay", angle = 180 },
		},
	},
	-- D41 (Emile approved 2026-12-11): the My Island panel's Teleport home
	-- button replaces every "My Island" gate and each Sky World's Home portal
	HomeTeleportCooldown = 5, -- seconds between two Teleport home taps
	HideWorldHomePortals = true,
	PlazaFallReach = 480, -- a fall this close (flat) to the plaza centre lands on the plaza, not at home

	-- D36 slice 3 (B1), grown again by D42 (Emile approved 2026-12-11): the
	-- plaza is about 500 studs across. The old 140-stud plaza (beacon, trade
	-- circle, storm) stays in the middle; the D36 zones ring it, and the D42
	-- zones (Catch Field, obby, three minigames) fill the wide outer ring.
	-- Angles in degrees from the plaza centre (0 = +X, 90 = +Z, the spawn
	-- side); `dist` in studs. Stand-in shapes until Codex makes the plaza art.
	-- Free and unsaved (the obby, eggs and play fluff are in PlazaConfig).
	Plaza = {
		radius = 250, -- the round core
		inner = 70, -- the old plaza: zones stay outside it
		-- Emile, 2026-12-14: "the plaza should not be a boring circle and it
		-- should be bigger than the 500 studs." He chose "Flower: core plus 5
		-- big lobes". Each lobe is a district joined to the core, holding one
		-- D42 zone and a Sky World gate at its tip. About 920 studs tip to tip.
		lobes = {
			{ id = "FieldLobe", angle = 330, dist = 330, r = 130 },
			{ id = "ObbyLobe", angle = 200, dist = 320, r = 110 },
			{ id = "DashLobe", angle = 120, dist = 320, r = 100 },
			{ id = "TossLobe", angle = 45, dist = 305, r = 90 },
			{ id = "PuddleLobe", angle = 262, dist = 310, r = 95 },
		},
		zones = {
			{ id = "Stage", kind = "stage", angle = 60, dist = 92, r = 13 },
			{ id = "Showcase", kind = "showcase", angle = 118, dist = 92, r = 11 },
			{ id = "GiftPost", kind = "gift", angle = 160, dist = 92, r = 7 },
			{ id = "Market", kind = "market", angle = 225, dist = 95, r = 14, span = 40 },
			{ id = "Course", kind = "course", angle = 305, dist = 92, r = 13, span = 50 },
			-- D42 zones, each in its own lobe
			{ id = "CatchField", kind = "field", lobe = "FieldLobe", angle = 330, dist = 310, r = 100 },
			{ id = "Obby", kind = "obby", lobe = "ObbyLobe", angle = 200, dist = 300, r = 60, span = 30 },
			{ id = "Dash", kind = "dash", lobe = "DashLobe", angle = 120, dist = 305, r = 60 },
			{ id = "Toss", kind = "toss", lobe = "TossLobe", angle = 45, dist = 290, r = 30 },
			{ id = "Puddle", kind = "puddle", lobe = "PuddleLobe", angle = 262, dist = 295, r = 36 },
		},
		-- each Sky World gate stands at the tip of a lobe, gateInset studs in
		gates = {
			CandySky = "TossLobe",
			StarryNight = "DashLobe",
			RainbowFalls = "ObbyLobe",
			SnowglobeHills = "PuddleLobe",
			BubbleBay = "FieldLobe",
		},
		gateInset = 16,
		-- shop stalls along the Market arc, in order (ShopUI tag "ShopStall"; the D54 Boutique stall is tagged "BoutiqueStall")
		stalls = { "Movement", "Pets", "Cosmetics", "Boosts", "Boutique" },
		-- the bounce course: pads climbing along its arc, then a high deck
		coursePads = { 3, 8, 13, 18 }, -- each pad's top above the plaza, in studs
		deckHeight = 24,
		courseApex = 5, -- studs each jelly hop rises above the higher of its two pads
		-- D42 Catch Field: extra clouds that roam only over the field
		fieldClouds = { Sunny = 4, Rainy = 3, Windy = 3, CottonCandy = 3, Bubblegum = 2 },
	},

	PortalRange = 14, -- studs from a portal's Gate the server accepts a trip
	TravelCooldown = 2, -- seconds between two trips by one player
	TouchRange = 7, -- the client asks to travel at this distance from a Gate

	-- How bright the portals are. Their rainbow arches were all Neon, and under
	-- the place's Bloom they flooded the screen while a player faced them to
	-- catch the starter cloud. The arches keep their colours but stop glowing;
	-- the Gate keeps a soft glow so a portal still reads as a door.
	PortalLook = {
		ArchMaterial = "SmoothPlastic", -- every Neon part of a portal but its Gate
		GateTransparency = 0.75, -- at least this see-through (the models use 0.55)
		SparkleLightEmission = 0.25, -- at most this for the Gate's sparkles (0.6 to 0.7)
	},
}

return WorldConfig

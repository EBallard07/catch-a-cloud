--!strict
-- The Cloud Kingdom (D46 to D51, Emile approved "all as written" on
-- 2026-12-14): a castle at the centre of the home island that gains one piece
-- per island level, each D37 building housed in a piece. Players pick a style
-- for each piece and three castle colours (D47). Styles come from play or
-- Sunbeams, never Robux (D48). Saved in data.kingdom (D50). Stand-in shapes
-- in KingdomBuilder until Codex's modular kit (Templates/Kingdom/<piece>).
-- Every number is a placeholder for the playtest.
--
-- Positions: `angle` in degrees from the island's outward line (away from its
-- spawn, turning right), `d` studs from the home centre. The six gate walks
-- run at 0, +-60, +-120 and 180, so free-standing pieces sit between them;
-- the Keep (0) and the Gatehouse (180) straddle a walk with an open arch.

export type Piece = {
	id: string,
	name: string,
	level: number, -- the island level that builds it
	building: string?, -- the D37 building it houses (IslandConfig.Buildings id)
	angle: number,
	d: number,
}

export type Unlock = {
	kind: string, -- "default" | "sunbeams" | "book" | "worldCatches" | "obby" | "eggs" | "level"
	price: number?, -- sunbeams
	n: number?, -- book entries, catches, eggs or level
	world: string?, -- worldCatches
}

export type Style = {
	id: string,
	name: string,
	icon: string,
	order: number,
	wall: { number },
	roof: { number },
	trim: { number },
	roofShape: string, -- "Cone" | "Dome" | "Puff" | "Flat"
	unlock: Unlock,
	text: string, -- how to get it, for the Kingdom screen
}

local KingdomConfig = {
	Pieces = {
		{ id = "Keep", name = "Cloud Cottage", level = 1, angle = 0, d = 46 },
		{ id = "Gatehouse", name = "Gatehouse", level = 2, building = "Nursery", angle = 180, d = 72 },
		{ id = "Walls", name = "Castle Walls", level = 3, angle = 0, d = 72 },
		{ id = "Lookout", name = "Lookout Tower", level = 3, building = "Telescope", angle = 90, d = 72 },
		{ id = "Stable", name = "Stable Wing", level = 4, building = "PenBarn", angle = -90, d = 50 },
		{ id = "Moat", name = "Fountain Moat", level = 5, building = "FluffPond", angle = 90, d = 46 },
		{
			id = "Drawbridge",
			name = "Sky Drawbridge",
			level = 6,
			building = "CloudBridge",
			angle = 180,
			d = 86,
		},
		{ id = "Spire", name = "Weather Spire", level = 7, building = "WeatherVane", angle = 0, d = 46 },
		{ id = "Terrace", name = "Upper Terrace", level = 8, building = "UpperTier", angle = -150, d = 52 },
		{ id = "Workshop", name = "Workshop Wing", level = 9, building = "Workshop", angle = 150, d = 52 },
		{ id = "Crown", name = "Crown Keep", level = 10, building = "SkyPalace", angle = 0, d = 46 },
	} :: { Piece },

	WallRadius = 72, -- the outer walls' ring
	WallGap = 10, -- studs kept open each side of a gate walk through the walls

	Styles = {
		{
			id = "Classic",
			name = "Classic Stone",
			icon = "🏰",
			order = 1,
			wall = { 236, 232, 226 },
			roof = { 110, 150, 235 },
			trim = { 200, 190, 178 },
			roofShape = "Cone",
			unlock = { kind = "default" },
			text = "Every castle starts with it",
		},
		{
			id = "CloudPuff",
			name = "Cloud Puff",
			icon = "☁️",
			order = 2,
			wall = { 250, 250, 255 },
			roof = { 236, 240, 255 },
			trim = { 190, 210, 255 },
			roofShape = "Puff",
			unlock = { kind = "book", n = 10 },
			text = "Fill 10 Cloud Book entries",
		},
		{
			id = "SunnyGold",
			name = "Sunny Gold",
			icon = "☀️",
			order = 3,
			wall = { 255, 242, 210 },
			roof = { 255, 200, 70 },
			trim = { 255, 170, 90 },
			roofShape = "Dome",
			unlock = { kind = "sunbeams", price = 25000 },
			text = "2,500 Sunbeams",
		},
		{
			id = "Candy",
			name = "Candy",
			icon = "🍬",
			order = 4,
			wall = { 255, 225, 240 },
			roof = { 255, 150, 200 },
			trim = { 140, 225, 190 },
			roofShape = "Cone",
			unlock = { kind = "worldCatches", world = "CandySky", n = 30 },
			text = "Catch 30 clouds in Candy Sky",
		},
		{
			id = "Starlight",
			name = "Starlight",
			icon = "🌙",
			order = 5,
			wall = { 90, 95, 160 },
			roof = { 60, 60, 120 },
			trim = { 255, 225, 120 },
			roofShape = "Cone",
			unlock = { kind = "worldCatches", world = "StarryNight", n = 30 },
			text = "Catch 30 clouds in Starry Night",
		},
		{
			id = "Prism",
			name = "Prism",
			icon = "🌈",
			order = 6,
			wall = { 245, 245, 255 },
			roof = { 170, 140, 255 },
			trim = { 120, 210, 255 },
			roofShape = "Dome",
			unlock = { kind = "worldCatches", world = "RainbowFalls", n = 30 },
			text = "Catch 30 clouds in Rainbow Falls",
		},
		{
			id = "Snowglobe",
			name = "Snowglobe",
			icon = "❄️",
			order = 7,
			wall = { 235, 245, 255 },
			roof = { 160, 205, 245 },
			trim = { 255, 255, 255 },
			roofShape = "Cone",
			unlock = { kind = "worldCatches", world = "SnowglobeHills", n = 30 },
			text = "Catch 30 clouds in Snowglobe Hills",
		},
		{
			id = "Seashell",
			name = "Seashell",
			icon = "🐚",
			order = 8,
			wall = { 250, 228, 205 },
			roof = { 255, 160, 140 },
			trim = { 110, 210, 210 },
			roofShape = "Dome",
			unlock = { kind = "worldCatches", world = "BubbleBay", n = 30 },
			text = "Catch 30 clouds in Bubble Bay",
		},
		{
			id = "Royal",
			name = "Royal",
			icon = "👑",
			order = 9,
			wall = { 245, 238, 255 },
			roof = { 150, 90, 200 },
			trim = { 255, 205, 80 },
			roofShape = "Cone",
			unlock = { kind = "obby" },
			text = "Finish the Plaza obby",
		},
		{
			id = "Explorer",
			name = "Explorer",
			icon = "🧭",
			order = 10,
			wall = { 225, 210, 180 },
			roof = { 120, 175, 110 },
			trim = { 180, 130, 90 },
			roofShape = "Flat",
			unlock = { kind = "eggs", n = 10 },
			text = "Find all 10 Plaza Easter eggs",
		},
		{
			id = "Moonstone",
			name = "Moonstone",
			icon = "🔮",
			order = 11,
			wall = { 205, 200, 230 },
			roof = { 120, 110, 180 },
			trim = { 240, 240, 255 },
			roofShape = "Dome",
			unlock = { kind = "sunbeams", price = 120000 },
			text = "12,000 Sunbeams",
		},
		{
			id = "Skyfire",
			name = "Sky Palace",
			icon = "✨",
			order = 12,
			wall = { 255, 250, 240 },
			roof = { 255, 140, 120 },
			trim = { 255, 215, 120 },
			roofShape = "Cone",
			unlock = { kind = "level", n = 10 },
			text = "Grow your island to level 10",
		},
	} :: { Style },
	DefaultStyle = "Classic",

	-- castle colours a player can pick for walls, roofs and trim (0 = the style's own)
	Colours = {
		{ name = "Snow", rgb = { 250, 250, 255 } },
		{ name = "Cream", rgb = { 255, 242, 210 } },
		{ name = "Stone", rgb = { 205, 200, 196 } },
		{ name = "Pink", rgb = { 255, 150, 200 } },
		{ name = "Peach", rgb = { 255, 185, 140 } },
		{ name = "Sun", rgb = { 255, 210, 80 } },
		{ name = "Mint", rgb = { 120, 220, 160 } },
		{ name = "Sky", rgb = { 120, 200, 255 } },
		{ name = "Ocean", rgb = { 80, 130, 230 } },
		{ name = "Lilac", rgb = { 190, 160, 255 } },
		{ name = "Plum", rgb = { 130, 80, 170 } },
		{ name = "Night", rgb = { 70, 70, 120 } },
	},
	ColourParts = { "wall", "roof", "trim" },

	StylePoints = 10, -- Island Score per style the player has, past the default
	MaxParts = 220, -- the streaming budget for one castle's stand-in parts
}

return KingdomConfig

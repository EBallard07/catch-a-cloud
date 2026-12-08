--!strict
-- The critter hunt (D25 slice B, PLAN.md section 20): small sky friends
-- hidden on each island. Built from parts by tools/BuildCritters.luau, which
-- reads the looks below. All placeholders, tuned in playtests.

local function rgb(r: number, g: number, b: number): Color3?
	-- Color3 does not exist under Lune tests; config stays loadable there.
	if Color3 then
		return Color3.fromRGB(r, g, b)
	end
	return nil
end

export type Critter = {
	id: string,
	world: string, -- WorldConfig id of the island it hides on
	displayName: string,
	emoji: string, -- the sticker
	color: Color3?,
	accent: Color3?, -- belly, muzzle or beak
	ears: string, -- "long" | "round" | "point" | "tuft" | "none"
	extra: string?, -- "wings" | "horn" | "shell" | "tail"
	scale: number,
}

local CritterConfig = {
	TouchRange = 7, -- studs: walking this close finds it (client)
	FindRange = 12, -- studs: the most the server allows, a little more for lag
	FirstFindReward = 10, -- Sunbeams, once per critter
	IslandReward = 50, -- Sunbeams, once, for finding every critter on an island
	MaxParts = 15, -- per critter, a phone budget (Codex review item 8)
	List = {
		-- Cloud Meadow
		{
			id = "Bunny",
			world = "Meadow",
			displayName = "Bunny",
			emoji = "🐰",
			color = rgb(250, 246, 240),
			accent = rgb(255, 190, 210),
			ears = "long",
			extra = "tail",
			scale = 1,
		},
		{
			id = "Duck",
			world = "Meadow",
			displayName = "Duck",
			emoji = "🦆",
			color = rgb(255, 232, 120),
			accent = rgb(255, 160, 60),
			ears = "none",
			extra = "wings",
			scale = 0.9,
		},
		{
			id = "Kitten",
			world = "Meadow",
			displayName = "Kitten",
			emoji = "🐱",
			color = rgb(255, 196, 140),
			accent = rgb(255, 236, 214),
			ears = "point",
			extra = "tail",
			scale = 1,
		},
		{
			id = "Frog",
			world = "Meadow",
			displayName = "Frog",
			emoji = "🐸",
			color = rgb(120, 210, 110),
			accent = rgb(220, 246, 170),
			ears = "round",
			scale = 0.9,
		},
		{
			id = "Hedgehog",
			world = "Meadow",
			displayName = "Hedgehog",
			emoji = "🦔",
			color = rgb(170, 128, 100),
			accent = rgb(240, 214, 190),
			ears = "round",
			extra = "shell",
			scale = 0.9,
		},
		{
			id = "Puppy",
			world = "Meadow",
			displayName = "Puppy",
			emoji = "🐶",
			color = rgb(222, 180, 130),
			accent = rgb(255, 240, 222),
			ears = "round",
			extra = "tail",
			scale = 1,
		},
		-- Candy Sky
		{
			id = "Piglet",
			world = "CandySky",
			displayName = "Piglet",
			emoji = "🐷",
			color = rgb(255, 182, 200),
			accent = rgb(255, 140, 170),
			ears = "point",
			extra = "tail",
			scale = 1,
		},
		{
			id = "Mouse",
			world = "CandySky",
			displayName = "Mouse",
			emoji = "🐭",
			color = rgb(214, 214, 228),
			accent = rgb(255, 190, 210),
			ears = "round",
			extra = "tail",
			scale = 0.8,
		},
		{
			id = "Hamster",
			world = "CandySky",
			displayName = "Hamster",
			emoji = "🐹",
			color = rgb(255, 210, 150),
			accent = rgb(255, 246, 230),
			ears = "round",
			scale = 0.85,
		},
		{
			id = "Chick",
			world = "CandySky",
			displayName = "Chick",
			emoji = "🐤",
			color = rgb(255, 238, 110),
			accent = rgb(255, 170, 60),
			ears = "none",
			extra = "wings",
			scale = 0.8,
		},
		{
			id = "Bear",
			world = "CandySky",
			displayName = "Bear",
			emoji = "🐻",
			color = rgb(196, 140, 100),
			accent = rgb(246, 214, 180),
			ears = "round",
			scale = 1.1,
		},
		{
			id = "Unicorn",
			world = "CandySky",
			displayName = "Unicorn",
			emoji = "🦄",
			color = rgb(250, 244, 255),
			accent = rgb(220, 170, 255),
			ears = "point",
			extra = "horn",
			scale = 1.1,
		},
		{
			id = "Lamb",
			world = "CandySky",
			displayName = "Lamb",
			emoji = "🐑",
			color = rgb(255, 250, 244),
			accent = rgb(255, 200, 220),
			ears = "round",
			extra = "tail",
			scale = 0.95,
		},
		{
			id = "Panda",
			world = "CandySky",
			displayName = "Panda",
			emoji = "🐼",
			color = rgb(250, 250, 252),
			accent = rgb(60, 62, 76),
			ears = "round",
			scale = 1.05,
		},
		-- Starry Night
		{
			id = "Owl",
			world = "StarryNight",
			displayName = "Owl",
			emoji = "🦉",
			color = rgb(170, 140, 120),
			accent = rgb(255, 214, 120),
			ears = "tuft",
			extra = "wings",
			scale = 1,
		},
		{
			id = "Fox",
			world = "StarryNight",
			displayName = "Fox",
			emoji = "🦊",
			color = rgb(255, 150, 80),
			accent = rgb(255, 244, 232),
			ears = "point",
			extra = "tail",
			scale = 1,
		},
		{
			id = "Raccoon",
			world = "StarryNight",
			displayName = "Raccoon",
			emoji = "🦝",
			color = rgb(160, 160, 176),
			accent = rgb(70, 70, 86),
			ears = "round",
			extra = "tail",
			scale = 1,
		},
		{
			id = "Turtle",
			world = "StarryNight",
			displayName = "Turtle",
			emoji = "🐢",
			color = rgb(150, 210, 140),
			accent = rgb(110, 170, 120),
			ears = "none",
			extra = "shell",
			scale = 0.9,
		},
		{
			id = "Penguin",
			world = "StarryNight",
			displayName = "Penguin",
			emoji = "🐧",
			color = rgb(60, 66, 90),
			accent = rgb(255, 170, 60),
			ears = "none",
			extra = "wings",
			scale = 0.95,
		},
		{
			id = "Koala",
			world = "StarryNight",
			displayName = "Koala",
			emoji = "🐨",
			color = rgb(176, 180, 196),
			accent = rgb(240, 240, 248),
			ears = "round",
			scale = 1,
		},
		{
			id = "Bat",
			world = "StarryNight",
			displayName = "Bat",
			emoji = "🦇",
			color = rgb(150, 120, 200),
			accent = rgb(230, 210, 255),
			ears = "point",
			extra = "wings",
			scale = 0.85,
		},
		{
			id = "Sloth",
			world = "StarryNight",
			displayName = "Sloth",
			emoji = "🦥",
			color = rgb(170, 140, 110),
			accent = rgb(236, 220, 196),
			ears = "none",
			scale = 1,
		},
	} :: { Critter },
}

return CritterConfig

--!strict
-- Stand-in looks for scenery props (SceneryConfig), in the same plain-number
-- form as DecorShapes so Lune can check them. Units are studs from the prop's
-- ground point at scale 1; +Y is up. Codex's models at Templates/Scenery/<kind>
-- replace these. `solid` pieces block players (trunks, rocks); the rest let
-- them walk through, so a crowded grove never traps anyone.

local DecorShapes = if script then require(script.Parent.DecorShapes) else require("./DecorShapes")

export type Piece = DecorShapes.Piece & { solid: boolean? }

local SceneryShapes = {}

-- the decor colours plus a few for nature; [r, g, b]
SceneryShapes.COLORS = table.clone(DecorShapes.COLORS) :: { [string]: { number } }
SceneryShapes.COLORS.Pine = { 70, 170, 120 }
SceneryShapes.COLORS.DeepLeaf = { 88, 180, 96 }
SceneryShapes.COLORS.Blossom = { 255, 186, 218 }
SceneryShapes.COLORS.Rock = { 182, 176, 196 }
SceneryShapes.COLORS.RockLight = { 206, 200, 218 }
SceneryShapes.COLORS.Path = { 240, 222, 180 }

local function piece(
	shape: string,
	size: { number },
	at: { number },
	color: string,
	extra: { [string]: any }?
): Piece
	local p: any = { shape = shape, size = size, at = at, color = color }
	for k, v in extra or {} do
		p[k] = v
	end
	return p
end

local function ball(d: number, at: { number }, color: string, extra: { [string]: any }?): Piece
	return piece("Ball", { d, d, d }, at, color, extra)
end

local function cyl(d: number, h: number, at: { number }, color: string, extra: { [string]: any }?): Piece
	return piece("Cylinder", { d, h, d }, at, color, extra)
end

local function disc(d: number, thick: number, at: { number }, color: string): Piece
	return piece("Disc", { d, d, thick }, at, color)
end

local SOLID = { solid = true }

SceneryShapes.Kinds = {
	Tree = {
		cyl(1.8, 7, { 0, 3.5, 0 }, "Wood", SOLID),
		ball(8, { 0, 9, 0 }, "Leaf"),
		ball(5.6, { 2.4, 7.6, 1 }, "DeepLeaf"),
		ball(5.2, { -2.4, 8, -1 }, "Mint"),
	},
	BlossomTree = {
		cyl(1.6, 6, { 0, 3, 0 }, "Wood", SOLID),
		ball(7, { 0, 8, 0 }, "Blossom"),
		ball(4.8, { 2.2, 6.8, 0.8 }, "Pink"),
		ball(4.4, { -2.2, 7.2, -0.8 }, "Blossom"),
	},
	PineTree = {
		cyl(1.4, 3, { 0, 1.5, 0 }, "Wood", SOLID),
		ball(6.4, { 0, 4.6, 0 }, "Pine"),
		ball(4.8, { 0, 7.4, 0 }, "Pine"),
		ball(3.2, { 0, 9.6, 0 }, "DeepLeaf"),
	},
	Bush = {
		ball(4.2, { 0, 1.5, 0 }, "Leaf"),
		ball(3.2, { 1.9, 1.1, 0.6 }, "Mint"),
	},
	Flowers = {
		ball(1.1, { 0, 0.5, 0 }, "Pink"),
		ball(1.1, { 1.2, 0.5, 0.5 }, "Sun"),
		ball(1.1, { -1.1, 0.5, 0.7 }, "Lilac"),
		ball(1.1, { 0.4, 0.5, -1.2 }, "Red"),
		ball(1.1, { -0.9, 0.5, -0.8 }, "White"),
	},
	SunFlower = {
		cyl(0.4, 5, { 0, 2.5, 0 }, "DeepLeaf"),
		disc(2.6, 0.3, { 0, 5.4, 0 }, "Sun"),
		disc(1.1, 0.3, { 0, 5.4, -0.2 }, "Orange"),
	},
	Mushroom = {
		cyl(1, 2, { 0, 1, 0 }, "White"),
		ball(3, { 0, 2.4, 0 }, "Red"),
		ball(0.6, { 0.6, 3.5, -0.6 }, "White"),
	},
	Rock = {
		ball(4.6, { 0, 1, 0 }, "Rock", SOLID),
		ball(2.8, { 2.3, 0.6, 0.8 }, "RockLight", SOLID),
	},
	CloudTuft = {
		ball(3.6, { 0, 1.8, 0 }, "Cloud", { transparency = 0.1 }),
		ball(2.8, { 2, 1.4, 0.4 }, "Cloud", { transparency = 0.1 }),
		ball(2.6, { -1.8, 1.5, -0.3 }, "Cloud", { transparency = 0.1 }),
	},
	LampPost = {
		cyl(0.6, 6.5, { 0, 3.25, 0 }, "Wood", SOLID),
		ball(1.6, { 0, 6.9, 0 }, "Sun", { neon = true }),
	},
} :: { [string]: { Piece } }

return SceneryShapes

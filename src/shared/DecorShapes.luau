--!strict
-- What each island decor item looks like (D27 S5c): a short list of parts,
-- written as plain numbers so the rules stay testable under Lune. IslandBuilder
-- turns a shape into parts at a decor slot. Units are studs from the slot's
-- ground point; +Y is up and -Z is the item's front (it faces the home centre).
-- Every item stays within IslandConfig.MaxDecorReach of its slot (16 studs
-- across) so neighbouring slots never overlap, and within IslandConfig.MaxDecorParts parts.
--
-- shape: "Block" | "Ball" | "Cylinder" (standing up: size = diameter, height,
-- diameter) | "Disc" (facing front: size = diameter, diameter, thickness).

export type Piece = {
	shape: string,
	size: { number },
	at: { number },
	color: string,
	neon: boolean?,
	transparency: number?,
}

local DecorShapes = {}

-- Soft, bright colours that match the UI kit; [r, g, b]
DecorShapes.COLORS = {
	White = { 250, 250, 255 },
	Cloud = { 236, 240, 255 },
	Pink = { 255, 150, 200 },
	Sun = { 255, 210, 80 },
	Orange = { 255, 170, 90 },
	Mint = { 120, 220, 160 },
	Leaf = { 110, 200, 110 },
	Sky = { 120, 200, 255 },
	Lilac = { 190, 160, 255 },
	Stone = { 240, 236, 228 },
	Wood = { 196, 150, 104 },
	LightWood = { 222, 180, 130 },
	Ink = { 60, 50, 80 },
	Red = { 255, 120, 120 },
	Hedge = { 70, 175, 100 },
	Crystal = { 130, 235, 255 },
	Cream = { 255, 242, 210 },
}

local function block(size: { number }, at: { number }, color: string, extra: { [string]: any }?): Piece
	local p: any = { shape = "Block", size = size, at = at, color = color }
	for k, v in extra or {} do
		p[k] = v
	end
	return p
end

local function ball(d: number, at: { number }, color: string, extra: { [string]: any }?): Piece
	local p = block({ d, d, d }, at, color, extra)
	p.shape = "Ball"
	return p
end

local function cyl(d: number, h: number, at: { number }, color: string, extra: { [string]: any }?): Piece
	local p = block({ d, h, d }, at, color, extra)
	p.shape = "Cylinder"
	return p
end

local function disc(d: number, thick: number, at: { number }, color: string): Piece
	local p = block({ d, d, thick }, at, color)
	p.shape = "Disc"
	return p
end

DecorShapes.Items = {
	Lamp = {
		cyl(1.6, 0.4, { 0, 0.2, 0 }, "Stone"),
		cyl(0.5, 5, { 0, 2.5, 0 }, "Wood"),
		ball(1.6, { 0, 5.6, 0 }, "Sun", { neon = true }),
	},
	FlowerArch = {
		block({ 0.6, 6, 0.6 }, { -2.5, 3, 0 }, "Leaf"),
		block({ 0.6, 6, 0.6 }, { 2.5, 3, 0 }, "Leaf"),
		block({ 5.6, 0.6, 0.6 }, { 0, 6.2, 0 }, "Leaf"),
		ball(1, { -2.5, 6.5, 0 }, "Pink"),
		ball(1, { -1.25, 6.6, 0 }, "Sun"),
		ball(1, { 0, 6.7, 0 }, "Lilac"),
		ball(1, { 1.25, 6.6, 0 }, "Sun"),
		ball(1, { 2.5, 6.5, 0 }, "Pink"),
	},
	Swing = {
		block({ 0.5, 6, 0.5 }, { -2.2, 3, 0 }, "Wood"),
		block({ 0.5, 6, 0.5 }, { 2.2, 3, 0 }, "Wood"),
		block({ 5, 0.5, 0.5 }, { 0, 6, 0 }, "Wood"),
		block({ 0.15, 3.4, 0.15 }, { -0.8, 4.1, 0 }, "White"),
		block({ 0.15, 3.4, 0.15 }, { 0.8, 4.1, 0 }, "White"),
		ball(1.4, { -0.6, 2.3, 0 }, "Cloud"),
		ball(1.4, { 0.6, 2.3, 0 }, "Cloud"),
		ball(1.2, { 0, 2.7, 0 }, "Cloud"),
	},
	Fountain = {
		cyl(6, 1, { 0, 0.5, 0 }, "Stone"),
		cyl(5.2, 0.2, { 0, 1.05, 0 }, "Sky", { neon = true, transparency = 0.25 }),
		cyl(1, 3, { 0, 2, 0 }, "Stone"),
		cyl(2.6, 0.5, { 0, 3.6, 0 }, "Stone"),
		ball(1, { 0, 4.3, 0 }, "Sky", { neon = true }),
	},
	CloudStatue = {
		block({ 3, 2, 3 }, { 0, 1, 0 }, "Stone"),
		ball(2.4, { 0, 3.4, 0 }, "Cloud"),
		ball(2, { -1.4, 3.2, 0 }, "Cloud"),
		ball(2, { 1.4, 3.2, 0 }, "Cloud"),
		ball(1.8, { 0, 4.6, 0 }, "Cloud"),
		ball(0.35, { -0.45, 3.7, -1.15 }, "Ink"),
		ball(0.35, { 0.45, 3.7, -1.15 }, "Ink"),
	},
	RainbowArch = {
		-- discs half sunk into the ground read as a rainbow; smaller ones sit in front
		disc(7, 0.3, { 0, 0.3, 0 }, "Red"),
		disc(6.1, 0.3, { 0, 0.3, -0.06 }, "Orange"),
		disc(5.2, 0.3, { 0, 0.3, -0.12 }, "Sun"),
		disc(4.3, 0.3, { 0, 0.3, -0.18 }, "Mint"),
		disc(3.4, 0.3, { 0, 0.3, -0.24 }, "Sky"),
		ball(1.8, { -3.3, 0.6, -0.3 }, "Cloud"),
		ball(1.8, { 3.3, 0.6, -0.3 }, "Cloud"),
	},
	Treehouse = {
		cyl(1.6, 6, { 0, 3, 0 }, "Wood"),
		block({ 0.8, 5, 0.2 }, { 0, 2.5, -0.9 }, "LightWood"),
		block({ 4, 3, 4 }, { 0, 7.5, 0 }, "LightWood"),
		block({ 1, 1.6, 0.1 }, { 0, 7, -2.05 }, "Ink"),
		block({ 4.6, 0.6, 4.6 }, { 0, 9.3, 0 }, "Pink"),
		ball(2.4, { 0, 10, 0 }, "Pink"),
		ball(3.2, { -2.3, 8.4, 0.8 }, "Leaf"),
		ball(3.2, { 2.3, 8.8, 0.8 }, "Leaf"),
		ball(2.6, { 0, 11.4, 0.6 }, "Leaf"),
	},
	Lighthouse = {
		cyl(3.6, 1, { 0, 0.5, 0 }, "Stone"),
		cyl(2.6, 8, { 0, 5, 0 }, "White"),
		cyl(2.7, 1, { 0, 3, 0 }, "Pink"),
		cyl(2.7, 1, { 0, 6.5, 0 }, "Pink"),
		cyl(2.2, 1.6, { 0, 9.8, 0 }, "Sun", { neon = true }),
		cyl(3, 0.3, { 0, 9, 0 }, "Stone"),
		ball(2.6, { 0, 11, 0 }, "Pink"),
	},
	CloudWhale = {
		-- floats a little above the ground, smiling at the home
		ball(4.4, { 0, 4, 0.4 }, "Cloud"),
		ball(3.6, { 0, 4, -2 }, "Cloud"),
		ball(3, { 0, 3.9, 2.2 }, "Cloud"),
		block({ 2.6, 0.4, 1.2 }, { 0, 4.6, 3.7 }, "Cloud"),
		block({ 0.4, 1, 2 }, { -2.2, 3.2, -0.6 }, "Lilac"),
		block({ 0.4, 1, 2 }, { 2.2, 3.2, -0.6 }, "Lilac"),
		ball(0.4, { -1.1, 4.5, -3.6 }, "Ink"),
		ball(0.4, { 1.1, 4.5, -3.6 }, "Ink"),
		ball(0.6, { -1.4, 3.8, -3.4 }, "Pink"),
		ball(0.6, { 1.4, 3.8, -3.4 }, "Pink"),
		ball(0.6, { 0, 6.6, -0.8 }, "Sky", { neon = true }),
		ball(0.4, { 0, 7.3, -0.8 }, "Sky", { neon = true }),
	},
	-- D49: bigger showpiece items (up to 16 parts, reach up to 8 studs)
	Gazebo = {
		cyl(7, 0.4, { 0, 0.2, 0 }, "Stone"),
		block({ 0.5, 4, 0.5 }, { -2.5, 2.4, -2.5 }, "Wood"),
		block({ 0.5, 4, 0.5 }, { 2.5, 2.4, -2.5 }, "Wood"),
		block({ 0.5, 4, 0.5 }, { -2.5, 2.4, 2.5 }, "Wood"),
		block({ 0.5, 4, 0.5 }, { 2.5, 2.4, 2.5 }, "Wood"),
		block({ 5, 0.5, 0.3 }, { 0, 1.2, 2.5 }, "LightWood"),
		block({ 0.3, 0.5, 5 }, { -2.5, 1.2, 0 }, "LightWood"),
		block({ 0.3, 0.5, 5 }, { 2.5, 1.2, 0 }, "LightWood"),
		block({ 6.4, 0.5, 6.4 }, { 0, 4.65, 0 }, "Pink"),
		block({ 4.4, 0.5, 4.4 }, { 0, 5.15, 0 }, "Pink"),
		block({ 2.4, 0.5, 2.4 }, { 0, 5.65, 0 }, "Cream"),
		ball(1.2, { 0, 6.4, 0 }, "Sun", { neon = true }),
		ball(1.2, { 0, 2.6, 0.6 }, "Sky"),
	},
	HedgeMaze = {
		block({ 7, 0.3, 7 }, { 0, 0.15, 0 }, "Stone"),
		block({ 7, 1.6, 0.7 }, { 0, 1.1, 3 }, "Hedge"),
		block({ 0.7, 1.6, 5.6 }, { -3, 1.1, 0.2 }, "Hedge"),
		block({ 0.7, 1.6, 5.6 }, { 3, 1.1, 0.2 }, "Hedge"),
		block({ 2.6, 1.6, 0.7 }, { -1.9, 1.1, -3 }, "Hedge"),
		block({ 2.6, 1.6, 0.7 }, { 1.9, 1.1, -3 }, "Hedge"),
		block({ 3.4, 1.6, 0.7 }, { -1.1, 1.1, -1.2 }, "Hedge"),
		block({ 0.7, 1.6, 2.8 }, { 1.2, 1.1, 0.6 }, "Hedge"),
		block({ 2.4, 1.6, 0.7 }, { -1.5, 1.1, 1.5 }, "Hedge"),
		cyl(0.8, 1, { 0, 0.8, 0.2 }, "Stone"),
		ball(0.9, { 0, 1.7, 0.2 }, "Sun", { neon = true }),
		ball(0.7, { -3, 2.2, 3 }, "Pink"),
		ball(0.7, { 3, 2.2, 3 }, "Lilac"),
		ball(0.7, { -3, 2.2, -3 }, "Sun"),
		ball(0.7, { 3, 2.2, -3 }, "Pink"),
	},
	Windmill = {
		cyl(4, 1, { 0, 0.5, 0 }, "Stone"),
		cyl(2.8, 6, { 0, 4, 0 }, "Cream"),
		cyl(3.4, 0.6, { 0, 7.3, 0 }, "Red"),
		ball(2.4, { 0, 7.8, 0 }, "Red"),
		block({ 0.9, 1.6, 0.1 }, { 0, 1.8, -1.43 }, "Ink"),
		ball(1, { 0, 6.2, -1.7 }, "Wood"),
		block({ 0.4, 7, 0.3 }, { 0, 6.2, -2 }, "LightWood"),
		block({ 7, 0.4, 0.3 }, { 0, 6.2, -2 }, "LightWood"),
		block({ 1.4, 2.8, 0.15 }, { 0.9, 8.3, -2.2 }, "White"),
		block({ 1.4, 2.8, 0.15 }, { -0.9, 4.1, -2.2 }, "White"),
		block({ 2.8, 1.4, 0.15 }, { 2.3, 5.5, -2.2 }, "White"),
		block({ 2.8, 1.4, 0.15 }, { -2.3, 6.9, -2.2 }, "White"),
	},
	CloudFountain = {
		cyl(7, 1, { 0, 0.5, 0 }, "Cloud"),
		cyl(6.2, 0.2, { 0, 1.05, 0 }, "Sky", { neon = true, transparency = 0.25 }),
		cyl(1.4, 3, { 0, 2.5, 0 }, "Stone"),
		cyl(3.6, 0.5, { 0, 4.2, 0 }, "Cloud"),
		cyl(3, 0.15, { 0, 4.55, 0 }, "Sky", { neon = true, transparency = 0.25 }),
		ball(2.2, { 0, 5.6, 0 }, "Cloud"),
		ball(1.6, { -1.1, 5.2, 0 }, "Cloud"),
		ball(1.6, { 1.1, 5.2, 0 }, "Cloud"),
		ball(1.2, { -2.4, 1.6, -2.4 }, "Cloud"),
		ball(1.2, { 2.4, 1.6, -2.4 }, "Cloud"),
		ball(1.2, { -2.4, 1.6, 2.4 }, "Cloud"),
		ball(1.2, { 2.4, 1.6, 2.4 }, "Cloud"),
		ball(0.5, { -1.5, 3.3, -0.3 }, "Sky", { neon = true }),
		ball(0.5, { 1.5, 3.3, -0.3 }, "Sky", { neon = true }),
	},
	BalloonDock = {
		block({ 6, 0.6, 4.5 }, { 0, 0.3, 0 }, "Wood"),
		block({ 0.4, 3.4, 0.4 }, { -2.4, 2.3, 1.6 }, "Wood"),
		block({ 0.4, 3.4, 0.4 }, { 2.4, 2.3, 1.6 }, "Wood"),
		block({ 0.1, 1.6, 0.1 }, { -2.4, 4.8, 1.6 }, "White"),
		block({ 0.1, 1.6, 0.1 }, { 2.4, 4.8, 1.6 }, "White"),
		ball(3.4, { -2.4, 7.2, 1.6 }, "Red"),
		ball(3.4, { 2.4, 7.4, 1.6 }, "Sky"),
		block({ 2.2, 1.2, 1.8 }, { 0, 1.2, -0.3 }, "LightWood"),
		block({ 6, 0.4, 0.3 }, { 0, 1.2, -2.1 }, "Wood"),
		cyl(0.6, 1, { -2.6, 1.1, -1.6 }, "Ink"),
		cyl(0.6, 1, { 2.6, 1.1, -1.6 }, "Ink"),
		ball(1.4, { 0, 2.4, -0.3 }, "Sun"),
	},
	StatueGarden = {
		block({ 7, 0.3, 7 }, { 0, 0.15, 0 }, "Leaf"),
		block({ 2.2, 2.2, 2.2 }, { 0, 1.4, 1.2 }, "Stone"),
		block({ 1.4, 2.2, 1 }, { 0, 3.6, 1.2 }, "Cloud"),
		block({ 2.8, 0.4, 0.5 }, { 0, 4.1, 1.2 }, "Cloud"),
		ball(1.2, { 0, 5.3, 1.2 }, "Cloud"),
		block({ 1.6, 1.6, 1.6 }, { -2.4, 1.1, -1.2 }, "Stone"),
		block({ 0.9, 1.5, 0.7 }, { -2.4, 2.65, -1.2 }, "Cloud"),
		ball(0.9, { -2.4, 3.8, -1.2 }, "Cloud"),
		block({ 1.6, 1.6, 1.6 }, { 2.4, 1.1, -1.2 }, "Stone"),
		block({ 0.9, 1.5, 0.7 }, { 2.4, 2.65, -1.2 }, "Cloud"),
		ball(0.9, { 2.4, 3.8, -1.2 }, "Cloud"),
		ball(1.6, { -2.7, 1, 2.7 }, "Hedge"),
		ball(1.6, { 2.7, 1, 2.7 }, "Hedge"),
		ball(0.5, { 0, 6.3, 1.2 }, "Sun", { neon = true }),
	},
	CrystalTree = {
		cyl(4, 0.5, { 0, 0.25, 0 }, "Stone"),
		cyl(1, 3, { 0, 2, 0 }, "Wood"),
		block({ 1.4, 4, 1.4 }, { 0, 5.5, 0 }, "Crystal", { neon = true, transparency = 0.15 }),
		block({ 1, 2.6, 1 }, { -1.6, 4.2, 0 }, "Lilac", { neon = true, transparency = 0.15 }),
		block({ 1, 2.8, 1 }, { 1.6, 4.4, 0 }, "Pink", { neon = true, transparency = 0.15 }),
		block({ 1, 2.4, 1 }, { 0, 4, -1.5 }, "Sky", { neon = true, transparency = 0.15 }),
		block({ 1, 2.6, 1 }, { 0, 4.3, 1.5 }, "Mint", { neon = true, transparency = 0.15 }),
		ball(1, { 0, 8, 0 }, "Sun", { neon = true }),
		block({ 0.6, 1.2, 0.6 }, { -2.8, 1.1, -1.2 }, "Crystal", { neon = true, transparency = 0.15 }),
		block({ 0.6, 1, 0.6 }, { 2.8, 1, -1 }, "Lilac", { neon = true, transparency = 0.15 }),
	},
	Carousel = {
		cyl(7, 0.5, { 0, 0.25, 0 }, "Pink"),
		cyl(0.7, 5, { 0, 3, 0 }, "Sun"),
		cyl(7, 0.5, { 0, 5.75, 0 }, "Red"),
		cyl(4, 0.5, { 0, 6.25, 0 }, "Cloud"),
		ball(1.2, { 0, 7, 0 }, "Sun", { neon = true }),
		cyl(0.25, 5, { 0, 3, -2.4 }, "Sun"),
		cyl(0.25, 5, { 2.4, 3, 0 }, "Sun"),
		cyl(0.25, 5, { 0, 3, 2.4 }, "Sun"),
		cyl(0.25, 5, { -2.4, 3, 0 }, "Sun"),
		ball(1.5, { 0, 1.6, -2.4 }, "Cloud"),
		ball(1.5, { 2.4, 1.6, 0 }, "Sky"),
		ball(1.5, { 0, 1.6, 2.4 }, "Mint"),
		ball(1.5, { -2.4, 1.6, 0 }, "Lilac"),
	},
	Bandstand = {
		block({ 7, 0.8, 5 }, { 0, 0.4, 0.5 }, "Wood"),
		block({ 0.5, 4.5, 0.5 }, { -3.1, 3.05, -1.8 }, "Wood"),
		block({ 0.5, 4.5, 0.5 }, { 3.1, 3.05, -1.8 }, "Wood"),
		block({ 7, 4.5, 0.5 }, { 0, 3.05, 2.7 }, "Pink"),
		block({ 7.4, 0.5, 5.8 }, { 0, 5.55, 0.5 }, "Red"),
		block({ 4, 0.5, 3 }, { 0, 6.05, 1 }, "Cream"),
		block({ 1.2, 1, 1 }, { 0, 1.3, 0.8 }, "Cloud"),
		cyl(1.2, 0.8, { -2, 1.2, 0.5 }, "Orange"),
		cyl(1.2, 0.8, { 2, 1.2, 0.5 }, "Mint"),
		ball(0.6, { -2.6, 3, 2.3 }, "Ink"),
		block({ 0.12, 1.2, 0.12 }, { -2.35, 3.5, 2.3 }, "Ink"),
		ball(0.5, { -3.1, 5.2, -2.1 }, "Sun", { neon = true }),
		ball(0.5, { 3.1, 5.2, -2.1 }, "Sun", { neon = true }),
	},
	Topiary = {
		cyl(3, 0.8, { 0, 0.4, 0.8 }, "Stone"),
		ball(2.4, { 0, 2.2, 1.1 }, "Hedge"),
		ball(1.6, { 0, 3.6, 0.1 }, "Hedge"),
		block({ 0.4, 1.4, 0.3 }, { -0.35, 5.0, 0.1 }, "Hedge"),
		block({ 0.4, 1.4, 0.3 }, { 0.35, 5.0, 0.1 }, "Hedge"),
		ball(0.8, { 0, 2.2, 2.4 }, "Cloud"),
		ball(0.2, { -0.35, 3.8, -0.65 }, "Ink"),
		ball(0.2, { 0.35, 3.8, -0.65 }, "Ink"),
		cyl(1, 1, { -2.6, 0.5, -1.8 }, "Stone"),
		ball(1.8, { -2.6, 1.9, -1.8 }, "Leaf"),
		ball(1.1, { -2.6, 3.1, -1.8 }, "Leaf"),
		cyl(1, 1, { 2.6, 0.5, -1.8 }, "Stone"),
		ball(1.8, { 2.6, 1.9, -1.8 }, "Leaf"),
		ball(1.1, { 2.6, 3.1, -1.8 }, "Leaf"),
	},
} :: { [string]: { Piece } }

-- An empty slot: a soft glowing ring that says "something can go here"
DecorShapes.Slot = {
	cyl(3.2, 0.15, { 0, 0.08, 0 }, "Sun", { neon = true, transparency = 0.45 }),
} :: { Piece }

-- How far a shape reaches from its slot point across the ground (studs), for the overlap check.
function DecorShapes.reach(pieces: { Piece }): number
	local r = 0
	for _, p in pieces do
		local half = math.max(p.size[1], p.size[3]) / 2
		local d = math.sqrt(p.at[1] ^ 2 + p.at[3] ^ 2) + half
		r = math.max(r, d)
	end
	return r
end

return DecorShapes

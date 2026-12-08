--!strict
-- What each island decor item looks like (D27 S5c): a short list of parts,
-- written as plain numbers so the rules stay testable under Lune. IslandBuilder
-- turns a shape into parts at a decor slot. Units are studs from the slot's
-- ground point; +Y is up and -Z is the item's front (it faces the home centre).
-- Every item stays within about 7 studs across so neighbouring slots never
-- overlap, and within IslandConfig.MaxDecorParts parts.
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

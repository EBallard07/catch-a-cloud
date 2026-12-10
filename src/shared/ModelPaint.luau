--!strict
-- Model colours (D35). Codex's cloud, plant, decor, collectable, storm,
-- Nimbus and critter meshes share the same palette texture as the island
-- maps (D33), and its UVs cross many colour cells, so they all showed a
-- pastel checkerboard. The server drops that texture and paints each part a
-- flat colour, by the part's name without Blender's ".001" suffix. Pure Luau
-- (numbers and names only) so Lune can test it; Assets.luau does the
-- instance work.
--
-- A paint is either a fixed colour or a role: "body" and "accent" take the
-- cloud type's or the critter's own colours from CloudTypes / CritterConfig,
-- so a model always matches its card, sticker and pen.

local MapFit = if script then require(script.Parent.MapFit) else require("./MapFit")

local ModelPaint = {}

export type Role = "body" | "accent"

export type Paint = {
	color: { number }?, -- r, g, b, 0 to 255; nil when `role` is set
	role: Role?,
	material: string, -- an Enum.Material name
	transparency: number,
}

type Entry = { number } | Role | {
	color: { number }?,
	role: Role?,
	cycle: { { number } }?,
	material: string?,
	transparency: number?,
}

local WHITE = { 255, 255, 255 }
local CREAM = { 255, 250, 240 }
local SOIL = { 140, 100, 70 }
local WOOD = { 196, 146, 98 }
local DARK_WOOD = { 142, 96, 64 }
local RAINBOW = {
	{ 255, 92, 92 },
	{ 255, 166, 72 },
	{ 255, 226, 82 },
	{ 112, 214, 112 },
	{ 92, 162, 255 },
	{ 172, 112, 255 },
}

-- The friendly face every cloud, the Storm King and Nimbus wear.
local FACE: { [string]: Entry } = {
	Eye = { 62, 48, 78 },
	EyeL = { 62, 48, 78 },
	EyeR = { 62, 48, 78 },
	["Eye shine"] = WHITE,
	Catchlight = WHITE,
	["Catchlight small"] = WHITE,
	Cheek = { 255, 150, 176 },
	CheekL = { 255, 150, 176 },
	CheekR = { 255, 150, 176 },
	Mouth = { 96, 52, 76 },
	Smile = { 96, 52, 76 },
	Tongue = { 255, 118, 142 },
	["Brow L"] = { 70, 56, 92 },
	["Brow R"] = { 70, 56, 92 },
}

-- The parts every cloud template shares; extras per type are added below.
local CLOUD: { [string]: Entry } = {
	default = "body",
	PrimaryPart = "body",
	["Left puff"] = "body",
	["Right puff"] = "body",
	["Top puff"] = "body",
	["Top accent"] = "accent",
	["Drift tail"] = { role = "accent", transparency = 0.15 },
	["Crystal ray"] = "accent",
	Crescent = { 255, 234, 150 },
	Marshmallow = CREAM,
	Pearl = { 255, 244, 250 },
	Raindrop = { 104, 176, 240 },
	["Sun ray"] = { 255, 200, 64 },
	["Sun halo"] = { color = { 255, 226, 110 }, material = "Neon" },
}

-- One palette per model kind ("Clouds", "Critters", "Nimbus", "Storm") or
-- per model ("Plants/SunMelon"). `default` paints any name the palette
-- doesn't list, so a new Codex part never shows the checkerboard. A `cycle`
-- picks its colour by the part's Blender number (stripes, rainbows).
local PALETTES: { [string]: { [string]: Entry } } = {
	Clouds = CLOUD,
	Critters = { default = "body" },
	Nimbus = {
		default = { 250, 250, 255 },
		PrimaryPart = { 250, 250, 255 },
	},
	Storm = {
		default = { 128, 124, 160 },
		PrimaryPart = { 128, 124, 160 },
		["Left puff"] = { 128, 124, 160 },
		["Right puff"] = { 128, 124, 160 },
		["Top puff"] = { 140, 136, 172 },
		["Top accent"] = { 96, 92, 128 },
		["Rounded lightning crown"] = { color = { 255, 218, 64 }, material = "Neon" },
	},

	["Plants/BreezeBerry"] = {
		default = { 120, 204, 132 },
		["Soil patch"] = SOIL,
		["Berry branch"] = { 128, 92, 62 },
		["Ground leaf"] = { 98, 186, 108 },
		["Breeze leaf"] = { 134, 214, 146 },
		Blueberry = { 84, 112, 214 },
		["Berry wax bloom"] = { 166, 186, 240 },
	},
	["Plants/SunMelon"] = {
		default = { 112, 196, 96 },
		["Soil patch"] = SOIL,
		["Curled stem"] = { 108, 164, 72 },
		["Melon leaf"] = { 108, 190, 92 },
		["Top leaf"] = { 126, 204, 104 },
		["Golden melon"] = { 255, 214, 82 },
		["Sun melon stripe"] = { 242, 164, 42 },
	},
	["Plants/RainLily"] = {
		default = { 106, 188, 118 },
		["Soil patch"] = SOIL,
		["Main lily stem"] = { 106, 180, 100 },
		["Rain Lily blade"] = { 98, 190, 124 },
		["Lily petal"] = { 196, 212, 255 },
		["Golden pollen"] = { 255, 208, 72 },
		["Dew drop"] = { color = { 176, 224, 255 }, material = "Glass", transparency = 0.3 },
	},

	["Decor/RainbowArch"] = {
		default = WHITE,
		["Arch cloud support"] = WHITE,
		["Rainbow arc"] = { cycle = RAINBOW },
	},
	["Decor/Fountain"] = {
		default = { 240, 234, 222 },
		["Fountain base"] = { 228, 218, 200 },
		["Central pedestal"] = { 240, 234, 222 },
		["Ceramic fountain bowl"] = { 168, 210, 236 },
		["Rounded bowl rim"] = { 250, 248, 240 },
		["Upper fountain cup"] = { 196, 228, 246 },
		["Pearl finial"] = { 255, 244, 250 },
		["Still water"] = { color = { 108, 198, 240 }, transparency = 0.15 },
		["Water arc"] = { color = { 172, 226, 255 }, transparency = 0.3 },
	},
	["Decor/CloudWhale"] = {
		default = { 122, 172, 236 },
		["Cloud bed"] = { 240, 246, 255 },
		["Cloud bed scallop"] = { 250, 252, 255 },
		["Whale body"] = { 122, 172, 236 },
		["Whale tail stock"] = { 122, 172, 236 },
		["Whale fluke"] = { 110, 160, 228 },
		["Whale flipper"] = { 110, 160, 228 },
		["Whale pale belly"] = { 226, 238, 255 },
		["Whale cheek"] = { 255, 160, 182 },
		["Whale eye"] = { 52, 44, 72 },
		["Water spout"] = { color = { 172, 226, 255 }, transparency = 0.2 },
		["Water spout fork"] = { color = { 172, 226, 255 }, transparency = 0.2 },
	},
	["Decor/Lighthouse"] = {
		default = WHITE,
		["Lighthouse foundation"] = { 176, 166, 156 },
		["Striped lighthouse tower"] = { cycle = { { 240, 84, 96 }, WHITE } },
		["Lookout balcony"] = { 94, 104, 136 },
		["Balcony railing"] = WHITE,
		["Balcony rail post"] = WHITE,
		["Lighthouse door"] = { color = DARK_WOOD, material = "Wood" },
		["Lantern glass"] = { color = { 255, 234, 150 }, material = "Neon", transparency = 0.2 },
		["Lighthouse cap"] = { 240, 84, 96 },
		["Lighthouse finial"] = { 255, 208, 80 },
	},
	["Decor/Swing"] = {
		default = WHITE,
		["Swing frame leg"] = { color = WOOD, material = "Wood" },
		["Swing crossbeam"] = { color = WOOD, material = "Wood" },
		["Swing rope"] = { 240, 222, 182 },
		["Cloud pillar cap"] = { 255, 240, 250 },
		["Cloud seat back"] = WHITE,
		["Cloud-shaped swing seat"] = { 250, 250, 255 },
	},
	["Decor/CloudStatue"] = {
		default = { 236, 234, 242 },
		Pedestal = { 200, 196, 212 },
		["Pedestal trim"] = { 255, 212, 120 },
		["Statue base"] = { 182, 178, 194 },
		["Puffy stone carving"] = { 236, 234, 242 },
		["Statue eye"] = { 100, 96, 114 },
		["Statue smile"] = { 110, 104, 122 },
		["Statue cheek"] = { 240, 200, 212 },
	},
	["Decor/Treehouse"] = {
		default = { 230, 190, 140 },
		["Treehouse trunk"] = { color = DARK_WOOD, material = "Wood" },
		Root = { color = { 122, 86, 58 }, material = "Wood" },
		["Leaf canopy"] = { 110, 200, 112 },
		["Treehouse cabin"] = { 232, 192, 142 },
		["Warm shingled roof"] = { 236, 110, 92 },
		["Treehouse door"] = { color = DARK_WOOD, material = "Wood" },
		["Treehouse window"] = { color = { 255, 220, 140 }, material = "Neon" },
		["Tree balcony"] = { color = WOOD, material = "Wood" },
		["Treehouse stair tread"] = { color = WOOD, material = "Wood" },
		["Treehouse stair handrail"] = { color = { 178, 128, 88 }, material = "Wood" },
	},
	["Decor/Lamp"] = {
		default = { 255, 210, 90 },
		["Lamp foot"] = { 102, 112, 152 },
		["Lamp pedestal"] = { 122, 132, 172 },
		["Lamp collar"] = { 255, 210, 90 },
		["Sun globe"] = { color = { 255, 230, 120 }, material = "Neon" },
		["Rounded ray"] = { 255, 196, 70 },
		["Sun eye"] = { 92, 60, 40 },
		["Sun smile"] = { 92, 60, 40 },
	},
	["Decor/FlowerArch"] = { default = { 255, 172, 204 } },

	["Collectables/CloudHat"] = {
		default = WHITE,
		["Cloud Hat brim"] = { 245, 248, 255 },
		["Hat cloud puff"] = WHITE,
		["Satin band"] = { 150, 180, 255 },
		["Cloud Hat side charm"] = { 255, 210, 80 },
		["Embroidered eye"] = { 62, 48, 78 },
		["Embroidered smile"] = { 96, 52, 76 },
		["Embroidered cheek"] = { 255, 160, 182 },
	},
	["Collectables/Glider"] = {
		default = WHITE,
		["Sail panel"] = { 120, 198, 255 },
		["Tailored wing rib"] = { 255, 168, 200 },
		["Ivory wing piping"] = { 255, 250, 236 },
		["Soft cloud wingtip"] = { 250, 252, 255 },
		["Glider cloud crest"] = WHITE,
		["Harness support"] = { 152, 112, 82 },
		["Glider handle"] = { 112, 92, 82 },
	},
	["Collectables/SunCrown"] = {
		default = { 255, 210, 80 },
		["Crown foot"] = { 240, 168, 50 },
		["Crown upper rim"] = { 255, 226, 120 },
		["Crown sun face"] = { 255, 214, 80 },
		["Crown sun eye"] = { 110, 70, 40 },
		["Crown medallion ray"] = { 255, 180, 60 },
		["Rounded crown ray"] = { 255, 200, 60 },
		["Sun ray pearl"] = { 255, 250, 240 },
	},
	["Collectables/JumpCoil"] = {
		default = { 120, 220, 180 },
		["Coil spring"] = { 120, 220, 180 },
		["Spring end cap"] = { 255, 120, 160 },
		["Jump coil collar"] = { 255, 120, 160 },
		["Jump coil accent"] = { 255, 210, 80 },
		["Jump charm"] = { 120, 198, 255 },
	},
	["Collectables/SuperCoil"] = {
		default = { 255, 190, 80 },
		["Coil spring"] = { 255, 190, 80 },
		["Spring end cap"] = { 162, 122, 255 },
		["Twin spring cuff"] = { 162, 122, 255 },
		["Twin spring bridge"] = { 120, 198, 255 },
		["Super coil badge"] = { 255, 90, 120 },
	},
	["Collectables/SpeedShoes"] = {
		default = { 255, 130, 170 },
		["Peony sneaker upper"] = { 255, 130, 170 },
		["Blueberry inner lining"] = { 90, 120, 220 },
		["Cushion outsole"] = WHITE,
		["Heel collar"] = { 255, 166, 200 },
		["Cream lace"] = { 255, 248, 230 },
		["Toe piped badge"] = { 255, 210, 80 },
		["Lightning stripe"] = { 255, 220, 60 },
	},
}

-- The faces (clouds, storm, Nimbus) all share FACE.
local HAS_FACE = { Clouds = true, Storm = true, Nimbus = true }

local function palette(kind: string, id: string): ({ [string]: Entry }?, boolean)
	local p = PALETTES[kind .. "/" .. id] or PALETTES[kind]
	return p, HAS_FACE[kind] == true
end

local function entryFor(kind: string, id: string, base: string): (Entry?, boolean)
	local p, face = palette(kind, id)
	if not p then
		return nil, false
	end
	if face and FACE[base] then
		return FACE[base], true
	end
	if p[base] then
		return p[base], true
	end
	return p.default, false
end

-- Blender's duplicate number: "Rainbow arc.004" -> 4, "Rainbow arc" -> 0.
function ModelPaint.number(name: string): number
	local digits = string.match(name, "%.(%d+)$")
	return if digits then tonumber(digits) or 0 else 0
end

-- The flat paint for one part of the model `kind/id` (for example
-- "Clouds", "Sunny", "Sun ray.031"), or nil for a kind with no palette (its
-- model is then left exactly as Codex made it).
function ModelPaint.paint(kind: string, id: string, name: string): Paint?
	local entry: any = entryFor(kind, id, MapFit.baseName(name))
	if entry == nil then
		return nil
	end
	if type(entry) == "string" then
		return { role = entry, material = "SmoothPlastic", transparency = 0 }
	end
	if entry[1] ~= nil then
		return { color = entry, material = "SmoothPlastic", transparency = 0 }
	end
	local color = entry.color
	if entry.cycle then
		color = entry.cycle[ModelPaint.number(name) % #entry.cycle + 1]
	end
	return {
		color = color,
		role = if color then nil else entry.role or "body",
		material = entry.material or "SmoothPlastic",
		transparency = entry.transparency or 0,
	}
end

-- True when the palette names this part (not just its default).
function ModelPaint.knows(kind: string, id: string, name: string): boolean
	local _, named = entryFor(kind, id, MapFit.baseName(name))
	return named
end

-- The model kinds the server paints (the shelf folders, plus the critters
-- placed in the world).
ModelPaint.kinds = { "Clouds", "Plants", "Decor", "Collectables", "Storm", "Nimbus", "Critters" }

return ModelPaint

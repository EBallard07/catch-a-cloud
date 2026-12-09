--!strict
-- Island map colours (D33, PLAN.md section 28). Codex's five maps share one
-- palette texture whose UVs cross many colour cells, so every map showed a
-- pastel checkerboard. The server drops that texture and paints each map
-- part a flat colour from its world's palette instead, by the part's name
-- without Blender's ".001" suffix. Pure Luau (numbers and names only) so
-- Lune can test it; WorldMaps.luau does the instance work.

local MapFit = if script then require(script.Parent.MapFit) else require("./MapFit")

local MapPaint = {}

export type Paint = {
	color: { number }, -- r, g, b, 0 to 255
	material: string, -- an Enum.Material name
	transparency: number,
}

type Entry =
	{ number }
	| { color: { number }?, cycle: { { number } }?, material: string?, transparency: number? }

-- One palette per world. Keys are base names; "<World> surface", "rim" and
-- "underside" are written as "surface", "rim" and "underside". A `cycle`
-- picks its colour by the part's Blender number, so neighbours alternate
-- (candy stripes, gumdrops, rainbow ribbons). `default` paints any name the
-- palette doesn't list, so a new Codex part never shows the checkerboard.
local PALETTES: { [string]: { [string]: Entry } } = {
	StarryNight = {
		default = { 86, 78, 146 },
		surface = { 72, 64, 130 },
		rim = { 54, 48, 104 },
		underside = { 42, 38, 84 },
		["Cloud fringe"] = { 156, 150, 214 },
		["Visitor trail"] = { 146, 134, 214 },
		["Visitor trail corner"] = { 146, 134, 214 },
		["Moon crest"] = { 242, 234, 192 },
		["Constellation marker"] = { color = { 255, 240, 150 }, material = "Neon" },
		["Luminescent pebble"] = { color = { 150, 230, 255 }, material = "Neon" },
		["Observatory step"] = { 92, 96, 138 },
		["Observatory terrace"] = { 88, 92, 132 },
		["Terrace cap"] = { 124, 128, 176 },
		["Star lamp pedestal"] = { 70, 66, 122 },
		["Telescope barrel"] = { color = { 212, 172, 92 }, material = "Metal" },
		["Telescope pedestal"] = { 62, 60, 94 },
		["Telescope turntable"] = { color = { 156, 124, 72 }, material = "Metal" },
	},
	CandySky = {
		default = { 255, 196, 222 },
		surface = { 255, 184, 214 },
		rim = { 240, 142, 190 },
		underside = { 252, 216, 234 },
		["Cloud fringe"] = { 255, 242, 249 },
		["Visitor trail"] = { 255, 228, 160 },
		["Visitor trail corner"] = { 255, 228, 160 },
		["Candy plaza frosting"] = { 182, 240, 214 },
		["Candy arch stripe"] = { cycle = { { 255, 88, 120 }, { 255, 250, 250 } } },
		["Candywalk arch"] = { 255, 248, 250 },
		["Candy stick"] = { 255, 250, 245 },
		["Candy swirl"] = { 255, 122, 172 },
		["Swirl candy"] = { 142, 210, 255 },
		["Cotton candy tree"] = { cycle = { { 255, 172, 222 }, { 190, 222, 255 } } },
		["Wafer trunk"] = { 222, 170, 110 },
		Gumdrop = {
			cycle = {
				{ 255, 96, 112 },
				{ 255, 202, 82 },
				{ 122, 220, 142 },
				{ 152, 142, 255 },
				{ 255, 152, 62 },
			},
		},
	},
	BubbleBay = {
		default = { 248, 222, 168 },
		surface = { 252, 224, 166 },
		rim = { 236, 200, 140 },
		underside = { 212, 232, 244 },
		["Cloud fringe"] = { 236, 248, 255 },
		["Visitor trail"] = { 226, 204, 158 },
		["Visitor trail corner"] = { 226, 204, 158 },
		Lagoon = { color = { 64, 176, 226 }, transparency = 0.1 },
		["Lagoon shallows"] = { color = { 122, 216, 234 }, transparency = 0.1 },
		["Pearl shoreline"] = { 250, 240, 226 },
		["Coral finger"] = { 255, 122, 122 },
		["Rounded coral tip"] = { 255, 172, 152 },
		["Dock buoy"] = { cycle = { { 240, 72, 72 }, { 255, 255, 255 } } },
		["Dock footing"] = { color = { 152, 106, 70 }, material = "Wood" },
		["Pearlescent bubble"] = { color = { 202, 236, 255 }, material = "Glass", transparency = 0.4 },
		["Bubble glint"] = { color = { 240, 250, 255 }, material = "Neon" },
		["Shore shell"] = { 255, 206, 190 },
	},
	SnowglobeHills = {
		default = { 236, 244, 252 },
		surface = { 245, 250, 255 },
		rim = { 220, 232, 246 },
		underside = { 202, 216, 236 },
		["Cloud fringe"] = { 240, 246, 255 },
		["Visitor trail"] = { 182, 206, 232 },
		["Visitor trail corner"] = { 182, 206, 232 },
		["Snow bank"] = { 236, 244, 252 },
		["Snow mound"] = { 236, 244, 252 },
		["Snow roof"] = { 250, 252, 255 },
		["Frosted fir"] = { 88, 150, 124 },
		["Fir trunk"] = { 112, 76, 50 },
		["Cocoa hut"] = { color = { 142, 92, 60 }, material = "Wood" },
		["Cocoa door"] = { color = { 100, 60, 40 }, material = "Wood" },
		["Warm window"] = { color = { 255, 202, 112 }, material = "Neon" },
		["Skate pond"] = { color = { 172, 216, 242 }, material = "Ice", transparency = 0.1 },
		["Sled lane"] = { 202, 226, 246 },
	},
	RainbowFalls = {
		default = { 126, 214, 120 },
		surface = { 126, 214, 120 },
		rim = { 100, 180, 100 },
		underside = { 222, 232, 246 },
		["Cloud fringe"] = { 250, 252, 255 },
		["Visitor trail"] = { 236, 216, 162 },
		["Visitor trail corner"] = { 236, 216, 162 },
		["Cliff grass lip"] = { 112, 200, 110 },
		["Layered cliff"] = { 200, 168, 132 },
		["River stone"] = { 152, 152, 162 },
		["Upper spring"] = { color = { 82, 190, 236 }, transparency = 0.1 },
		["Lower plunge pool"] = { color = { 70, 172, 226 }, transparency = 0.1 },
		["Basin shore"] = { 236, 222, 182 },
		["Waterfall ribbon"] = { color = { 172, 226, 255 }, transparency = 0.25 },
		["Waterfall mist"] = { color = { 255, 255, 255 }, transparency = 0.5 },
		["Impact foam"] = { color = { 255, 255, 255 }, transparency = 0.2 },
		["Rainbow ribbon"] = {
			cycle = {
				{ 255, 92, 92 },
				{ 255, 166, 72 },
				{ 255, 226, 82 },
				{ 112, 214, 112 },
				{ 92, 162, 255 },
				{ 172, 112, 255 },
			},
			transparency = 0.1,
		},
	},
}

-- Blender's duplicate number: "Gumdrop.004" -> 4, "Gumdrop" -> 0.
function MapPaint.number(name: string): number
	local digits = string.match(name, "%.(%d+)$")
	return if digits then tonumber(digits) or 0 else 0
end

-- The palette key for a part: "StarryNight surface" -> "surface" in the
-- StarryNight palette, anything else is its base name.
local function key(worldId: string, base: string): string
	for _, ground in { "surface", "rim", "underside" } do
		if base == worldId .. " " .. ground then
			return ground
		end
	end
	return base
end

-- The flat paint for one map part, or nil for a world with no palette (its
-- map is then left exactly as Codex made it).
function MapPaint.paint(worldId: string, name: string): Paint?
	local palette = PALETTES[worldId]
	if not palette then
		return nil
	end
	local entry: any = palette[key(worldId, MapFit.baseName(name))] or palette.default
	if entry[1] ~= nil then
		return { color = entry, material = "SmoothPlastic", transparency = 0 }
	end
	local color = entry.color
	if entry.cycle then
		color = entry.cycle[MapPaint.number(name) % #entry.cycle + 1]
	end
	return {
		color = color or palette.default :: any,
		material = entry.material or "SmoothPlastic",
		transparency = entry.transparency or 0,
	}
end

-- True when the world's palette names this part (not just its default).
function MapPaint.knows(worldId: string, name: string): boolean
	local palette = PALETTES[worldId]
	return palette ~= nil and palette[key(worldId, MapFit.baseName(name))] ~= nil
end

-- The worlds that have a palette.
function MapPaint.worlds(): { string }
	local out = {}
	for id in PALETTES do
		table.insert(out, id)
	end
	table.sort(out)
	return out
end

return MapPaint

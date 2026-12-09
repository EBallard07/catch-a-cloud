--!strict
-- Island map colours (D33, PLAN.md section 28): every Codex map part gets a
-- flat colour from its world's palette instead of the checkerboard texture.
local MapPaint = require("../src/shared/MapPaint")

local tests = {}

-- The part names in each staged Codex map (Studio, 2026-12-09), without the
-- markers and return-portal art that MapFit hides.
local MAP_PARTS = {
	StarryNight = {
		"Cloud fringe",
		"Constellation marker",
		"Luminescent pebble",
		"Moon crest",
		"Observatory step",
		"Observatory terrace",
		"Star lamp pedestal",
		"StarryNight rim",
		"StarryNight surface",
		"StarryNight underside",
		"Telescope barrel",
		"Telescope pedestal",
		"Telescope turntable",
		"Terrace cap",
		"Visitor trail corner",
		"Visitor trail",
	},
	CandySky = {
		"Candy arch stripe",
		"Candy plaza frosting",
		"Candy stick",
		"Candy swirl",
		"CandySky rim",
		"CandySky surface",
		"CandySky underside",
		"Candywalk arch",
		"Cloud fringe",
		"Cotton candy tree",
		"Gumdrop",
		"Swirl candy",
		"Visitor trail corner",
		"Visitor trail",
		"Wafer trunk",
	},
	BubbleBay = {
		"Bubble glint",
		"BubbleBay rim",
		"BubbleBay surface",
		"BubbleBay underside",
		"Cloud fringe",
		"Coral finger",
		"Dock buoy",
		"Dock footing",
		"Lagoon shallows",
		"Lagoon",
		"Pearl shoreline",
		"Pearlescent bubble",
		"Rounded coral tip",
		"Shore shell",
		"Visitor trail corner",
		"Visitor trail",
	},
	SnowglobeHills = {
		"Cloud fringe",
		"Cocoa door",
		"Cocoa hut",
		"Fir trunk",
		"Frosted fir",
		"Skate pond",
		"Sled lane",
		"Snow bank",
		"Snow mound",
		"Snow roof",
		"SnowglobeHills rim",
		"SnowglobeHills surface",
		"SnowglobeHills underside",
		"Visitor trail corner",
		"Visitor trail",
		"Warm window",
	},
	RainbowFalls = {
		"Basin shore",
		"Cliff grass lip",
		"Cloud fringe",
		"Impact foam",
		"Layered cliff",
		"Lower plunge pool",
		"Rainbow ribbon",
		"RainbowFalls rim",
		"RainbowFalls surface",
		"RainbowFalls underside",
		"River stone",
		"Upper spring",
		"Visitor trail corner",
		"Visitor trail",
		"Waterfall mist",
		"Waterfall ribbon",
	},
}

local function same(a: { number }, b: { number }): boolean
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end

tests["MapPaint: every part in the five maps has its own colour"] = function()
	for world, names in MAP_PARTS do
		for _, name in names do
			assert(MapPaint.knows(world, name .. ".007"), world .. " has no colour for " .. name)
		end
	end
	assert(#MapPaint.worlds() == 5, "five palettes")
end

tests["MapPaint: colours, materials and see-through values are in range"] = function()
	for world, names in MAP_PARTS do
		for i, name in names do
			local paint = MapPaint.paint(world, name .. "." .. i)
			assert(paint, world .. " " .. name .. " got no paint")
			for c = 1, 3 do
				local v = paint.color[c]
				assert(
					type(v) == "number" and v >= 0 and v <= 255,
					world .. " " .. name .. " colour out of range"
				)
			end
			assert(paint.transparency >= 0 and paint.transparency < 1, name .. " must stay visible")
			assert(type(paint.material) == "string" and #paint.material > 0, name .. " has a material")
		end
	end
end

tests["MapPaint: each world's ground has its own look"] = function()
	local night = MapPaint.paint("StarryNight", "StarryNight surface.001")
	local snow = MapPaint.paint("SnowglobeHills", "SnowglobeHills surface")
	assert(night and snow, "both grounds paint")
	assert(night.color[1] + night.color[2] + night.color[3] < 300, "Starry Night ground is dark")
	assert(snow.color[1] + snow.color[2] + snow.color[3] > 700, "Snowglobe ground is snowy white")
	local candy = MapPaint.paint("CandySky", "CandySky surface")
	assert(candy and not same(candy.color, night.color), "grounds differ")
end

tests["MapPaint: stripes and ribbons alternate by Blender number"] = function()
	local a = MapPaint.paint("CandySky", "Candy arch stripe.001")
	local b = MapPaint.paint("CandySky", "Candy arch stripe.002")
	assert(a and b and not same(a.color, b.color), "neighbouring stripes differ")
	local r1 = MapPaint.paint("RainbowFalls", "Rainbow ribbon.001")
	local r7 = MapPaint.paint("RainbowFalls", "Rainbow ribbon.007")
	assert(r1 and r7 and same(r1.color, r7.color), "the rainbow repeats after six")
	assert(MapPaint.number("Gumdrop.004") == 4 and MapPaint.number("Gumdrop") == 0, "Blender number")
end

tests["MapPaint: glowing, see-through and unknown parts"] = function()
	local lamp = MapPaint.paint("SnowglobeHills", "Warm window.001")
	assert(lamp and lamp.material == "Neon", "windows glow")
	local lagoon = MapPaint.paint("BubbleBay", "Lagoon")
	assert(lagoon and lagoon.transparency > 0, "water is a little see-through")
	local odd = MapPaint.paint("StarryNight", "Some new prop.002")
	assert(odd and odd.material == "SmoothPlastic", "an unlisted part gets the world default")
	assert(not MapPaint.knows("StarryNight", "Some new prop"), "but it is not listed")
	assert(MapPaint.paint("Meadow", "Anything") == nil, "a world without a palette is left alone")
end

return tests

--!strict
-- Model colours (D35): every Codex model part that wore the checkerboard
-- palette texture gets a flat colour or its cloud's / critter's own colour.
local ModelPaint = require("../src/shared/ModelPaint")

local tests = {}

local CLOUD_PARTS = {
	"PrimaryPart",
	"Left puff",
	"Right puff",
	"Top puff",
	"Top accent",
	"Eye",
	"Eye shine",
	"Cheek",
	"Mouth",
	"Tongue",
}

local CLOUD_EXTRAS = {
	Sunny = { "Sun halo", "Sun ray" },
	Rainy = { "Raindrop" },
	Windy = { "Drift tail" },
	MistCloud = { "Drift tail" },
	StarPuff = { "Crystal ray" },
	Snowflake = { "Crystal ray" },
	PrismCloud = { "Crystal ray" },
	MoonCloud = { "Crescent" },
	CocoaPuff = { "Marshmallow" },
	CottonCandy = { "Pearl" },
	Bubblegum = { "Pearl" },
	Seafoam = { "Pearl" },
	CoralPuff = { "Pearl" },
}

-- The textured part names of each staged template (Studio, 2026-12-10).
local MODEL_PARTS: { [string]: { string } } = {
	["Plants/BreezeBerry"] = {
		"Berry wax bloom",
		"Blueberry",
		"Berry branch",
		"Ground leaf",
		"Breeze leaf",
		"Soil patch",
	},
	["Plants/SunMelon"] = {
		"Melon leaf",
		"Soil patch",
		"Sun melon stripe",
		"Top leaf",
		"Curled stem",
		"Golden melon",
	},
	["Plants/RainLily"] = {
		"Soil patch",
		"Dew drop",
		"Rain Lily blade",
		"Lily petal",
		"Main lily stem",
		"Golden pollen",
	},
	["Decor/RainbowArch"] = { "Arch cloud support", "Rainbow arc" },
	["Decor/Fountain"] = {
		"Still water",
		"Water arc",
		"Fountain base",
		"Central pedestal",
		"Upper fountain cup",
		"Ceramic fountain bowl",
		"Pearl finial",
		"Rounded bowl rim",
	},
	["Decor/CloudWhale"] = {
		"Cloud bed scallop",
		"Whale fluke",
		"Whale flipper",
		"Whale cheek",
		"Whale eye",
		"Water spout",
		"Whale body",
		"Whale tail stock",
		"Water spout fork",
		"Cloud bed",
		"Whale pale belly",
	},
	["Decor/Lighthouse"] = {
		"Balcony railing",
		"Balcony rail post",
		"Striped lighthouse tower",
		"Lighthouse foundation",
		"Lighthouse finial",
		"Lookout balcony",
		"Lighthouse door",
		"Lantern glass",
		"Lighthouse cap",
	},
	["Decor/Swing"] = {
		"Swing rope",
		"Cloud seat back",
		"Swing frame leg",
		"Swing crossbeam",
		"Cloud pillar cap",
		"Cloud-shaped swing seat",
	},
	["Decor/CloudStatue"] = {
		"Pedestal",
		"Statue smile",
		"Statue base",
		"Statue cheek",
		"Statue eye",
		"Puffy stone carving",
		"Pedestal trim",
	},
	["Decor/Treehouse"] = {
		"Treehouse stair tread",
		"Treehouse trunk",
		"Root",
		"Treehouse stair handrail",
		"Leaf canopy",
		"Warm shingled roof",
		"Treehouse window",
		"Tree balcony",
		"Treehouse cabin",
		"Treehouse door",
	},
	["Decor/Lamp"] = {
		"Rounded ray",
		"Sun eye",
		"Sun globe",
		"Lamp pedestal",
		"Lamp collar",
		"Sun smile",
		"Lamp foot",
	},
	["Storm/StormKing"] = {
		"Mouth",
		"Eye",
		"Eye shine",
		"Top accent",
		"Rounded lightning crown",
		"Cheek",
		"Brow R",
		"Brow L",
		"Right puff",
		"PrimaryPart",
		"Top puff",
		"Tongue",
		"Left puff",
	},
	["Collectables/CloudHat"] = {
		"Satin band",
		"Hat cloud puff",
		"Embroidered smile",
		"Embroidered eye",
		"Embroidered cheek",
		"Cloud Hat brim",
		"Cloud Hat side charm",
	},
	["Collectables/Glider"] = {
		"Sail panel",
		"Ivory wing piping",
		"Harness support",
		"Glider handle",
		"Glider cloud crest",
		"Tailored wing rib",
		"Soft cloud wingtip",
	},
	["Collectables/SunCrown"] = {
		"Sun ray pearl",
		"Crown sun face",
		"Crown medallion ray",
		"Crown sun eye",
		"Rounded crown ray",
		"Crown foot",
		"Crown upper rim",
	},
	["Collectables/JumpCoil"] = {
		"Spring end cap",
		"Jump coil accent",
		"Jump charm",
		"Coil spring",
		"Jump coil collar",
	},
	["Collectables/SuperCoil"] = {
		"Spring end cap",
		"Coil spring",
		"Twin spring cuff",
		"Twin spring bridge",
		"Super coil badge",
	},
	["Collectables/SpeedShoes"] = {
		"Blueberry inner lining",
		"Cream lace",
		"Heel collar",
		"Cushion outsole",
		"Toe piped badge",
		"Peony sneaker upper",
		"Lightning stripe",
	},
	["Nimbus/Nimbus"] = {
		"EyeR",
		"PrimaryPart",
		"Catchlight",
		"Smile",
		"CheekL",
		"CheekR",
		"EyeL",
		"Catchlight small",
		"Tongue",
	},
}

local function split(path: string): (string, string)
	local kind, id = string.match(path, "^([^/]+)/(.+)$")
	return kind :: string, id :: string
end

tests["ModelPaint: every cloud part has its own colour or role"] = function()
	for cloud, extras in CLOUD_EXTRAS do
		for _, list in { CLOUD_PARTS, extras } do
			for _, name in list do
				assert(
					ModelPaint.knows("Clouds", cloud, name .. ".027"),
					cloud .. " has no colour for " .. name
				)
			end
		end
	end
end

tests["ModelPaint: every part of the other staged models has its own colour"] = function()
	for path, names in MODEL_PARTS do
		local kind, id = split(path)
		for _, name in names do
			assert(ModelPaint.knows(kind, id, name .. ".003"), path .. " has no colour for " .. name)
		end
	end
end

tests["ModelPaint: colours, materials and see-through values are in range"] = function()
	local function check(kind: string, id: string, name: string)
		local p = ModelPaint.paint(kind, id, name)
		assert(p, kind .. "/" .. id .. " " .. name .. " has a paint")
		assert((p.color ~= nil) ~= (p.role ~= nil), name .. ": exactly one of colour and role")
		if p.color then
			assert(#p.color == 3, name .. " colour has three channels")
			for _, c in p.color do
				assert(c >= 0 and c <= 255, name .. " colour in range")
			end
		end
		assert(p.transparency >= 0 and p.transparency < 1, name .. " stays visible")
		assert(type(p.material) == "string", name .. " material")
	end
	for path, names in MODEL_PARTS do
		local kind, id = split(path)
		for _, name in names do
			for i = 0, 7 do
				check(kind, id, name .. "." .. i)
			end
		end
	end
	for cloud, extras in CLOUD_EXTRAS do
		for _, list in { CLOUD_PARTS, extras } do
			for _, name in list do
				check("Clouds", cloud, name)
			end
		end
	end
end

tests["ModelPaint: clouds and critters wear their own config colours"] = function()
	local body = ModelPaint.paint("Clouds", "Sunny", "Left puff.027")
	assert(body and body.role == "body", "a puff is the cloud's body colour")
	local accent = ModelPaint.paint("Clouds", "Rainy", "Top accent.003")
	assert(accent and accent.role == "accent", "the top accent is the cloud's accent")
	local critter = ModelPaint.paint("Critters", "Hedgehog", "PrimaryPart")
	assert(critter and critter.role == "body", "a critter is its own colour")
	local newCloud = ModelPaint.paint("Clouds", "SomeNewCloud", "Wobble.001")
	assert(newCloud and newCloud.role == "body", "an unknown cloud part takes the body colour")
end

tests["ModelPaint: faces are shared and dark-eyed"] = function()
	local cloudEye = ModelPaint.paint("Clouds", "Windy", "Eye.001")
	local stormEye = ModelPaint.paint("Storm", "StormKing", "Eye.002")
	local nimbusEye = ModelPaint.paint("Nimbus", "Nimbus", "EyeL")
	assert(cloudEye and stormEye and nimbusEye, "every face has eyes")
	local c = cloudEye.color :: { number }
	assert(c[1] < 100 and c[2] < 100 and c[3] < 100, "eyes are dark")
	assert(
		(stormEye.color :: { number })[1] == c[1] and (nimbusEye.color :: { number })[1] == c[1],
		"one face"
	)
end

tests["ModelPaint: stripes and rainbows alternate by Blender number"] = function()
	local a = ModelPaint.paint("Decor", "Lighthouse", "Striped lighthouse tower.001")
	local b = ModelPaint.paint("Decor", "Lighthouse", "Striped lighthouse tower.002")
	assert(a and b and (a.color :: any)[2] ~= (b.color :: any)[2], "stripes alternate")
	local r1 = ModelPaint.paint("Decor", "RainbowArch", "Rainbow arc.001")
	local r2 = ModelPaint.paint("Decor", "RainbowArch", "Rainbow arc.002")
	assert(r1 and r2 and (r1.color :: any)[3] ~= (r2.color :: any)[3], "rainbow bands differ")
end

tests["ModelPaint: unknown parts and kinds"] = function()
	local odd = ModelPaint.paint("Decor", "Lamp", "Some new prop.002")
	assert(odd and odd.color, "an unknown part gets the model's default colour")
	assert(not ModelPaint.knows("Decor", "Lamp", "Some new prop"), "but it is not listed")
	assert(ModelPaint.paint("Maps", "CandySky", "Gumdrop") == nil, "maps are MapPaint's job")
	local flower = ModelPaint.paint("Decor", "FlowerArch", "PrimaryPart")
	assert(flower and flower.color, "a single-mesh decor gets its default colour")
end

return tests

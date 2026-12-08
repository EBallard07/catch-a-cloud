--!strict
-- Every catchable cloud has a name (D27 S3), so a catch is "Mo the Moon Cloud",
-- not "a cloud". The name comes from the cloud's seed, so every player sees
-- the same name for the same cloud. Pure Luau.

local CloudNames = {}

CloudNames.NAMES = {
	"Mo",
	"Puff",
	"Nimbo",
	"Coco",
	"Lulu",
	"Pip",
	"Bobo",
	"Fizz",
	"Mimi",
	"Tofu",
	"Wisp",
	"Dot",
	"Zuzu",
	"Bean",
	"Kiki",
	"Momo",
	"Biscuit",
	"Mochi",
	"Pebble",
	"Sunny",
	"Drizzle",
	"Waffle",
	"Noodle",
	"Pudding",
	"Sprout",
	"Twinkle",
	"Bubbles",
	"Marsh",
	"Cotton",
	"Snickers",
	"Taffy",
	"Pom",
	"Gumdrop",
	"Willow",
	"Breezy",
	"Jelly",
	"Button",
	"Cupcake",
	"Hops",
	"Nugget",
}

-- The cloud's first name from its seed (any number; non-numbers give the first name).
function CloudNames.firstName(seed: any): string
	local n = if type(seed) == "number" and seed == seed then math.floor(math.abs(seed)) else 0
	return CloudNames.NAMES[(n % #CloudNames.NAMES) + 1]
end

-- "Mo the Moon Cloud" from a seed and the type's display name.
function CloudNames.full(seed: any, typeName: string): string
	return CloudNames.firstName(seed) .. " the " .. typeName
end

return CloudNames

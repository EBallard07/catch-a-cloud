--!strict
-- Sticker pictures (D29): every critter has one approved image id, and no
-- id points at a critter that does not exist.
local CritterConfig = require("../src/shared/Config/CritterConfig")
local StickerImageIds = require("../src/shared/Config/StickerImageIds")

local tests = {}

tests["Stickers: every critter has an image id and every id has a critter"] = function()
	local images = StickerImageIds :: { [string]: string }
	local ids = {}
	for _, def in (CritterConfig :: any).List do
		ids[def.id] = true
		local image = images[def.id]
		assert(image, def.id .. " has no sticker image")
		assert(string.match(image, "^rbxassetid://%d+$"), def.id .. " image is not an rbxassetid")
	end
	local seen = {}
	for id, image in images do
		assert(ids[id], id .. " is not a CritterConfig id")
		assert(not seen[image], id .. " shares an image with " .. tostring(seen[image]))
		seen[image] = id
	end
end

return tests

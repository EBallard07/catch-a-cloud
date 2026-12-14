--!strict
-- D54: the Sky Boutique's pure rules.
local Boutique = require("../src/shared/Boutique")
local BoutiqueConfig = require("../src/shared/Config/BoutiqueConfig")

local tests = {}

tests["Boutique: the shelf is the 15 items Emile approved on 2026-12-14"] = function()
	local cfg = BoutiqueConfig :: any
	assert(cfg.Enabled == true, "open after Emile's yes")
	assert(#cfg.Items == 15, "exactly the approved list")
	assert(#Boutique.clean(cfg.Items, cfg.MaxItems) == 15, "every approved id is valid and unique")
	assert(cfg.MaxTryOns >= 1 and cfg.InfoCacheSeconds > 0, "tunables present")
end

tests["Boutique: clean keeps order and drops zero, bad and duplicate ids"] = function()
	local list = Boutique.clean({
		{ assetId = 30, note = "b" },
		{ assetId = 0 },
		{ assetId = -5 },
		{ assetId = 1.5 },
		{ assetId = "7" },
		{ assetId = 10 },
		{ assetId = 30 },
		"junk",
	})
	assert(#list == 2, "two valid ids, got " .. #list)
	assert(list[1].assetId == 30 and list[1].note == "b", "order and note kept")
	assert(list[2].assetId == 10 and list[2].note == nil, "second kept")
	assert(#Boutique.clean(nil) == 0, "non-table is empty")
end

tests["Boutique: clean respects the max"] = function()
	local items = {}
	for i = 1, 10 do
		items[i] = { assetId = i }
	end
	assert(#Boutique.clean(items, 4) == 4, "capped at 4")
end

tests["Boutique: asset types map to accessory types"] = function()
	local expected = {
		[8] = "Hat",
		[41] = "Hair",
		[42] = "Face",
		[43] = "Neck",
		[44] = "Shoulder",
		[45] = "Front",
		[46] = "Back",
		[47] = "Waist",
	}
	for id, name in expected do
		local acc = Boutique.accessoryFor(id)
		assert(acc and acc.name == name and not acc.layered, "type " .. id)
	end
	local jacket = Boutique.accessoryFor(67)
	assert(jacket and jacket.layered and jacket.name == "Jacket", "layered jacket")
	assert(Boutique.accessoryFor(1) == nil, "images are not wearable")
	assert(Boutique.accessoryFor("8") == nil, "wrong type is nil")
end

tests["Boutique: only listed ids may be tried on"] = function()
	local list = Boutique.clean({ { assetId = 5 }, { assetId = 6 } })
	local ok = Boutique.canWear(list, 5, {}, 3)
	assert(ok, "listed id allowed")
	local no, why = Boutique.canWear(list, 99, {}, 3)
	assert(not no and why == "not_listed", "unlisted refused")
	assert(not Boutique.canWear(list, "5", {}, 3), "wrong type refused")
	assert(not Boutique.canWear(list, 0, {}, 3), "zero refused")
	assert(not Boutique.canWear({}, 5, {}, 3), "empty list refuses everything")
end

tests["Boutique: try-ons are capped but a repeat is fine"] = function()
	local list = Boutique.clean({ { assetId = 1 }, { assetId = 2 }, { assetId = 3 }, { assetId = 4 } })
	local worn = { 1, 2, 3 }
	local ok, why = Boutique.canWear(list, 4, worn, 3)
	assert(not ok and why == "too_many", "fourth refused")
	assert(Boutique.canWear(list, 2, worn, 3), "already on is allowed")
end

tests["Boutique: worn lists add and remove without duplicates"] = function()
	local w = Boutique.withWorn({ 1 }, 2)
	w = Boutique.withWorn(w, 2)
	assert(#w == 2 and w[2] == 2, "added once")
	w = Boutique.withoutWorn(w, 1)
	assert(#w == 1 and w[1] == 2, "removed")
end

tests["Boutique: price text"] = function()
	assert(Boutique.priceText(0) == "Free" and Boutique.priceText(nil) == "Free", "free")
	assert(Boutique.priceText(75) == "75 Robux", "robux")
end

return tests

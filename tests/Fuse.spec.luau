--!strict
-- Fusing (D31 S6, PLAN.md section 26): three the same make one of the next
-- tier; pens, tows and loans are never used; Secret is the top; the save
-- still loads.
local Fuse = require("../src/shared/Fuse")
local RarityConfig = require("../src/shared/Config/RarityConfig")
local DataSchema = require("../src/shared/DataSchema")

local tests = {}
local rarity: any = RarityConfig
local T0 = 1_800_000_000

local function save(): any
	local d: any = DataSchema.template()
	d.island.level = 3
	return d
end

local function add(d: any, n: number, cloudType: string, variant: string?, tier: string?): { string }
	local out = {}
	for _ = 1, n do
		table.insert(out, assert(DataSchema.addCloud(d, cloudType, T0, 999, variant, tier)))
	end
	return out
end

tests["Fuse: three the same make one of the next tier"] = function()
	local d = save()
	local uids = add(d, 4, "Sunny", "Golden", "Rare")
	local before = DataSchema.cloudCount(d)
	local uid, tier = Fuse.fuse(rarity, d, "Sunny:Golden:Rare", T0 + 5)
	assert(uid and tier == "Epic", "Rare fuses into Epic")
	local new = d.clouds[uid :: string]
	assert(new.type == "Sunny" and new.variant == "Golden" and new.tier == "Epic", "kind and variant kept")
	assert(DataSchema.cloudCount(d) == before - 2, "three became one")
	assert(d.clouds[uids[1]] == nil and d.clouds[uids[3]] == nil, "the oldest three went")
	assert(d.clouds[uids[4]] ~= nil, "the newest stayed")
	local _, why = Fuse.fuse(rarity, d, "Sunny:Golden:Rare", T0)
	assert(why == "not_enough", "only one Rare Golden is left")
	assert(DataSchema.load(d), "the save still loads")
end

tests["Fuse: Common clouds fuse to Uncommon, Normal stays plain"] = function()
	local d = save()
	add(d, 3, "Rainy", nil, nil)
	local uid, tier = Fuse.fuse(rarity, d, "Rainy:Normal:Common", T0)
	assert(tier == "Uncommon" and d.clouds[uid :: string].variant == nil, "a plain Uncommon Rainy")
end

tests["Fuse: pens, tows and loans are never fused"] = function()
	local d = save()
	local uids = add(d, 3, "Sunny", nil, "Rare")
	d.pens["1"] = { uid = uids[1], pending = 0, since = T0 }
	local _, why = Fuse.fuse(rarity, d, "Sunny:Normal:Rare", T0)
	assert(why == "not_enough", "a penned cloud doesn't count")
	d.pens["1"] = nil
	_, why = Fuse.fuse(rarity, d, "Sunny:Normal:Rare", T0, { [uids[2]] = true })
	assert(why == "not_enough", "a towed or borrowed cloud doesn't count")
	assert(DataSchema.cloudCount(d) == 3, "a refused fuse changes nothing")
	assert(Fuse.fuse(rarity, d, "Sunny:Normal:Rare", T0), "all three free: it fuses")
end

tests["Fuse: Secret is the top, junk is refused"] = function()
	local d = save()
	local top = rarity.Order[#rarity.Order]
	add(d, 3, "Sunny", nil, top)
	local _, why = Fuse.fuse(rarity, d, "Sunny:Normal:" .. top, T0)
	assert(why == "top", "nothing above " .. top)
	for _, junk in { "", "Sunny", "Sunny:Normal:Shiny", 5, string.rep("a", 80) } do
		local _, reason = Fuse.fuse(rarity, d, junk, T0)
		assert(reason == "bad_stack", "junk refused: " .. tostring(junk))
	end
end

return tests

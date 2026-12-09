--!strict
-- Tow it home (D31 S4, PLAN.md section 26): room for 3, docking in order,
-- pens full, clouds that left, the slower tow, and what counts as home.
local Tow = require("../src/shared/Tow")
local TowConfig = require("../src/shared/Config/TowConfig")
local PenConfig = require("../src/shared/Config/PenConfig")
local RarityConfig = require("../src/shared/Config/RarityConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local DataSchema = require("../src/shared/DataSchema")

local tests = {}
local ctx: any = { cfg = PenConfig, cloudTypes = CloudTypes, rarity = RarityConfig }
local cfg: any = TowConfig
local T0 = 1_800_000_000

local function save()
	local d: any = DataSchema.template()
	d.island.level = 1 -- two open pens
	return d
end

tests["Tow: up to Max, no repeats, only uids"] = function()
	local list = {}
	for i = 1, cfg.Max do
		assert(Tow.add(cfg, list, tostring(i)), "room for " .. i)
	end
	assert(not Tow.add(cfg, list, "99"), "no room past Max")
	local short = { "1" }
	assert(not Tow.add(cfg, short, "1"), "the same cloud twice")
	assert(not Tow.add(cfg, short, 5), "a number is not a uid")
end

tests["Tow: arriving docks in order, the rest wait"] = function()
	local d = save()
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	local b = assert(DataSchema.addCloud(d, "Rainy", T0, 200, nil, "Rare"))
	local c = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	local list = { a, b, c }
	local docked, left = Tow.dock(ctx, d, list, T0)
	assert(docked[a] == "1" and docked[b] == "2", "first empty pens, in catch order")
	assert(docked[c] == nil and left == 1, "a third cloud finds no pen at level 1")
	assert(#list == 0, "the tow ends on arrival")
	assert(d.clouds[c], "the cloud with no pen is still in the collection")
	assert(d.pens["1"].since == T0, "a docked cloud starts earning on arrival")
end

tests["Tow: clouds traded away or penned by hand drop off"] = function()
	local d = save()
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	local b = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, nil))
	local list = { a, b, "404" }
	d.pens["1"] = { uid = b, pending = 0, since = T0 }
	assert(Tow.prune(d, list), "something dropped")
	assert(#list == 1 and list[1] == a, "only the free, owned cloud stays")
	assert(not Tow.prune(d, list), "nothing more to drop")
end

tests["Tow: Epic and up tow slower"] = function()
	local d = save()
	local a = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, "Rare"))
	local e = assert(DataSchema.addCloud(d, "Sunny", T0, 200, nil, cfg.SlowFrom))
	assert(Tow.speed(cfg, RarityConfig :: any, d, { a }) == 1, "a Rare tows at full speed")
	assert(Tow.speed(cfg, RarityConfig :: any, d, { a, e }) == cfg.SlowFactor, "an Epic slows you")
	assert(cfg.SlowFactor > 0.5 and cfg.SlowFactor < 1, "slower, not stuck")
end

tests["Tow: home is near the island centre"] = function()
	local c = { X = 100, Y = 50, Z = -20 }
	assert(Tow.atHome(cfg, c, { X = 110, Y = 53, Z = -20 }), "on the island")
	assert(not Tow.atHome(cfg, c, { X = 100 + cfg.DockRange + 1, Y = 50, Z = -20 }), "past the edge")
	assert(not Tow.atHome(cfg, c, { X = 100, Y = 50 + cfg.DockHeight + 1, Z = -20 }), "high above it")
end

tests["Tow: every tow has its own spot"] = function()
	assert(#cfg.Spots >= cfg.Max + 1, "a spot for each of the Max tows and a borrowed one")
	for i, a in cfg.Spots do
		assert(a[2] > 2, "tow " .. i .. " floats above the pet's height")
		for j = i + 1, #cfg.Spots do
			local b = cfg.Spots[j]
			local d = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
			assert(d >= cfg.Size, "tows " .. i .. " and " .. j .. " don't overlap")
		end
	end
end

return tests

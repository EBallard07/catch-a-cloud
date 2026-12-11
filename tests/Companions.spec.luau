--!strict
-- D43 companion pets (Emile approved 2026-12-11): earned free, some limited,
-- looks only, never sold or traded.
local Companions = require("../src/shared/Companions")
local CompanionConfig = require("../src/shared/Config/CompanionConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local DataSchema = require("../src/shared/DataSchema")

local cfg: any = CompanionConfig
local CT: any = CloudTypes
local tests = {}
local SNOW = cfg.List.SnowOwl.event

local function snowCloud(): string
	for id, def in CT do
		if def.world == "SnowglobeHills" then
			return id
		end
	end
	error("no Snowglobe Hills cloud")
end

tests["D43: eight companions, all earned, some limited, none are clouds"] = function()
	assert(#cfg.Order == 8, "expected 8 companions, got " .. #cfg.Order)
	local limited = 0
	for _, id in cfg.Order do
		local pet = cfg.List[id]
		assert(pet and pet.id == id, id .. " missing")
		assert(not CT[id], id .. " is a cloud type")
		assert(pet.goal and pet.goal.n >= 1, id .. " has no goal")
		assert(not (pet :: any).robuxProduct and not (pet :: any).sunbeams, id .. " is sold")
		assert(not (pet :: any).effect, id .. " does more than look nice")
		if pet.event then
			limited += 1
			assert(pet.event.ends > pet.event.starts, id .. " event ends before it starts")
			assert(pet.goal.kind == "event" and pet.goal.world, id .. " limited goal shape")
		end
	end
	assert(limited >= 1 and limited < 8, "limited count " .. limited)
end

tests["D43: a permanent companion joins once its goal is done"] = function()
	local d: any = DataSchema.template()
	assert(#Companions.tick(cfg, d, SNOW.starts - 100, CT) == 0, "earned with nothing done")
	d.plaza.obby = true
	local earned = Companions.tick(cfg, d, SNOW.starts - 100, CT)
	assert(#earned == 1 and earned[1] == "SunBee", "obby did not give the Sun Bee")
	assert(not Companions.pending(cfg, d, SNOW.starts - 100, CT), "still pending after the grant")
	assert(Companions.equip(cfg, d, "SunBee"), "can't follow")
	assert(d.companions.equipped == "SunBee")
	local ok, why = Companions.equip(cfg, d, "SkyFox")
	assert(not ok and why == "not_owned", "followed a companion not owned")
	assert(Companions.equip(cfg, d, nil) and d.companions.equipped == nil, "can't send home")
end

tests["D43: a limited pet counts only catches made during its event"] = function()
	local d: any = DataSchema.template()
	local cloud = snowCloud()
	d.stats.catches[cloud] = 100 -- caught before the event: doesn't count
	assert(Companions.pending(cfg, d, SNOW.starts + 10, CT), "event start not pending")
	Companions.tick(cfg, d, SNOW.starts + 10, CT)
	assert(d.companions.events.SnowOwl == 100, "event counter did not start at 100")
	local have = Companions.progress(cfg, d, "SnowOwl", CT)
	assert(have == 0, "old catches counted: " .. have)
	d.stats.catches[cloud] = 139
	assert(#Companions.tick(cfg, d, SNOW.starts + 20, CT) == 0, "earned at 39 of 40")
	d.stats.catches[cloud] = 140
	local earned = Companions.tick(cfg, d, SNOW.starts + 30, CT)
	assert(table.find(earned, "SnowOwl"), "40 event catches did not earn the Snow Owl")
end

tests["D43: a missed event resets, and nothing is earned outside it"] = function()
	local d: any = DataSchema.template()
	local cloud = snowCloud()
	Companions.tick(cfg, d, SNOW.starts + 10, CT)
	d.stats.catches[cloud] = 20
	Companions.tick(cfg, d, SNOW.ends + 10, CT)
	assert(d.companions.events.SnowOwl == nil, "counter kept after the event")
	d.stats.catches[cloud] = 500
	Companions.tick(cfg, d, SNOW.ends + 20, CT)
	assert(not d.companions.owned.SnowOwl, "earned after the event ended")
end

tests["D43: the save field cleans and validates"] = function()
	local d: any = DataSchema.template()
	assert(DataSchema.validate(d), "template invalid")
	local clean = Companions.clean({
		owned = { SkyFox = true, Dragon = true, Puffin = "yes" },
		equipped = "Puffin",
		events = { SnowOwl = 12.7, SkyFox = 3, BubbleOtter = -1 },
	}, cfg)
	assert(clean.owned.SkyFox and not clean.owned.Dragon and not clean.owned.Puffin, "owned not cleaned")
	assert(clean.equipped == nil, "kept a followed pet not owned")
	assert(clean.events.SnowOwl == 12 and clean.events.SkyFox == nil, "events not cleaned")
	assert(clean.events.BubbleOtter == nil, "kept a negative counter")
	local loaded: any = DataSchema.load({ version = 1, companions = "junk" })
	assert(loaded == nil or type(loaded.companions.owned) == "table", "junk companions survived a load")
	local view = DataSchema.view(d)
	assert(view.companions and view.companions.progress.SkyFox, "view lacks companion progress")
end

return tests

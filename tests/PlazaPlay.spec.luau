--!strict
-- D42 Plaza play: the daily fluff cap, the obby finish and checkpoints, the
-- Sunbeam Dash fair-speed check, Fluff Toss timing, Easter eggs and the save.
local PlazaPlay = require("../src/shared/PlazaPlay")
local PlazaConfig = require("../src/shared/Config/PlazaConfig")
local WorldConfig = require("../src/shared/Config/WorldConfig")
local CollectableConfig = require("../src/shared/Config/CollectableConfig")
local DataSchema = require("../src/shared/DataSchema")
local Worlds = require("../src/shared/Worlds")
local CloudTypes = require("../src/shared/Config/CloudTypes")

local cfg: any = PlazaConfig
local tests = {}

tests["D42: plaza fluff stops at the daily cap and starts again tomorrow"] = function()
	local s = PlazaPlay.template()
	assert(PlazaPlay.grant(s, 10, cfg.DailyFluffCap - 5, cfg) == cfg.DailyFluffCap - 5)
	assert(PlazaPlay.grant(s, 10, 20, cfg) == 5, "the cap let more through")
	assert(PlazaPlay.grant(s, 10, 20, cfg) == 0, "past the cap")
	assert(PlazaPlay.grant(s, 11, 20, cfg) == 20, "a new day starts over")
end

tests["D42: the obby pays its first clear once and its daily fluff once a day"] = function()
	local s = PlazaPlay.template()
	local first, fluff = PlazaPlay.finishObby(s, 5, cfg)
	assert(first and fluff == cfg.Obby.dailyFluff)
	first, fluff = PlazaPlay.finishObby(s, 5, cfg)
	assert(not first and fluff == 0, "paid twice in a day")
	first, fluff = PlazaPlay.finishObby(s, 6, cfg)
	assert(not first and fluff == cfg.Obby.dailyFluff, "no daily fluff on a new day")
	assert(PlazaPlay.reach(0, 1, cfg) == 1 and PlazaPlay.reach(1, 3, cfg) == 1, "checkpoints skipped ahead")
	assert(PlazaPlay.reach(2, 1, cfg) == 2, "an old checkpoint moved you back")
	assert(cfg.Obby.checkpoints == 3)
	local item = (CollectableConfig :: any).Items[cfg.Obby.firstClearItem]
	assert(item and item.prize and not item.sunbeams, "the obby prize is missing or for sale")
end

tests["D42: Sunbeam Dash counts each orb once, only at a fair speed and in time"] = function()
	local run = PlazaPlay.newRun(100)
	assert(PlazaPlay.dashOrb(run, 1, 101, cfg))
	assert(not PlazaPlay.dashOrb(run, 1, 103, cfg), "an orb counted twice")
	assert(not PlazaPlay.dashOrb(run, 2, 101 + cfg.Dash.minGap / 2, cfg), "too fast")
	assert(PlazaPlay.dashOrb(run, 2, 102, cfg))
	assert(not PlazaPlay.dashOrb(run, cfg.Dash.orbs + 1, 105, cfg), "an orb that doesn't exist")
	assert(not PlazaPlay.dashOrb(run, 3, 100 + cfg.Dash.seconds + cfg.Dash.grace + 1, cfg), "after time")
	assert(run.count == 2)
end

tests["D42: Fluff Toss hits only when the ring is in the middle"] = function()
	local period = cfg.Toss.period
	assert(PlazaPlay.tossHits(0, cfg), "the ring starts in the middle")
	assert(not PlazaPlay.tossHits(period / 4, cfg), "a toss at the far side hit")
	assert(math.abs(PlazaPlay.ringAt(period / 4, cfg) - 1) < 1e-9, "a quarter swing is the right edge")
end

tests["D42: ten eggs, each found once, the last one says so"] = function()
	assert(#cfg.Eggs == 10, "ten Easter eggs")
	local s = PlazaPlay.template()
	local found, all = PlazaPlay.findEgg(s, "Nope", cfg)
	assert(not found and not all)
	for i, egg in cfg.Eggs do
		found, all = PlazaPlay.findEgg(s, egg.id, cfg)
		assert(found and all == (i == #cfg.Eggs), egg.id)
		assert(type(egg.hint) == "string" and #egg.hint > 0, egg.id .. " needs a hint")
	end
	found = PlazaPlay.findEgg(s, cfg.Eggs[1].id, cfg)
	assert(not found, "an egg found twice")
	local item = (CollectableConfig :: any).Items[cfg.EggsItem]
	assert(item and item.prize and not item.sunbeams, "the egg hunt prize is missing or for sale")
end

tests["playtest 2026-12-14: no egg is buried in the plaza or out of reach"] = function()
	for _, egg in cfg.Eggs do
		local range = egg.range or cfg.EggRange
		assert(type(range) == "number" and range >= 8 and range <= 25, egg.id .. " has an odd find range")
		if egg.angle and not egg.anchor then
			-- under the walkable top only at the rim, where the rock has stepped in
			assert((egg.y or 0) >= 0 or egg.dist >= 245, egg.id .. " sits inside the plaza rock")
			-- a raised egg must be within its range of a player standing below
			assert((egg.y or 0) <= range - 3, egg.id .. " floats out of reach")
		end
	end
end

tests["D42: the plaza save field loads, cleans and validates"] = function()
	local d: any = DataSchema.template()
	assert(DataSchema.validate(d))
	d.plaza.eggs.Fake = true
	d.plaza.eggs.Bottle = true
	d.plaza.playFluff = -3
	local loaded = assert(DataSchema.load(d))
	assert(loaded.plaza.eggs.Fake == nil and loaded.plaza.eggs.Bottle == true, "eggs not cleaned")
	assert(loaded.plaza.playFluff == 0, "a bad count stayed")
	local old: any = DataSchema.template()
	old.plaza = nil
	local migrated = assert(DataSchema.load(old))
	assert(type(migrated.plaza) == "table" and migrated.plaza.obby == false, "an old save got no plaza table")
end

tests["D42: the plaza is massive and its zones include the new games"] = function()
	local plaza = (WorldConfig :: any).Plaza
	assert(Worlds.plazaReach(plaza) * 2 > 800, "the plaza is not much bigger than 500 studs across")
	local kinds = {}
	for _, zone in plaza.zones do
		kinds[zone.kind] = true
	end
	for _, kind in { "field", "obby", "dash", "toss", "puddle" } do
		assert(kinds[kind], "no " .. kind .. " zone")
	end
end

tests["D42: Snowglobe Hills asks for the Plaza obby"] = function()
	local d: any = DataSchema.template()
	local goals = Worlds.progress(WorldConfig :: any, d, "SnowglobeHills", CloudTypes :: any)
	local g
	for _, x in goals do
		if x.kind == "obby" then
			g = x
		end
	end
	assert(g, "no obby goal")
	assert(g.have == 0, "obby counted before a clear")
	d.plaza.obby = true
	for _, x in Worlds.progress(WorldConfig :: any, d, "SnowglobeHills", CloudTypes :: any) do
		if x.kind == "obby" then
			assert(x.have == 1, "obby clear not counted")
		end
	end
end

tests["Plaza flower: five lobes, a game in each, a gate at each tip"] = function()
	local plaza = (WorldConfig :: any).Plaza
	assert(#plaza.lobes == 5, "five lobes")
	local used, gated = {}, {}
	for _, zone in plaza.zones do
		if zone.lobe then
			assert(not used[zone.lobe], zone.lobe .. " holds two games")
			used[zone.lobe] = true
		end
	end
	for id, lobeId in plaza.gates do
		assert((WorldConfig :: any).Worlds[id], id .. " is not a Sky World")
		assert(not gated[lobeId], lobeId .. " has two gates")
		gated[lobeId] = true
		local angle, dist = Worlds.gateSpot(plaza, id)
		local lobe = Worlds.lobe(plaza, lobeId)
		assert(angle == lobe.angle and dist and dist > plaza.radius, id .. " gate is not out on its lobe")
	end
	for _, lobe in plaza.lobes do
		assert(used[lobe.id] and gated[lobe.id], lobe.id .. " is empty")
	end
	-- every egg placed by angle stands on the core or a lobe
	for _, egg in cfg.Eggs do
		if egg.angle then
			local ex, ez = Worlds.zoneCentre({ angle = egg.angle, dist = egg.dist })
			local on = egg.dist <= plaza.radius
			for _, lobe in plaza.lobes do
				local lx, lz = Worlds.zoneCentre(lobe)
				on = on or math.sqrt((ex - lx) ^ 2 + (ez - lz) ^ 2) <= lobe.r
			end
			assert(on, egg.id .. " egg floats in the sky")
		end
		if egg.zone then
			local found = false
			for _, zone in plaza.zones do
				found = found or zone.id == egg.zone
			end
			assert(found, egg.id .. " names no zone")
		end
	end
	local bad = table.clone(plaza)
	bad.lobes = { { id = "Far", angle = 0, dist = 400, r = 50 } }
	bad.zones = { { id = "X", kind = "toss", lobe = "Far", angle = 0, dist = 360, r = 30 } }
	bad.gates = { CandySky = "Nowhere" }
	local problems = Worlds.plazaProblems(bad)
	assert(#problems == 3, "detached lobe, zone off it, gate without lobe: " .. table.concat(problems, "; "))
end

tests["D42: Puddle Hop counts a player who dropped through a popped tile as out"] = function()
	local half = PlazaConfig.Puddle.grid * PlazaConfig.Puddle.tile / 2
	assert(PlazaPlay.onPuddle(3, 3, -5, half), "standing on a tile")
	-- the lobe ground is 4 studs under the tile tops: a root there sits about 1 under
	assert(not PlazaPlay.onPuddle(3, -1.1, -5, half), "on the ground under a popped tile")
	assert(not PlazaPlay.onPuddle(half + 1, 3, 0, half), "beside the arena")
	assert(not PlazaPlay.onPuddle(0, 20, 0, half), "far above")
end

tests["D42: a Puddle Hop round always leaves fewer winners than players"] = function()
	local w = PlazaConfig.Puddle.winners
	assert(PlazaPlay.puddleWinners(2, w) == 1)
	assert(PlazaPlay.puddleWinners(3, w) == 2)
	assert(PlazaPlay.puddleWinners(4, w) == 3)
	assert(PlazaPlay.puddleWinners(8, w) == w)
	assert(PlazaPlay.puddleWinners(2, w) < 2)
end

tests["W3: one player plays Puddle Hop alone, two or more play last one standing"] = function()
	assert(PlazaConfig.Puddle.minPlayers == 1, "a lone player can start a round")
	assert(PlazaPlay.puddleSolo(1), "one player is solo")
	assert(not PlazaPlay.puddleSolo(2), "two players race")
	-- a solo round never runs out of tiles before the time is up
	local pops = PlazaConfig.Puddle.soloSeconds / PlazaConfig.Puddle.soloPopEvery
	assert(pops < PlazaConfig.Puddle.grid ^ 2, "the arena empties before a solo round ends")
end

tests["W3: the obby best time only counts real, faster clears"] = function()
	assert(PlazaPlay.betterObbyTime(nil, 40, 10), "first clear sets the best")
	assert(PlazaPlay.betterObbyTime(40, 35, 10), "faster wins")
	assert(not PlazaPlay.betterObbyTime(40, 45, 10), "slower does not")
	assert(not PlazaPlay.betterObbyTime(nil, 5, 10), "too fast to be real")
end

return tests

-- Gate tests for D26 (PLAN.md section 21): every world is complete, the ring
-- layout keeps worlds streaming apart, falls are caught at every slot, cloud
-- spots cover the small islands, bounces are capped, and the critter reward
-- total comes from the config. Written so a seventh world needs only config.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Worlds = require("../src/shared/Worlds")
local WorldConfig = require("../src/shared/Config/WorldConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local CritterConfig = require("../src/shared/Config/CritterConfig")
local ActivityConfig = require("../src/shared/Config/ActivityConfig")
local Critters = require("../src/shared/Critters")
local DataSchema = require("../src/shared/DataSchema")
local FallCheck = require("../src/shared/FallCheck")

local cfg = WorldConfig :: any
local tests = {}

local function skyIds(): { string }
	local ids = {}
	for _, id in cfg.Order do
		if id ~= cfg.Hub then
			table.insert(ids, id)
		end
	end
	return ids
end

local function has(list: { string }, value: any): boolean
	return table.find(list, value) ~= nil
end

tests["Six worlds: every world has a unique slot, in order"] = function()
	local seen = {}
	local last = -1
	for i, id in cfg.Order do
		local def = cfg.Worlds[id]
		assert(def and def.id == id, id .. " has a matching entry")
		assert(def.order == i, id .. " order matches its place in Order")
		assert(type(def.displayName) == "string" and #def.displayName > 0, id .. " has a name")
		assert(def.order > last, id .. " comes after the world before it")
		last = def.order
		if id == cfg.Hub then
			assert(def.price == 0 and def.slot == nil, "the hub is free and sits at the centre")
		else
			assert(
				type(def.slot) == "number" and def.slot >= 1 and def.slot <= cfg.Slots,
				id .. " slot in range"
			)
			assert(def.slot % 1 == 0 and not seen[def.slot], id .. " has its own slot")
			seen[def.slot] = true
		end
	end
	local count = 0
	for _ in cfg.Worlds do
		count += 1
	end
	assert(count == #cfg.Order, "every world is in Order once")
end

tests["Six worlds: every Sky World has a look and an ambience"] = function()
	for _, id in skyIds() do
		local def = cfg.Worlds[id]
		local look = def.look
		assert(
			type(look) == "table" and type(look.lighting) == "table" and type(look.atmosphere) == "table",
			id .. " look"
		)
		-- colours are nil under Lune (no Color3); the numbers must be set
		assert(type(look.lighting.ClockTime) == "number", id .. " sets ClockTime")
		assert(type(look.atmosphere.Haze) == "number", id .. " sets Haze")
		for key in look.lighting do
			assert(has(cfg.LookKeys.lighting, key), id .. " lighting key " .. key .. " is in LookKeys")
		end
		for key in look.atmosphere do
			assert(has(cfg.LookKeys.atmosphere, key), id .. " atmosphere key " .. key .. " is in LookKeys")
		end
		assert(has(cfg.Ambiences, def.ambience), id .. " ambience " .. tostring(def.ambience) .. " is known")
	end
end

tests["Six worlds: every Sky World has three cloud types, one per weather"] = function()
	for _, id in skyIds() do
		local types = Worlds.cloudTypesIn(CloudTypes :: any, id)
		assert(#types == 3, id .. " has " .. #types .. " cloud types, wants 3")
		local seen = {}
		for _, t in types do
			local def = CloudTypes[t]
			assert(has({ "Sunny", "Rainy", "Windy" }, def.weather), def.id .. " brings a garden weather")
			assert(DataSchema.WORLD[def.id] == id, def.id .. " world in the save schema")
			assert(DataSchema.WEATHER[def.id] == def.weather, def.id .. " weather in the save schema")
			assert(has(DataSchema.CLOUD_TYPES, def.id), def.id .. " in DataSchema.CLOUD_TYPES")
			assert(not seen[def.weather], id .. "'s clouds bring different weathers")
			seen[def.weather] = true
		end
	end
end

tests["Six worlds: each world's third cloud pays between its own and the next world's"] = function()
	local order = skyIds()
	for i, id in order do
		local most, least = 0, math.huge
		for _, t in Worlds.cloudTypesIn(CloudTypes :: any, id) do
			most = math.max(most, CloudTypes[t].fluff)
		end
		local nextId = order[i + 1]
		if nextId then
			for _, t in Worlds.cloudTypesIn(CloudTypes :: any, nextId) do
				least = math.min(least, CloudTypes[t].fluff)
			end
			assert(most < least, id .. "'s best fluff stays under " .. nextId .. "'s easiest")
		end
	end
end

tests["Six worlds: every Sky World has a quest and critters"] = function()
	for _, id in skyIds() do
		local quest = false
		for _, def in ActivityConfig.Quests.Pool do
			if def.world == id then
				quest = true
				assert(
					def.cloudType == nil or CloudTypes[def.cloudType].world == id,
					def.id .. " asks for this world's cloud"
				)
			end
		end
		assert(quest, id .. " has a world quest")
		assert(#Critters.inWorld(CritterConfig :: any, id) >= 6, id .. " has critters")
	end
	assert(#Critters.inWorld(CritterConfig :: any, cfg.Hub) == 6, "the Meadow keeps six critters")
end

tests["Six worlds: worlds and the hub stay further apart than the streaming radius"] = function()
	local between, fromHub = Worlds.gaps(cfg)
	assert(
		between > cfg.StreamingRadius,
		string.format("neighbour gap %.0f vs radius %d", between, cfg.StreamingRadius)
	)
	assert(
		fromHub > cfg.StreamingRadius,
		string.format("hub gap %.0f vs radius %d", fromHub, cfg.StreamingRadius)
	)
	-- placed slots: every pair of placed worlds is at least a neighbour apart
	local ids = skyIds()
	for i = 1, #ids do
		local x1, z1 = Worlds.slotCenter(cfg, cfg.Worlds[ids[i]].slot)
		assert(math.abs(math.sqrt(x1 * x1 + z1 * z1) - cfg.Ring) < 0.01, ids[i] .. " sits on the ring")
		for j = i + 1, #ids do
			local x2, z2 = Worlds.slotCenter(cfg, cfg.Worlds[ids[j]].slot)
			local gap = math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) - 2 * cfg.Reach
			assert(gap >= between - 0.01, ids[i] .. " and " .. ids[j] .. " are far enough apart")
		end
	end
end

tests["Six worlds: the place streams at the configured radius"] = function()
	local project = serde.decode("json", fs.readFile("default.project.json"))
	local props = project.tree.Workspace["$properties"]
	assert(props.StreamingEnabled == true, "streaming on")
	assert(props.StreamingTargetRadius == cfg.StreamingRadius, "radius matches WorldConfig")
end

tests["Six worlds: slot 1 sits at 18 degrees and slots go round the ring"] = function()
	assert(Worlds.slotAngle(cfg, 1) == 18 and Worlds.slotAngle(cfg, 6) == 198, "angles")
	local x, z = Worlds.slotCenter(cfg, 6)
	assert(math.abs(x - math.cos(math.rad(198)) * 2000) < 0.01, "x")
	assert(math.abs(z - math.sin(math.rad(198)) * 2000) < 0.01, "z")
end

tests["Six worlds: a fall is caught at every world, whatever its distance from the hub"] = function()
	-- the height check reads Y only, so the FallReset plane's 2,048-stud size
	-- does not matter far from the hub (Codex review)
	local planeY = -40
	for _, id in skyIds() do
		local x, z = Worlds.slotCenter(cfg, cfg.Worlds[id].slot)
		assert(math.sqrt(x * x + z * z) + cfg.Reach > 1024, id .. " lies outside the plane, as expected")
		assert(FallCheck.isBelow(planeY + 1, planeY), id .. " a fallen player is caught")
		assert(not FallCheck.isBelow(cfg.GroundY, planeY), id .. " a player on the island is not")
	end
end

tests["Six worlds: roaming clouds take every island in turn"] = function()
	local spots = {
		{ x = 0, y = 52, z = 0, r = 110 },
		{ x = 190, y = 52, z = 0, r = 38 },
		{ x = 0, y = 52, z = 195, r = 36 },
		{ x = -150, y = 82, z = 0, r = 35 },
	}
	local hits = { 0, 0, 0, 0 }
	for i = 1, 5 do
		local x, z, y = Worlds.roamPoint(spots, i, 0.9, i * 1.3)
		local found = false
		for s, spot in spots do
			if math.sqrt((x - spot.x) ^ 2 + (z - spot.z) ^ 2) <= spot.r * 0.9 + 1e-6 and y == spot.y then
				hits[s] += 1
				found = true
				break
			end
		end
		assert(found, "cloud " .. i .. " is over an island")
	end
	for s, n in hits do
		assert(n >= 1, "island " .. s .. " gets a cloud")
	end
	-- the hub's single spot behaves as before
	local x, z, y = Worlds.roamPoint({ { x = 0, y = 50, z = 0, r = 70 } }, 3, 0.5, 0)
	assert(math.abs(x - 35) < 1e-6 and math.abs(z) < 1e-6 and y == 50, "hub spot")
end

tests["Six worlds: a bounce is capped and junk heights do nothing"] = function()
	local g, cap = 196.2, cfg.BounceMaxHeight
	local v = Worlds.bounceSpeed(30, g, cap)
	assert(math.abs(v - math.sqrt(2 * g * 30)) < 1e-6, "30 studs")
	assert(Worlds.bounceSpeed(500, g, cap) == math.sqrt(2 * g * cap), "capped")
	assert(Worlds.bounceSpeed(-5, g, cap) == 0, "negative")
	assert(Worlds.bounceSpeed(0 / 0, g, cap) == 0, "NaN")
	assert(Worlds.bounceSpeed("high", g, cap) == 0, "junk")
	-- the cap keeps a bounce below the reach, so nobody is thrown off a world
	assert(cap < cfg.Reach / 4, "cap is small")
end

tests["Six worlds: every finished island pays, the Meadow too"] = function()
	local ccfg = CritterConfig :: any
	local data = { critters = {} }
	local ids = Critters.inWorld(ccfg, cfg.Hub)
	local total = 0
	for i, id in ids do
		local ok, _, reward, done = Critters.find(ccfg, data, id)
		assert(ok, id)
		total += reward
		assert(done == (i == #ids), "the last Meadow critter finishes the island")
	end
	assert(total == #ids * ccfg.FirstFindReward + ccfg.IslandReward, "Meadow pays its island bonus")
	-- the whole hunt, from the config: every critter once plus every world's bonus
	local expected = #ccfg.List * ccfg.FirstFindReward + #cfg.Order * ccfg.IslandReward
	local all = { critters = {} }
	local paid = 0
	for _, def in ccfg.List do
		local _, _, reward = Critters.find(ccfg, all, def.id)
		paid += reward
	end
	assert(paid == expected, string.format("hunt pays %d, expected %d", paid, expected))
end

return tests

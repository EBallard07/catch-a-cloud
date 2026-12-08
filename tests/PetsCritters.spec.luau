-- Gate tests for D25 slice B (PLAN.md section 20): cloud pets and the critter
-- hunt, and the save fields that hold them.
local Pets = require("../src/shared/Pets")
local Critters = require("../src/shared/Critters")
local CritterConfig = require("../src/shared/Config/CritterConfig")
local WorldConfig = require("../src/shared/Config/WorldConfig")
local DataSchema = require("../src/shared/DataSchema")

local ccfg = CritterConfig :: any
local tests = {}

local function withClouds(): any
	local data = DataSchema.template() :: any
	data.clouds["1"] = { type = "CottonCandy", caughtAt = 1, variant = "Golden" }
	data.clouds["2"] = { type = "Sunny", caughtAt = 2 }
	data.nextCloudUid = 3
	return data
end

tests["Pets: a pet must be a kind of cloud you own"] = function()
	local data = withClouds()
	assert(Pets.choose(data, "CottonCandy:Golden"), "owned kind")
	assert(data.pet == "CottonCandy:Golden", "saved")
	local ok, why = Pets.choose(data, "StarPuff:Rainbow")
	assert(not ok and why == "not_owned", "not owned: " .. tostring(why))
	assert(data.pet == "CottonCandy:Golden", "unchanged after a refusal")
	ok, why = Pets.choose(data, "Sunny")
	assert(not ok and why == "bad_kind", "no variant part")
	ok, why = Pets.choose(data, { "Sunny:Normal" })
	assert(not ok and why == "bad_kind", "not a string")
	assert(Pets.choose(data, "Sunny:Normal"), "a plain cloud counts as Normal")
	assert(Pets.choose(data, nil) and data.pet == nil, "put away")
end

tests["Pets: kinds counts each type and variant"] = function()
	local kinds = Pets.kinds(withClouds().clouds)
	assert(kinds["CottonCandy:Golden"] == 1 and kinds["Sunny:Normal"] == 1, "both kinds")
	local cloudType, variant = Pets.split("CottonCandy:Golden")
	assert(cloudType == "CottonCandy" and variant == "Golden", "split")
end

tests["Pets: only the nearest 8 within range are drawn"] = function()
	local seen = {}
	for i = 1, 20 do
		table.insert(seen, { id = i, distance = i * 10 })
	end
	local shown = Pets.pickShown(seen, 150, 8)
	assert(#shown == 8, "capped at 8")
	assert(shown[1] == 1 and shown[8] == 8, "nearest first")
	shown = Pets.pickShown(seen, 45, 8)
	assert(#shown == 4, "only within range")
end

tests["Pets: a pet the save no longer owns is cleared on load"] = function()
	local raw = withClouds()
	raw.pet = "MoonCloud:Rainbow"
	local data = assert(DataSchema.load(raw))
	assert(data.pet == nil, "cleared")
	raw = withClouds()
	raw.pet = "CottonCandy:Golden"
	data = assert(DataSchema.load(raw))
	assert(data.pet == "CottonCandy:Golden", "kept")
	assert(DataSchema.view(data).pet == "CottonCandy:Golden", "the view shows it")
	assert(DataSchema.view(data).cloudKinds["CottonCandy:Golden"] == 1, "the view lists pet choices")
end

tests["Pets: old saves load with no pet and an empty sticker page"] = function()
	local raw = DataSchema.template() :: any
	raw.critters = nil
	raw.pet = nil
	local data = assert(DataSchema.load(raw))
	assert(data.pet == nil and next(data.critters) == nil, "defaults")
end

tests["Critters: six in the Meadow, eight in each Sky World, ids unique, phone sized (D26)"] = function()
	local seen = {}
	for _, def in ccfg.List do
		assert(not seen[def.id], "unique id " .. def.id)
		seen[def.id] = true
		assert(WorldConfig.Worlds[def.world], def.id .. " hides on a real island")
		assert(#def.id <= 32, def.id .. " fits the save")
	end
	for _, worldId in WorldConfig.Order do
		local want = if worldId == WorldConfig.Hub then 6 else 8
		local n = #Critters.inWorld(ccfg, worldId)
		assert(n == want, worldId .. " has " .. n .. ", wants " .. want)
	end
	assert(ccfg.MaxParts <= 15, "phone budget")
end

tests["Critters: each pays once, and the last on an island pays the island bonus"] = function()
	local data = DataSchema.template() :: any
	local ids = Critters.inWorld(ccfg, "CandySky")
	local total = 0
	for i, id in ids do
		local ok, why, reward, islandDone = Critters.find(ccfg, data, id)
		assert(ok, "found " .. id .. " " .. tostring(why))
		assert(islandDone == (i == #ids), "island done only on the last")
		total += reward
	end
	assert(total == #ids * ccfg.FirstFindReward + ccfg.IslandReward, "every find plus the island")
	local ok, why, reward = Critters.find(ccfg, data, ids[1])
	assert(not ok and why == "already" and reward == 0, "never pays twice")
	ok, why = Critters.find(ccfg, data, "Dragon")
	assert(not ok and why == "unknown", "unknown critter")
end

tests["Critters: unknown ids are cleaned and bad data is refused"] = function()
	local cleaned = Critters.clean(ccfg, { Bunny = true, Dragon = true, Owl = "yes" })
	assert(cleaned.Bunny and not cleaned.Dragon and not cleaned.Owl, "kept only known, true")
	local raw = DataSchema.template() :: any
	raw.critters = { Bunny = 1 }
	local data, why = DataSchema.load(raw)
	assert(data == nil and why == "bad_critters", "refused: " .. tostring(why))
	-- a junk pet is not worth losing a save over: repair drops it
	raw = DataSchema.template() :: any
	raw.pet = 7
	data = assert(DataSchema.load(raw))
	assert(data.pet == nil, "junk pet dropped")
end

return tests

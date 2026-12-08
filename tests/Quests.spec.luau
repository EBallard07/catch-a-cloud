-- Gate tests for D24 Sky Quests (PLAN.md section 19): rolling, progress,
-- one-time rewards, cleaning saved quests, and the save fields that hold them.
local Quests = require("../src/shared/Quests")
local ActivityConfig = require("../src/shared/Config/ActivityConfig")
local DataSchema = require("../src/shared/DataSchema")

local cfg = ActivityConfig.Quests :: any

local function rolls(list: { number }): () -> number
	local i = 0
	return function()
		i += 1
		return list[((i - 1) % #list) + 1]
	end
end

local tests = {}

tests["Quests: fill gives three different quests"] = function()
	for _, r in { 0, 0.5, 0.99 } do
		local active = {}
		Quests.fill(cfg, active, rolls({ r }))
		assert(#active == cfg.ActiveCount, "expected " .. cfg.ActiveCount .. ", got " .. #active)
		local seen = {}
		for _, entry in active do
			assert(not seen[entry.id], "repeated quest " .. entry.id)
			assert(Quests.def(cfg, entry.id), "unknown quest " .. entry.id)
			assert(entry.progress == 0, "new quest has progress")
			seen[entry.id] = true
		end
	end
end

tests["Quests: the quest just finished is not rolled again"] = function()
	for _, r in { 0, 0.2, 0.4, 0.6, 0.8, 0.99 } do
		local active = { { id = "harvest", progress = 0 }, { id = "plant", progress = 1 } }
		Quests.fill(cfg, active, rolls({ r }), "catchAny")
		assert(active[3].id ~= "catchAny", "re-rolled the finished quest")
	end
end

tests["Quests: only matching events move a quest"] = function()
	local rainy = assert(Quests.def(cfg, "catchRainy"))
	assert(Quests.matches(rainy, "catch", { cloudType = "Rainy" }), "rainy catch")
	assert(not Quests.matches(rainy, "catch", { cloudType = "Sunny" }), "sunny counted for rainy")
	assert(not Quests.matches(rainy, "harvest", nil), "harvest counted for a catch quest")
	local golden = assert(Quests.def(cfg, "catchGolden"))
	assert(Quests.matches(golden, "catch", { cloudType = "Windy", variant = "Golden" }), "golden")
	assert(not Quests.matches(golden, "catch", { cloudType = "Windy" }), "normal counted for golden")
	local any = assert(Quests.def(cfg, "catchAny"))
	assert(Quests.matches(any, "catch", { cloudType = "Sunny", variant = "Rainbow" }), "any catch")
end

tests["Quests: a finished quest pays once and leaves the list"] = function()
	local goal = assert(Quests.def(cfg, "catchAny")).goal
	local active = { { id = "catchAny", progress = goal - 1 }, { id = "harvest", progress = 0 } }
	local done = Quests.apply(cfg, active, "catch", { cloudType = "Sunny" }, 1)
	assert(#done == 1 and done[1].id == "catchAny", "not finished")
	assert(done[1].reward == assert(Quests.def(cfg, "catchAny")).reward, "wrong reward")
	assert(#active == 1 and active[1].id == "harvest", "finished quest still listed")
	done = Quests.apply(cfg, active, "catch", { cloudType = "Sunny" }, 1)
	assert(#done == 0, "paid twice")
	assert(#Quests.apply(cfg, active, "harvest", nil, 0) == 0 and active[1].progress == 0, "zero moved")
end

tests["Quests: clean drops unknown and repeated quests and clamps progress"] = function()
	local goal = assert(Quests.def(cfg, "drops")).goal
	local out = Quests.clean(cfg, {
		{ id = "removedQuest", progress = 3 },
		{ id = "drops", progress = 999 },
		{ id = "drops", progress = 1 },
		{ id = "plant", progress = -4 },
		"junk",
	})
	assert(#out == 2, "expected 2, got " .. #out)
	assert(out[1].id == "drops" and out[1].progress == goal - 1, "progress not clamped")
	assert(out[2].id == "plant" and out[2].progress == 0, "negative progress kept")
end

tests["Quests: text shows the goal"] = function()
	assert(Quests.describe(assert(Quests.def(cfg, "catchAny"))) == "Catch 6 clouds", "text")
end

tests["DataSchema: old saves gain empty quests"] = function()
	local raw = DataSchema.template()
	raw.quests = nil
	raw.questsDone = nil
	local data = assert(DataSchema.load(raw))
	assert(type(data.quests) == "table" and #data.quests == 0, "quests not added")
	assert(data.questsDone == 0, "questsDone not added")
	assert(DataSchema.view(data).quests ~= data.quests, "view shares the quests table")
end

tests["DataSchema: rejects broken quest data"] = function()
	local raw = DataSchema.template()
	raw.quests = "lots"
	assert(DataSchema.load(raw) == nil, "text quests accepted")
	raw = DataSchema.template()
	raw.quests = { { id = 5, progress = 0 } }
	assert(DataSchema.load(raw) == nil, "number id accepted")
	raw = DataSchema.template()
	raw.quests = { { id = "plant", progress = 2.7 } }
	local data = assert(DataSchema.load(raw))
	assert(data.quests[1].progress == 2, "progress not repaired")
end

return tests

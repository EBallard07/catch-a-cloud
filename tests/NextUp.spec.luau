-- 2026-12-16, Emile: "It's hard to see where the next islands are and what the
-- next upgrade for islands is". The HUD's two "what's next" lines.
local NextUp = require("../src/shared/NextUp")
local IslandConfig = require("../src/shared/Config/IslandConfig")
local WorldConfig = require("../src/shared/Config/WorldConfig")

local tests = {}

local function view(level: number, extra: { [string]: any }?): any
	local v: any = { island = { level = level }, catchTotal = 0, currency = 0, fluff = 0, worlds = {} }
	for k, x in extra or {} do
		v[k] = x
	end
	return v
end

tests["NextUp: the island line names the next level's building and the need furthest from done"] = function()
	local step = NextUp.island(IslandConfig, view(2, { catchTotal = 20, currency = 9000, fluff = 20 }))
	assert(step and step.level == 3 and not step.ready, "level 3 not ready")
	assert(step.building and step.building.name == "Lookout Telescope", "level 3 builds the telescope")
	-- 20/25 catches (80%) is further along than 9K/10K Sunbeams (90%)
	assert(step.need == "20/25 catches", "worst need shown: " .. step.need)
	local text = NextUp.islandText(step)
	assert(string.find(text, "Lookout Telescope", 1, true) and string.find(text, "20/25", 1, true), text)
end

tests["NextUp: the island line says ready, and fully grown at the top"] = function()
	local step = NextUp.island(IslandConfig, view(1, { catchTotal = 3, currency = 40 }))
	assert(step and step.ready and step.need == "", "level 2 ready")
	assert(string.find(NextUp.islandText(step), "Ready to grow", 1, true))
	assert(NextUp.island(IslandConfig, view(IslandConfig.MaxLevel)) == nil, "max level has no next")
	assert(string.find(NextUp.islandText(nil), "fully grown", 1, true))
	assert(NextUp.island(IslandConfig, {}) == nil, "no island yet")
end

tests["NextUp: the world line is the first shut world, with its goals"] = function()
	local goals = { CandySky = { { have = 15, n = 15 }, { have = 1, n = 2 }, { have = 2, n = 5 } } }
	local step = NextUp.world(WorldConfig, view(1, { worldGoals = goals }))
	assert(step and step.id == "CandySky" and step.done == 1 and step.total == 3 and not step.ready)
	assert(NextUp.worldText(step) == "🌈 Next island: Candy Sky · 1/3 goals", NextUp.worldText(step))
	-- Candy Sky open: Starry Night is next
	local after = NextUp.world(WorldConfig, view(3, { worlds = { CandySky = true }, worldGoals = {} }))
	assert(after and after.id == "StarryNight" and after.total == 0 and not after.ready)
	-- every world open
	local all = {}
	for _, id in WorldConfig.Order do
		all[id] = true
	end
	assert(NextUp.world(WorldConfig, view(10, { worlds = all })) == nil)
	assert(string.find(NextUp.worldText(nil), "Every island", 1, true))
	local ready = NextUp.world(WorldConfig, view(2, { worldGoals = { CandySky = { { have = 3, n = 3 } } } }))
	assert(ready and ready.ready, "all goals done reads as ready")
end

return tests

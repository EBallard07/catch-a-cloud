--!strict
-- Launch plan L6: a rough first-hours simulation of one active player, to see
-- when each island level, Sky World and net tier lands with today's prices.
-- Run: lune run tools/economy-sim [secondsPerCatch]
-- Assumptions (rough on purpose): the player catches one cloud every
-- `secondsPerCatch` in the newest open world, keeps the best clouds in pens,
-- collects as they go, gets the expected rarity mix for their net's luck,
-- and meets critter, book and obby goals by the time the other goals are met.
local process = require("@lune/process")
local PenConfig = require("../src/shared/Config/PenConfig")
local IslandConfig = require("../src/shared/Config/IslandConfig")
local UpgradeConfig = require("../src/shared/Config/UpgradeConfig")
local RarityConfig = require("../src/shared/Config/RarityConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local WorldConfig = require("../src/shared/Config/WorldConfig")
local ActivityConfig = require("../src/shared/Config/ActivityConfig")

local per = tonumber(process.args[1]) or 20
local size = tonumber(process.args[2]) or 1 -- D52 expected size multiplier per catch
local free = process.args[3] == "free" -- levels cost no Sunbeams: shows what each gap earns
local cfg: any = RarityConfig

local function expected(luck: number): (number, number)
	local total, inc, fl = 0, 0, 0
	for _, id in cfg.Order do
		local t = cfg.Tiers[id]
		local w = if id == "Common" then t.weight else t.weight * luck
		total += w
		inc += w * t.income
		fl += w * t.fluff
	end
	return inc / total, fl / total
end

local typesByWorld: { [string]: { any } } = {}
for _, def in CloudTypes :: any do
	if type(def) == "table" and def.world then
		typesByWorld[def.world] = typesByWorld[def.world] or {}
		table.insert(typesByWorld[def.world], def)
	end
end

local worldOrder = { "Meadow", "CandySky", "StarryNight", "RainbowFalls", "SnowglobeHills", "BubbleBay" }
local worldDefs: { [string]: any } = (WorldConfig :: any).Worlds

local t, sun, fluff, catches, level, net = 0, 0, 0, 0, 1, 0
local open = 1
local worldCatches: { [string]: number } = {}
local pens: { number } = {}
local events = {}
local function log(s: string)
	table.insert(events, string.format("%6.1f min  %-48s left: %7.0f sun %5.0f fluff", t / 60, s, sun, fluff))
end
local function penRate(): number
	local n = PenConfig.PensByLevel[level]
	table.sort(pens, function(a, b)
		return a > b
	end)
	local r = 0
	for i = 1, math.min(n, #pens) do
		r += pens[i]
	end
	return r
end
local function goalsMet(id: string): boolean
	local w = worldDefs[id]
	if not w or not w.goals then
		return false
	end
	for _, g in w.goals do
		if g.kind == "catches" and catches < g.n then
			return false
		elseif g.kind == "worldCatches" and (worldCatches[g.world] or 0) < g.n then
			return false
		elseif g.kind == "level" and level < g.n then
			return false
		end
	end
	return true
end

local quest = 0
while t < 4 * 3600 and level < IslandConfig.MaxLevel or (t < 4 * 3600 and open < #worldOrder) do
	t += per
	sun += penRate() * per
	-- a catch
	local world = worldOrder[open]
	local luck = (net > 0 and UpgradeConfig.net.tiers[net].luck) or 1
	local inc, fl = expected(luck)
	local kinds = typesByWorld[world]
	local def = kinds[(catches % #kinds) + 1]
	catches += 1
	worldCatches[world] = (worldCatches[world] or 0) + 1
	fluff += def.fluff * fl
	table.insert(pens, PenConfig.BaseRate[world] * inc * size)
	quest += 1
	if quest >= 6 then
		quest = 0
		sun += math.max(30, penRate() * ActivityConfig.Quests.PenMinutes * 60)
	end
	-- buy the next level when ready
	local nxt = IslandConfig.Levels[level + 1]
	local price = if free then 0 else nxt and nxt.sunbeams or 0
	if nxt and sun >= price and fluff >= nxt.fluff and catches >= nxt.catches then
		log(string.format("island level %d (%d Sunbeams), income %.0f/s", level + 1, nxt.sunbeams, penRate()))
		sun -= price
		fluff -= nxt.fluff
		level += 1
	end
	local tier = UpgradeConfig.net.tiers[net + 1]
	local next2 = IslandConfig.Levels[level + 1]
	if
		tier
		and sun >= tier.sunbeams
		and fluff >= tier.fluff
		and (not next2 or tier.sunbeams <= next2.sunbeams * 0.5)
	then
		sun -= tier.sunbeams
		fluff -= tier.fluff
		net += 1
		log(string.format("net tier %d (%d Sunbeams)", net, tier.sunbeams))
	end
	if open < #worldOrder and goalsMet(worldOrder[open + 1]) then
		open += 1
		log("opens " .. worldOrder[open])
	end
end
print(string.format("one catch every %d s, %d catches", per, catches))
print(table.concat(events, "\n"))

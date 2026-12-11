--!strict
-- Sky Quests (D24, PLAN.md section 19). Three quests per player at all times.
-- Progress, completion, the Sunbeam reward and the replacement quest all
-- happen in one DataService.update, so a quest can never pay twice.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Quests = require(Shared:WaitForChild("Quests"))
local Pens = require(Shared:WaitForChild("Pens"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local Economy = require(Shared:WaitForChild("Economy"))
local Intro = require(Shared:WaitForChild("Intro"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Worlds = require(Shared:WaitForChild("Worlds"))
local ActivityConfig = require(Shared.Config:WaitForChild("ActivityConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local BoostService = require(script.Parent:WaitForChild("BoostService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local QuestService = {}

local cfg = ActivityConfig.Quests :: any
local rng = Random.new()
local function roll(): number
	return rng:NextNumber()
end

-- D25: a world quest only once that Sky World is open in this save
local function eligibleFor(data: any): Quests.Eligible
	return function(def)
		return def.world == nil or Worlds.isOpen(WorldConfig :: any, data, def.world)
	end
end

-- Something happened that quests may count: "catch" (info has cloudType and
-- variant), "collect" (Sunbeams from pens), "pen" or "drop". Callers leave starter clouds out.
function QuestService.record(player: Player, event: string, info: Quests.Info?, amount: number?)
	if not DataService.isLoaded(player) then
		return
	end
	-- Sky Quests start once the guided opening is done (D27 S4b)
	local current = DataService.read(player)
	if current and not Intro.isDone(current.intro) then
		return
	end
	local finished: { Quests.Done } = {}
	local ok = DataService.update(player, function(data)
		local done = Quests.apply(cfg, data.quests, event, info, amount or 1)
		local penRate = Pens.totalRate(DataSchema.penCtx(), data)
		for _, quest in done do
			-- D7: the 2x Sunbeams pass doubles quest rewards
			local reward = BoostService.sunbeams(player, Quests.payout(cfg, quest.reward, penRate))
			local balance = Economy.addToBalance(data.currency, reward, EconomyConfig.MaxBalance)
			local paid = 0
			if balance ~= nil then
				data.currency = balance
				paid = reward
			end
			data.questsDone += 1
			Quests.fill(cfg, data.quests, roll, quest.id, eligibleFor(data))
			table.insert(finished, { id = quest.id, reward = paid })
		end
	end)
	if not ok or #finished == 0 then
		return
	end
	local remote = Remotes.get("QuestDone") :: RemoteEvent
	local data = DataService.read(player)
	for _, quest in finished do
		remote:FireClient(player, quest.id, quest.reward)
		if data then
			Telemetry.economy(
				player,
				"Source",
				"Sunbeams",
				quest.reward,
				data.currency,
				"Gameplay",
				"Quest_" .. quest.id
			)
		end
	end
end

function QuestService.start()
	Remotes.get("QuestDone") -- create it before clients look for it
	-- every loaded save gets a clean list of three quests (unknown ids replaced)
	local function prepare(player: Player)
		DataService.update(player, function(data)
			local eligible = eligibleFor(data)
			local active = Quests.clean(cfg, data.quests, eligible)
			Quests.fill(cfg, active, roll, nil, eligible)
			data.quests = active
		end)
	end
	DataService.onLoaded(prepare)
	for _, player in Players:GetPlayers() do
		if DataService.isLoaded(player) then
			prepare(player) -- loaded before this service started
		end
	end
end

return QuestService

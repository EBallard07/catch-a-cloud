--!strict
-- The guided opening (D27 S4b, PLAN.md section 22). A new player gets a few
-- steps (catch, put it in a pen, catch two more, collect), each paying a few Sunbeams;
-- Sky Quests wait until the intro is done. Pure rules in Intro.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local Intro = require(Shared:WaitForChild("Intro"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local IntroService = {}

-- True while this player is still in the guided opening.
function IntroService.active(player: Player): boolean
	local data = DataService.read(player)
	return data ~= nil and not Intro.isDone(data.intro)
end

-- Something happened that an intro step may count: "catch", "pen", "collect" or "island".
function IntroService.record(player: Player, event: string, amount: number?)
	if not IntroService.active(player) then
		return
	end
	local paid, finished = 0, nil :: Intro.Step?
	DataService.update(player, function(data)
		local reward, step = Intro.record(data.intro, event, amount or 1)
		if step then
			-- an island grown early already counts for the last step (D27 S5)
			local more, skipped = Intro.skipDone(data.intro, function(s)
				return s.id == "island" and data.island.level >= 2
			end)
			reward += more
			step = skipped or step
		end
		finished = step
		if reward > 0 then
			local balance = Economy.addToBalance(data.currency, reward, EconomyConfig.MaxBalance)
			if balance ~= nil then
				data.currency = balance
				paid = reward
			end
		end
	end)
	local step = finished
	if not step then
		return
	end
	local data = DataService.read(player)
	local nextStep = data and Intro.current(data.intro)
	local remote = Remotes.get("IntroStep") :: RemoteEvent
	remote:FireClient(player, step.id, paid, if nextStep then nextStep.text else nil)
	if data and paid > 0 then
		Telemetry.economy(
			player,
			"Source",
			"Sunbeams",
			paid,
			data.currency,
			"Onboarding",
			"Intro_" .. step.id
		)
	end
end

return IntroService

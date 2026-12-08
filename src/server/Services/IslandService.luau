--!strict
-- The game's goal (D27 S5, PLAN.md section 22): grow the best sky island.
-- Growing a level costs Sunbeams and fluff and needs catches (Island.luau);
-- each level builds more land outward from the home island (IslandBuilder)
-- and opens more decor slots. The island sign shows the level and the Island
-- Score.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Island = require(Shared:WaitForChild("Island"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local DecorConfig = require(Shared.Config:WaitForChild("DecorConfig"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local IntroService = require(script.Parent:WaitForChild("IntroService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local IslandBuilder = require(script.Parent.Parent:WaitForChild("IslandBuilder"))

local IslandService = {}

local limiter = RateLimiter.new(2, 4)
local cfg = IslandConfig :: any
local decor = DecorConfig :: any

type Result = { ok: boolean, reason: string?, level: number? }

-- Redraws the player's island sign: their name, level and Island Score.
function IslandService.refreshSign(player: Player)
	local home = WorldService.getHome(player)
	local data = DataService.read(player)
	if home and home.sign and data then
		home.sign.Text = string.format(
			"%s's island\nLevel %d · %d points",
			player.DisplayName,
			data.island.level,
			Island.score(data, cfg, decor)
		)
	end
	if data then
		player:SetAttribute("IslandLevel", data.island.level)
		player:SetAttribute("IslandScore", Island.score(data, cfg, decor))
	end
end

-- Rebuilds the grown land on the player's home island from their save.
function IslandService.build(player: Player)
	local home = WorldService.getHome(player)
	local data = DataService.read(player)
	if not home or not data then
		return
	end
	IslandBuilder.build(home.model, home.center, home.front, data.island.level, home.index)
	IslandService.refreshSign(player)
end

local function onGrowIsland(player: Player): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local grown, why = false, nil
	local written = DataService.update(player, function(data)
		grown, why = Island.levelUp(data, cfg)
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if not grown then
		return { ok = false, reason = why }
	end
	local data = DataService.read(player)
	local level = if data then data.island.level else nil
	IslandService.build(player)
	IntroService.record(player, "island", 1) -- the guided opening ends here (D27 S5)
	Telemetry.event(player, "IslandLevel_" .. tostring(level))
	return { ok = true, level = level }
end

function IslandService.start()
	local grow = Remotes.get("GrowIsland") :: RemoteFunction
	grow.OnServerInvoke = onGrowIsland
	DataService.onLoaded(function(player)
		IslandService.build(player)
	end)
	WorldService.onHomeAssigned(function(player)
		IslandService.build(player)
	end)
	for _, player in Players:GetPlayers() do
		IslandService.build(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
	-- the score also moves with Cloud Book entries and hearts, so the signs refresh now and then
	while true do
		task.wait(10)
		for _, player in Players:GetPlayers() do
			IslandService.refreshSign(player)
		end
	end
end

return IslandService

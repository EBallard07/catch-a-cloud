--!strict
-- Developer commands (D28a, PLAN.md section 23) for the lead developer: max
-- Sunbeams and fluff, teleport to any world, unlock everything, set the island
-- level, and start, stop or pause every timed event (storms, Golden and
-- Rainbow clouds, Puddle Hop rounds). Only players whose save unlocked them with the
-- secret developer code (typed in the Codes box; the code lives only in the
-- place's ServerStorage/DevCode, see DevTools.luau) may use them. Access is
-- worked out on the server when a save loads or the code is typed, and checked
-- again on every call; anyone else is refused without a hint. Every use is
-- printed and logged.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local DevTools = require(Shared:WaitForChild("DevTools"))
local GameEvents = require(Shared:WaitForChild("GameEvents"))
local Island = require(Shared:WaitForChild("Island"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local CollectableConfig = require(Shared.Config:WaitForChild("CollectableConfig"))
local DataConfig = require(Shared.Config:WaitForChild("DataConfig"))
local DecorConfig = require(Shared.Config:WaitForChild("DecorConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local CloudService = require(script.Parent:WaitForChild("CloudService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EventControl = require(script.Parent.Parent:WaitForChild("EventControl"))
local PlazaService = require(script.Parent:WaitForChild("PlazaService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local IslandService = require(script.Parent:WaitForChild("IslandService"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))
local StormService = require(script.Parent:WaitForChild("StormService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local DevService = {}

local developers: { [Player]: boolean } = {}
local limiter = RateLimiter.new(2, 4)

type Result = { ok: boolean, reason: string?, message: string? }

local warned = false

-- The place's secret code, or nil (then nobody has the tools).
local function devCode(): DevTools.DevCode?
	local module = ServerStorage:FindFirstChild("DevCode")
	if not (module and module:IsA("ModuleScript")) then
		return nil
	end
	local ok, raw = pcall(require, module)
	local cfg = if ok then DevTools.devCode(raw) else nil
	if not cfg and not warned then
		warned = true
		warn(
			"[DevService] ServerStorage/DevCode is broken: it needs a code of 8 or more letters and a version"
		)
	end
	return cfg
end

-- Works out access from the save and tells the client whether to show the panel.
local function refresh(player: Player)
	local data = DataService.read(player)
	local isDev = data ~= nil and DevTools.hasAccess(data, devCode())
	developers[player] = isDev
	-- the client only uses this to show the Dev panel; the server never trusts it
	player:SetAttribute("IsDeveloper", isDev)
end

-- Called by CodeService for every typed code before the normal code list.
-- Returns true when `typed` is the developer code (and saves the unlock).
function DevService.tryCode(player: Player, typed: any): boolean
	local cfg = devCode()
	if not (cfg and DevTools.isDevCode(cfg, typed)) then
		return false
	end
	local version = cfg.version
	local ok = DataService.update(player, function(data)
		data.devAccess = version
	end)
	if not ok then
		return false
	end
	refresh(player)
	print(string.format("[Dev] %s (%d) unlocked developer tools with the code", player.Name, player.UserId))
	Telemetry.event(player, "Dev_unlock_code")
	return true
end

function DevService.isDeveloper(player: Player): boolean
	return developers[player] == true
end

local commands: { [string]: (Player, any) -> Result } = {}

commands.money = function(player)
	local ok = DataService.update(player, function(data)
		DevTools.maxMoney(data, EconomyConfig.MaxBalance)
	end)
	return { ok = ok, message = "Sunbeams and fluff maxed" }
end

commands.unlock = function(player)
	local added = 0
	local ok = DataService.update(player, function(data)
		added = DevTools.unlockAll(data, {
			worlds = WorldConfig.Worlds,
			hub = WorldConfig.Hub,
			cloudTypes = CloudTypes,
			variants = VariantConfig.Order,
			decorItems = DecorConfig.Items,
			decorMaxOwned = DecorConfig.MaxOwned,
			collectionCap = DataConfig.CollectionCap,
			now = os.time(),
			addCloud = DataSchema.addCloud,
		})
		DevTools.unlockCollectables(data, (CollectableConfig :: any).Items)
	end)
	ShopService.apply(player)
	IslandService.buildClouds(player, true)
	IslandService.refreshSign(player)
	return { ok = ok, message = string.format("Everything unlocked (%d clouds added)", added) }
end

commands.travel = function(player, worldId)
	if type(worldId) ~= "string" or not WorldConfig.Worlds[worldId] then
		return { ok = false, reason = "no_world" }
	end
	if worldId ~= WorldConfig.Hub then
		DataService.update(player, function(data)
			data.worlds[worldId] = true
		end)
	end
	local ok, why = WorldService.travelTo(player, worldId)
	return { ok = ok, reason = why, message = "Off to " .. worldId }
end

commands.island = function(player, level)
	if type(level) ~= "number" or level ~= math.floor(level) then
		return { ok = false, reason = "bad_level" }
	end
	level = math.clamp(level, 1, IslandConfig.MaxLevel)
	local ok = DataService.update(player, function(data)
		data.island.level = level
		local slots = Island.slots(IslandConfig :: any, level)
		for key in data.island.decor do
			local n = tonumber(key)
			if not n or n > slots then
				data.island.decor[key] = nil -- the item stays owned
			end
		end
	end)
	IslandService.build(player)
	return { ok = ok, message = "Island set to level " .. level }
end

commands.storm = function()
	if not StormService.forceStart() then
		return { ok = false, reason = "a storm is already on" }
	end
	return { ok = true, message = "A storm starts now" }
end

-- Starts or stops one event now. Returns whether anything changed.
local function runEvent(player: Player, id: string, action: string): boolean
	if id == "Storm" then
		return if action == "start" then StormService.forceStart() else StormService.stopNow()
	elseif id == "Puddle" then
		return if action == "start" then PlazaService.startPuddle() else PlazaService.stopPuddle()
	elseif action == "start" then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local near = if root and root:IsA("BasePart") then root.Position else nil
		return CloudService.forceVariant(id, WorldService.worldOf(player), near) ~= nil
	else
		return CloudService.clearVariant(id) > 0
	end
end

-- Timed events (Emile, 2026-12-14: "a dev command that controls all in-game
-- events"). `arg` is { id = "Storm" | "Golden" | "Rainbow" | "Puddle" | "All",
-- action = "start" | "stop" | "on" | "off" }. "off" also ends what is running,
-- so "All off" gives a quiet server for testing.
commands.event = function(player, arg)
	local ids, action = GameEvents.parse(arg)
	if not ids then
		return { ok = false, reason = action }
	end
	local changed = 0
	for _, id in ids do
		if action == "on" or action == "off" then
			EventControl.setAuto(id, action == "on")
			if action == "off" and runEvent(player, id, "stop") then
				changed += 1
			end
		elseif runEvent(player, id, action) then
			changed += 1
		end
	end
	local name = GameEvents.label(arg.id)
	if action == "on" then
		return { ok = true, message = name .. ": schedule on" }
	elseif action == "off" then
		return { ok = true, message = name .. ": schedule off" }
	elseif changed == 0 then
		local why = if action == "start"
			then (if arg.id == "Golden" or arg.id == "Rainbow"
				then "no plain cloud in this world"
				else "already running")
			else "nothing running"
		return { ok = false, reason = why }
	end
	return { ok = true, message = name .. (if action == "start" then ": started" else ": stopped") }
end

local function onCommand(player: Player, name: any, arg: any): Result
	if not developers[player] then
		return { ok = false } -- no hint for anyone else
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local run = type(name) == "string" and commands[name] or nil
	if not run then
		return { ok = false, reason = "unknown" }
	end
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	local result = run(player, arg)
	print(
		string.format(
			"[Dev] %s (%d) ran %s %s: %s",
			player.Name,
			player.UserId,
			name,
			if type(arg) == "table" then tostring(arg.id) .. " " .. tostring(arg.action) else tostring(arg),
			tostring(result.ok)
		)
	)
	Telemetry.event(player, "Dev_" .. name)
	return result
end

function DevService.start()
	local remote = Remotes.get("DevCommand") :: RemoteFunction
	remote.OnServerInvoke = onCommand
	DataService.onLoaded(function(player)
		refresh(player)
	end)
	for _, player in Players:GetPlayers() do
		if DataService.isLoaded(player) then
			task.spawn(refresh, player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		developers[player] = nil
		limiter:forget(player)
	end)
end

return DevService

--!strict
-- D42 (Emile approved 2026-12-11): the massive Plaza's free things to do.
-- The obby (checkpoints, nets that catch a fall, the finish), Sunbeam Dash
-- (orbs counted by the server with a fair-speed check), Fluff Toss (the
-- server judges each toss from its own clock), Puddle Hop (a server-run round
-- every 10 minutes) and ten Easter eggs. Rewards are small fluff amounts,
-- capped per UTC day (PlazaPlay.grant), plus two earned looks. PlazaBuilder
-- built the stand-in shapes into World/PlazaZones.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Collectables = require(Shared:WaitForChild("Collectables"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local PlazaPlay = require(Shared:WaitForChild("PlazaPlay"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CollectableConfig = require(Shared.Config:WaitForChild("CollectableConfig"))
local DataConfig = require(Shared.Config:WaitForChild("DataConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local PlazaConfig = require(Shared.Config:WaitForChild("PlazaConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local EventControl = require(script.Parent.Parent:WaitForChild("EventControl"))

local PlazaService = {}

local cfg: any = PlazaConfig
local limiter = RateLimiter.new(6, 12)
local zones: Folder? = nil
local checkpoints: { [Player]: number } = {}
local cpParts: { [number]: BasePart } = {}
local runs: { [Player]: PlazaPlay.Run } = {}
local orbParts: { [number]: BasePart } = {}
local lastToss: { [Player]: number } = {}
local dashBest: { name: string, score: number }? = nil
-- W3 (Emile approved 2026-12-17): this server's best obby time, and when each
-- player's current run left the start pad. Never saved.
local obbyBest: { name: string, seconds: number }? = nil
local obbyStarted: { [Player]: number } = {}
local puddleRunning = false -- a round is on (calling players, or hopping)
local puddleStop = false -- a developer ended the round (2026-12-14)

type Result = { ok: boolean, reason: string?, fluff: number?, score: number?, hit: boolean?, best: any? }

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function feed(player: Player?, ...: any)
	local event = Remotes.get("PlazaFeed") :: RemoteEvent
	if player then
		event:FireClient(player, ...)
	else
		event:FireAllClients(...)
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function near(player: Player, part: BasePart?, range: number): boolean
	local root = rootOf(player)
	return root ~= nil and part ~= nil and (root.Position - part.Position).Magnitude <= range
end

-- Pays `amount` fluff under today's cap, in one save update. Returns what fit.
local function payFluff(player: Player, amount: number, source: string): number
	local paid = 0
	DataService.update(player, function(data)
		local got = PlazaPlay.grant(data.plaza, PlazaPlay.dayOf(os.time()), amount, cfg)
		local balance = math.min(EconomyConfig.MaxBalance, data.fluff + got)
		paid = balance - data.fluff
		data.fluff = balance
	end)
	if paid > 0 then
		local data = DataService.read(player)
		Telemetry.economy(player, "Source", "Fluff", paid, data and data.fluff or 0, "Gameplay", source)
	end
	return paid
end

local function giveItem(data: any, id: string): boolean
	local item = (CollectableConfig :: any).Items[id]
	if not item or (data.shop.owned[id] or 0) >= 1 then
		return false
	end
	return Collectables.grant(
		data,
		item,
		1,
		CollectableConfig,
		DataSchema.addCloud,
		os.time(),
		DataConfig.CollectionCap
	) > 0
end

local function setTitle(player: Player)
	local data = DataService.read(player)
	if data and PlazaPlay.eggCount(data.plaza) >= #cfg.Eggs then
		player:SetAttribute("PlazaTitle", cfg.EggsTitle)
	end
end

local function playerOf(hit: BasePart): Player?
	local model = hit:FindFirstAncestorOfClass("Model")
	return model and Players:GetPlayerFromCharacter(model)
end

---------------------------------------------------------------------- obby

-- W3: the zone sign over a start pad also shows this server's best.
local function setRecord(partName: string, title: string, line: string?)
	local part = zones and zones:FindFirstChild(partName, true)
	local board = part and part:FindFirstChild("ZoneLabel")
	local text = board and board:FindFirstChildOfClass("TextLabel")
	if text then
		text.Text = if line then title .. "\n" .. line else title
		if board:IsA("BillboardGui") then
			board.Size = UDim2.fromOffset(240, if line then 70 else 44)
		end
	end
end

local function toCheckpoint(player: Player)
	local cp = checkpoints[player] or 0
	local part = cpParts[cp]
	local character = player.Character
	if cp <= 0 or not part or not character then
		return
	end
	local target = CFrame.new(part.Position + Vector3.new(0, part.Size.Y / 2 + 3, 0))
	character:PivotTo(target)
	local event = Remotes.get("SentHome") :: RemoteEvent
	event:FireClient(player, target, true) -- the client moves and fades too
end

local function finishObby(player: Player)
	if (checkpoints[player] or 0) < cfg.Obby.checkpoints then
		return -- every checkpoint first, in order
	end
	checkpoints[player] = 0
	local started = obbyStarted[player]
	obbyStarted[player] = nil
	if started then
		local seconds = now() - started
		if PlazaPlay.betterObbyTime(obbyBest and obbyBest.seconds, seconds, cfg.Obby.minSeconds) then
			obbyBest = { name = player.DisplayName, seconds = seconds }
			setRecord(
				"ObbyStart",
				"Sky Obby",
				string.format("Best here: %.1f s, %s", seconds, player.DisplayName)
			)
			feed(nil, "obbyBest", player.DisplayName, seconds)
		end
	end
	local first, fluff, gotItem = false, 0, false
	DataService.update(player, function(data)
		first, fluff = PlazaPlay.finishObby(data.plaza, PlazaPlay.dayOf(os.time()), cfg)
		if first then
			gotItem = giveItem(data, cfg.Obby.firstClearItem)
		end
	end)
	local paid = if fluff > 0 then payFluff(player, fluff, "PlazaObby") else 0
	feed(player, "obby", first, paid, gotItem)
	Telemetry.event(player, if first then "ObbyFirstClear" else "ObbyClear")
end

local function wireObby(folder: Instance)
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			local cp = d:GetAttribute("Checkpoint")
			if type(cp) == "number" then
				cpParts[cp] = d
				d.Touched:Connect(function(hit)
					local player = playerOf(hit)
					if player then
						local before = checkpoints[player] or 0
						local after = PlazaPlay.reach(before, cp, cfg)
						if after ~= before then
							checkpoints[player] = after
							feed(player, "checkpoint", after)
						end
					end
				end)
			elseif d:GetAttribute("ObbyNet") then
				d.Touched:Connect(function(hit)
					local player = playerOf(hit)
					if player and (checkpoints[player] or 0) > 0 then
						toCheckpoint(player)
					end
				end)
			elseif d:GetAttribute("Finish") then
				d.Touched:Connect(function(hit)
					local player = playerOf(hit)
					if player then
						finishObby(player)
					end
				end)
			elseif d.Name == "ObbyStart" then
				d.Touched:Connect(function(hit)
					local player = playerOf(hit)
					if player then
						checkpoints[player] = 0 -- a fresh run
						obbyStarted[player] = now() -- the clock runs from the last touch of the start pad
					end
				end)
			end
		end
	end
end

---------------------------------------------------------------------- dash

local function endDash(player: Player): Result
	local run = runs[player]
	if not run then
		return { ok = false, reason = "no_run" }
	end
	runs[player] = nil
	local paid = payFluff(player, run.count * cfg.Dash.fluffPerOrb, "PlazaDash")
	if not dashBest or run.count > dashBest.score then
		dashBest = { name = player.DisplayName, score = run.count }
		feed(nil, "dashBest", dashBest.name, dashBest.score)
		setRecord(
			"DashStart",
			"Sunbeam Dash",
			string.format("Best here: %d orbs, %s", run.count, player.DisplayName)
		)
	end
	Telemetry.event(player, "DashRun")
	return { ok = true, score = run.count, fluff = paid, best = dashBest }
end

local function startDash(player: Player): Result
	local pad = zones and zones:FindFirstChild("DashStart", true)
	if not (pad and pad:IsA("BasePart") and near(player, pad, 14)) then
		return { ok = false, reason = "too_far" }
	end
	runs[player] = PlazaPlay.newRun(now())
	task.delay(cfg.Dash.seconds + cfg.Dash.grace, function()
		local run = runs[player]
		if run and now() - run.started >= cfg.Dash.seconds then
			local result = endDash(player)
			feed(player, "dashEnd", result.score, result.fluff)
		end
	end)
	return { ok = true, best = dashBest }
end

local function dashOrb(player: Player, id: any): Result
	local run = runs[player]
	local orb = orbParts[tonumber(id) or -1]
	if not run or not orb then
		return { ok = false, reason = "no_run" }
	end
	if not near(player, orb, 12) then
		return { ok = false, reason = "too_far" }
	end
	local counted = PlazaPlay.dashOrb(run, id, now(), cfg)
	return { ok = counted, score = run.count }
end

---------------------------------------------------------------------- toss

local function toss(player: Player): Result
	local stand = zones and zones:FindFirstChild("TossStand", true)
	if not (stand and stand:IsA("BasePart") and near(player, stand, 10)) then
		return { ok = false, reason = "too_far" }
	end
	local t = now()
	if t - (lastToss[player] or -math.huge) < cfg.Toss.cooldown then
		return { ok = false, reason = "cooldown" }
	end
	lastToss[player] = t
	if not PlazaPlay.tossHits(t, cfg) then
		return { ok = true, hit = false }
	end
	local paid = payFluff(player, cfg.Toss.fluffPerHit, "PlazaToss")
	return { ok = true, hit = true, fluff = paid }
end

---------------------------------------------------------------------- puddle hop

local function puddleRound()
	local folder = zones and zones:FindFirstChild("Puddle")
	local centre = folder and folder:FindFirstChild("PuddleCentre")
	if not (folder and centre and centre:IsA("BasePart")) then
		return
	end
	local p = cfg.Puddle
	local half = (centre:GetAttribute("Half") :: number?) or 21
	local function onArena(player: Player): boolean
		local root = rootOf(player)
		if not root then
			return false
		end
		local d = root.Position - centre.Position
		return PlazaPlay.onPuddle(d.X, d.Y, d.Z, half)
	end
	-- W3: only players near the plaza hear the call (rounds now start on demand)
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and (root.Position - centre.Position).Magnitude <= p.callReach then
			feed(player, "puddleCall", p.joinSeconds)
		end
	end
	task.wait(p.joinSeconds)
	if puddleStop then
		return
	end
	local inRound: { Player } = {}
	for _, player in Players:GetPlayers() do
		if onArena(player) then
			table.insert(inRound, player)
		end
	end
	if #inRound < p.minPlayers then
		for _, player in inRound do
			feed(player, "puddleNoGame", p.minPlayers)
		end
		return
	end
	local soloRound = PlazaPlay.puddleSolo(#inRound)
	for _, player in inRound do
		feed(player, "puddleStart", soloRound, p.soloSeconds)
	end
	local tiles = {}
	for _, d in folder:GetChildren() do
		if d:IsA("BasePart") and d.Name == "PuddleTile" then
			table.insert(tiles, d)
		end
	end
	local rng = Random.new()
	local started = os.clock()
	local solo = PlazaPlay.puddleSolo(#inRound)
	local winners = if solo then 1 else PlazaPlay.puddleWinners(#inRound, p.winners)
	local limit = if solo then p.soloSeconds else p.maxSeconds
	local function going(): boolean
		if solo then
			return #inRound == 1 and os.clock() - started < limit
		end
		return #inRound > winners and os.clock() - started < limit
	end
	while going() and #tiles > 0 and not puddleStop do
		task.wait(if solo then p.soloPopEvery else p.popEvery)
		local tile = table.remove(tiles, rng:NextInteger(1, #tiles))
		tile.Transparency = 0.8
		tile.CanCollide = false
		for i = #inRound, 1, -1 do
			local player = inRound[i]
			if player.Parent == nil or not onArena(player) then
				table.remove(inRound, i)
				if player.Parent then
					feed(player, "puddleOut")
				end
			end
		end
	end
	-- a round a developer stopped pays nobody
	for _, player in if puddleStop then {} else inRound do
		local paid = payFluff(player, if solo then p.soloFluff else p.fluff, "PlazaPuddle")
		feed(player, "puddleWin", paid)
		Telemetry.event(player, "PuddleWin")
	end
	task.wait(2)
	for _, d in folder:GetChildren() do
		if d:IsA("BasePart") and d.Name == "PuddleTile" then
			d.Transparency = 0
			d.CanCollide = true
		end
	end
end

---------------------------------------------------------------------- eggs

local function findEgg(player: Player, id: string)
	if not DataService.isLoaded(player) then
		return
	end
	local found, allDone, gotItem = false, false, false
	DataService.update(player, function(data)
		found, allDone = PlazaPlay.findEgg(data.plaza, id, cfg)
		if allDone then
			gotItem = giveItem(data, cfg.EggsItem)
		end
	end)
	if not found then
		feed(player, "eggAgain", id)
		return
	end
	local data = DataService.read(player)
	feed(player, "egg", id, data and PlazaPlay.eggCount(data.plaza) or 0, #cfg.Eggs, allDone, gotItem)
	Telemetry.event(player, "Egg_" .. id)
	if allDone then
		setTitle(player)
	end
end

local function wireEggs(folder: Instance)
	local eggs = folder:FindFirstChild("Eggs")
	if not eggs then
		return
	end
	for _, prop in eggs:GetChildren() do
		local prompt = prop:FindFirstChild("EggPrompt")
		local id = prop:GetAttribute("EggId")
		if prompt and prompt:IsA("ProximityPrompt") and type(id) == "string" then
			prompt.Triggered:Connect(function(player)
				findEgg(player, id)
			end)
		end
	end
end

-- The Rainbow egg: four players on the Dance Stage together, for 3 seconds.
local function watchStage()
	local streak, cooldownUntil = 0, 0
	while true do
		task.wait(1)
		local stage = CollectionService:GetTagged("DanceStage")[1]
		if stage and stage:IsA("BasePart") and os.clock() >= cooldownUntil then
			local radius = (stage:GetAttribute("Radius") :: number?) or 12
			local on = {}
			for _, player in Players:GetPlayers() do
				local root = rootOf(player)
				if root then
					local d = (root.Position - stage.Position) * Vector3.new(1, 0, 1)
					if d.Magnitude <= radius and math.abs(root.Position.Y - stage.Position.Y) < 10 then
						table.insert(on, player)
					end
				end
			end
			streak = if #on >= cfg.RainbowDancers then streak + 1 else 0
			if streak >= 3 then
				streak = 0
				cooldownUntil = os.clock() + 60
				feed(nil, "rainbow", stage.Position)
				for _, player in on do
					findEgg(player, "Rainbow")
				end
			end
		end
	end
end

----------------------------------------------------------------------

local function onAct(player: Player, action: any, arg: any): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	if action == "dashStart" then
		return startDash(player)
	elseif action == "dashOrb" then
		return dashOrb(player, arg)
	elseif action == "dashEnd" then
		return endDash(player)
	elseif action == "toss" then
		return toss(player)
	end
	return { ok = false, reason = "bad_action" }
end

-- One puddle round at a time, whoever starts it.
local function runPuddle(): boolean
	if puddleRunning then
		return false
	end
	puddleRunning, puddleStop = true, false
	local ok, err = pcall(puddleRound)
	if not ok then
		warn("[PlazaService] puddle round: " .. tostring(err))
	end
	task.wait(cfg.Puddle.restSeconds) -- the arena rests before the next call
	puddleRunning, puddleStop = false, false
	return true
end

-- Developer commands (2026-12-14): start a puddle round now, or end the one
-- that is on. False when there is nothing to do.
function PlazaService.startPuddle(): boolean
	if puddleRunning then
		return false
	end
	task.spawn(runPuddle)
	return true
end

function PlazaService.stopPuddle(): boolean
	if not puddleRunning or puddleStop then
		return false
	end
	puddleStop = true
	return true
end

function PlazaService.start()
	(Remotes.get("PlazaAct") :: RemoteFunction).OnServerInvoke = onAct
	local world = Workspace:WaitForChild("World", 30)
	local folder = world and world:WaitForChild("PlazaZones", 30)
	if not folder then
		warn("[PlazaService] no World/PlazaZones: the plaza's games are off")
		return
	end
	zones = folder :: Folder
	local obby = folder:FindFirstChild("Obby")
	if obby then
		wireObby(obby)
	end
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "DashOrb" then
			local id = d:GetAttribute("OrbId")
			if type(id) == "number" then
				orbParts[id] = d
			end
		end
	end
	wireEggs(folder)
	DataService.onLoaded(setTitle)
	for _, player in Players:GetPlayers() do
		if DataService.isLoaded(player) then
			setTitle(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
		checkpoints[player] = nil
		runs[player] = nil
		lastToss[player] = nil
		obbyStarted[player] = nil
	end)
	-- W3: stepping onto the Puddle Hop arena starts a round when none is on
	task.spawn(function()
		local puddle = folder:FindFirstChild("Puddle")
		local centre = puddle and puddle:FindFirstChild("PuddleCentre")
		if not (centre and centre:IsA("BasePart")) then
			return
		end
		local half = (centre:GetAttribute("Half") :: number?) or 21
		while true do
			task.wait(1)
			if not puddleRunning and EventControl.isAuto("Puddle") then
				for _, player in Players:GetPlayers() do
					local root = rootOf(player)
					local d = root and root.Position - centre.Position
					if d and PlazaPlay.onPuddle(d.X, d.Y, d.Z, half) then
						task.spawn(runPuddle)
						break
					end
				end
			end
		end
	end)
	task.spawn(watchStage)
	-- obby runs end when you walk away from the course
	task.spawn(function()
		local course = obby and obby:FindFirstChild("ObbyStart")
		while true do
			task.wait(2)
			for player, cp in checkpoints do
				if cp > 0 and course and course:IsA("BasePart") then
					local root = rootOf(player)
					if not root or (root.Position - course.Position).Magnitude > cfg.Obby.fallReach + 80 then
						checkpoints[player] = 0
					end
				end
			end
		end
	end)
	while true do
		task.wait(cfg.Puddle.every - cfg.Puddle.joinSeconds)
		-- a developer can pause the schedule (2026-12-14)
		if EventControl.isAuto("Puddle") then
			runPuddle()
		end
	end
end

return PlazaService

--!strict
-- The hub storm boss (D28e, PLAN.md section 23; replaces the D24 storm). About
-- every 8 minutes the Storm King gathers over the plaza's StormArena (a part
-- tagged "StormArena" that Codex places; the island centre until then). Storm
-- clouds circle it; catching one with the normal Track minigame is one hit
-- and a new one drifts in. W2 (Emile approved 2026-12-17): HP = 5 per player
-- (8 to 40), 75 s, storm clouds are harder to net, and lightning circles stun
-- anyone standing in them. Driven off: everyone who hit it gets Sunbeams that
-- grow with their hits (top hitter +50%) and fluff, and a chance at the
-- storm-only Storm Aura (free, never sold). Failed: the storm clouds caught in
-- that fight blow away; saved Sunbeams are never taken. Clients read Workspace
-- attributes and get banners from StormFeed.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Activities = require(Shared:WaitForChild("Activities"))
local Collectables = require(Shared:WaitForChild("Collectables"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local Economy = require(Shared:WaitForChild("Economy"))
local Island = require(Shared:WaitForChild("Island"))
local Pens = require(Shared:WaitForChild("Pens"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ActivityConfig = require(Shared.Config:WaitForChild("ActivityConfig"))
local BuildingConfig = require(Shared.Config:WaitForChild("BuildingConfig"))
local CollectableConfig = require(Shared.Config:WaitForChild("CollectableConfig"))
local DataConfig = require(Shared.Config:WaitForChild("DataConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local Assets = require(script.Parent.Parent:WaitForChild("Assets"))
local EventControl = require(script.Parent.Parent:WaitForChild("EventControl"))
local StormFace = require(script.Parent.Parent:WaitForChild("StormFace"))
local CloudService = require(script.Parent:WaitForChild("CloudService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local TowService = require(script.Parent:WaitForChild("TowService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local StormService = {}

local cfg = ActivityConfig.Storm :: any
local rng = Random.new()
local active = false
local cleared = false
local hp = 0
local maxHp = 0
local endsAt = 0
local hits: { [Player]: number } = {}
local fightClouds: { [Player]: { string } } = {} -- W2: uids caught from this storm
local arena = Vector3.zero
local king: Model? = nil
local devForce = false

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function feed(target: Player?, kind: string, payload: any?)
	local stormFeed = Remotes.get("StormFeed") :: RemoteEvent
	if target then
		stormFeed:FireClient(target, kind, payload)
	else
		stormFeed:FireAllClients(kind, payload)
	end
end

-- The arena centre: the top of the StormArena part, else the plaza centre.
local function arenaCentre(): Vector3
	for _, part in CollectionService:GetTagged("StormArena") do
		if part:IsA("BasePart") then
			return part.Position + Vector3.new(0, part.Size.Y / 2, 0)
		end
	end
	return WorldService.IslandCenter
end

-- Codex's Storm King if it exists (Templates/Storm/StormKing), else a stand-in.
local function makeKing(at: Vector3): Model
	local model: Model
	if Assets.template("Storm/StormKing") then
		model = Assets.clone("Storm/StormKing") :: Model
	else
		model = Instance.new("Model")
		local puffs = {
			{ Vector3.zero, 16 },
			{ Vector3.new(9, -2, 2), 11 },
			{ Vector3.new(-9, -1, -2), 12 },
			{ Vector3.new(2, 6, -3), 10 },
			{ Vector3.new(-3, -5, 5), 9 },
		}
		for i, p in puffs do
			local ball = Instance.new("Part")
			ball.Name = if i == 1 then "Core" else "Puff"
			ball.Shape = Enum.PartType.Ball
			ball.Size = Vector3.one * p[2]
			ball.Color = Color3.fromRGB(92, 98, 132)
			ball.Material = Enum.Material.SmoothPlastic
			ball.Anchored = true
			ball.CanCollide = false
			ball.CanQuery = false
			ball.CanTouch = false
			ball.CFrame = CFrame.new(p[1])
			ball.Parent = model
			if i == 1 then
				model.PrimaryPart = ball
			end
		end
		local eyes = { -3, 3 }
		for _, x in eyes do
			local eye = Instance.new("Part")
			eye.Name = "Eye"
			eye.Shape = Enum.PartType.Ball
			eye.Size = Vector3.one * 2.4
			eye.Color = Color3.fromRGB(255, 240, 150)
			eye.Material = Enum.Material.Neon
			eye.Anchored = true
			eye.CanCollide = false
			eye.CanQuery = false
			eye.CFrame = CFrame.new(x, 2, -7.4)
			eye.Parent = model
		end
	end
	model.Name = "StormKing"
	model:PivotTo(CFrame.new(at))
	model:SetAttribute("IsStormKing", true)
	StormFace.set(model, false)
	model.Parent = Workspace
	return model
end

-- Ring position `i` of `n` around the arena, at cloud height.
local function ringPoint(i: number, n: number): Vector3
	local angle = (i / n) * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
	local r = cfg.OrbitRadius + rng:NextNumber(-3, 3)
	return arena + Vector3.new(math.cos(angle) * r, cfg.CloudHeight, math.sin(angle) * r)
end

local function spawnStormCloud(i: number)
	if active and not cleared then
		CloudService.spawnStorm(cfg.CloudType, ringPoint(i, cfg.OrbitClouds), WorldConfig.Hub, endsAt)
	end
end

-- D37 Weather Vane: more for driving the Storm King off
local function vaneMult(data: any): number
	return if Island.has(IslandConfig, data.island.level, "WeatherVane")
		then (BuildingConfig :: any).WeatherVane.rewardMult
		else 1
end

local function pay(player: Player, prize: boolean, top: number): (number, boolean, number)
	local paid, won, fluff = 0, false, 0
	local earned = Activities.stormReward(cfg, hits[player] or 0, top)
	DataService.update(player, function(data)
		local mult = vaneMult(data)
		local reward = math.floor(earned * mult)
		fluff = math.floor(cfg.RewardFluff * mult)
		local balance = Economy.addToBalance(data.currency, reward, EconomyConfig.MaxBalance)
		if balance ~= nil then
			data.currency = balance
			paid = reward
		end
		data.fluff = math.min(EconomyConfig.MaxBalance, data.fluff + fluff)
		local item = (CollectableConfig :: any).Items[cfg.Prize]
		if prize and item and (data.shop.owned[cfg.Prize] or 0) < 1 then
			won = Collectables.grant(
				data,
				item,
				1,
				CollectableConfig,
				DataSchema.addCloud,
				os.time(),
				DataConfig.CollectionCap
			) > 0
		end
	end)
	local data = DataService.read(player)
	if data and paid > 0 then
		Telemetry.economy(player, "Source", "Sunbeams", paid, data.currency, "Gameplay", "StormKing")
		Telemetry.economy(player, "Source", "Fluff", fluff, data.fluff, "Gameplay", "StormKing")
	end
	return paid, won, fluff
end

local function driveOff()
	cleared = true
	Workspace:SetAttribute("StormCleared", true)
	CloudService.clearStorm()
	StormFace.set(king, true)
	local top = 0
	for _, n in hits do
		top = math.max(top, n)
	end
	for _, player in Players:GetPlayers() do
		if (hits[player] or 0) > 0 then
			local paid, won, fluff = pay(player, rng:NextNumber() < cfg.PrizeChance, top)
			feed(
				player,
				"cleared",
				{ sunbeams = paid, fluff = fluff, prize = if won then cfg.Prize else nil }
			)
		else
			feed(player, "watched")
		end
	end
end

-- W2: the King won. The storm clouds each player caught in this fight blow
-- away, unless already in a pen. Returns nothing; each player is told how many.
local function blowAway()
	for player, uids in fightClouds do
		if player.Parent then
			local lost = 0
			DataService.update(player, function(data)
				local penned = Pens.penned(data)
				for _, uid in uids do
					if data.clouds[uid] and not penned[uid] then
						data.clouds[uid] = nil
						lost += 1
					end
				end
			end)
			for _, uid in uids do
				TowService.drop(player, uid)
			end
			if lost > 0 then
				feed(player, "blown", lost)
			end
		end
	end
	fightClouds = {}
end

-- W2: lightning circles. Marks spots, waits, then stuns anyone inside.
local function strike(spots: { Vector3 })
	local l = cfg.Lightning
	feed(nil, "warn", { spots = spots, warn = l.warn, radius = l.radius })
	task.wait(l.warn)
	if not active or cleared then
		return
	end
	local untilTime = now() + l.stun
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and WorldService.worldOf(player) == WorldConfig.Hub then
			for _, spot in spots do
				local flat = Vector3.new(root.Position.X - spot.X, 0, root.Position.Z - spot.Z)
				if flat.Magnitude <= l.radius and math.abs(root.Position.Y - spot.Y) < 12 then
					player:SetAttribute("StormStunUntil", untilTime)
					feed(player, "stunned", l.stun)
					break
				end
			end
		end
	end
	feed(nil, "strike", { spots = spots, radius = l.radius })
end

local function lightningSpots(): { Vector3 }
	local l = cfg.Lightning
	local spots = {}
	local near = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local flat = Vector3.new(root.Position.X - arena.X, 0, root.Position.Z - arena.Z)
			if flat.Magnitude <= cfg.OrbitRadius + l.reach then
				table.insert(near, root.Position)
			end
		end
	end
	if #near > 0 then
		local p = near[rng:NextInteger(1, #near)]
		table.insert(spots, Vector3.new(p.X, arena.Y, p.Z))
	end
	while #spots < l.strikes do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(0, cfg.OrbitRadius + 6)
		table.insert(spots, arena + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
	end
	return spots
end

-- True while `player` is stunned by lightning (CatchService refuses catches).
function StormService.isStunned(player: Player): boolean
	local untilTime = player:GetAttribute("StormStunUntil")
	return type(untilTime) == "number" and now() < untilTime
end

-- A catch was granted. Only storm clouds hit the King. `uid` is the cloud the
-- catch added, which blows away again if the King wins (W2).
function StormService.recordCatch(cloud: any, player: Player?, uid: string?)
	if not active or cleared or not cloud.isStorm then
		return
	end
	if player then
		hits[player] = (hits[player] or 0) + 1
		if uid and cfg.LossTakesFightClouds then
			fightClouds[player] = fightClouds[player] or {}
			table.insert(fightClouds[player], uid)
		end
	end
	hp = math.max(0, hp - 1)
	Workspace:SetAttribute("StormProgress", maxHp - hp)
	feed(nil, "hit", if player then player.DisplayName else nil)
	if hp <= 0 then
		driveOff()
		return
	end
	task.delay(cfg.RespawnSeconds, spawnStormCloud, rng:NextInteger(1, cfg.OrbitClouds))
end

function StormService.isActive(): boolean
	return active
end

local function runStorm()
	active, cleared, hits, fightClouds = true, false, {}, {}
	maxHp = Activities.stormHP(cfg, #Players:GetPlayers())
	hp = maxHp
	endsAt = now() + cfg.LastsSeconds
	arena = arenaCentre()
	king = makeKing(arena + Vector3.new(0, cfg.KingHeight, 0))
	Workspace:SetAttribute("StormGoal", maxHp)
	Workspace:SetAttribute("StormProgress", 0)
	Workspace:SetAttribute("StormCleared", false)
	Workspace:SetAttribute("StormEndsAt", endsAt)
	Workspace:SetAttribute("StormArena", arena)
	Workspace:SetAttribute("StormActive", true)
	for i = 1, cfg.OrbitClouds do
		spawnStormCloud(i)
	end
	feed(nil, "start")
	local t0 = os.clock()
	local nextStrike = now() + cfg.Lightning.every
	while now() < endsAt and not cleared do
		task.wait(0.1)
		if now() >= nextStrike then
			nextStrike = now() + cfg.Lightning.every
			task.spawn(strike, lightningSpots())
		end
		if king then
			-- a slow, heavy bob
			local y = math.sin((os.clock() - t0) * 0.8) * 2
			king:PivotTo(CFrame.new(arena + Vector3.new(0, cfg.KingHeight + y, 0)))
		end
	end
	if not cleared then
		feed(nil, "ended")
		blowAway()
	end
	fightClouds = {}
	CloudService.clearStorm()
	if king then
		king:Destroy()
		king = nil
	end
	task.wait(if cleared then 4 else 0) -- let the cleared bar show for a moment
	active = false
	Workspace:SetAttribute("StormActive", false)
end

-- Ends the storm that is on now, as if its time ran out (developer command,
-- 2026-12-14). False when no storm is on or it was already driven off.
function StormService.stopNow(): boolean
	if not active or cleared then
		return false
	end
	endsAt = now()
	return true
end

-- Starts a storm at the next tick (D28a developer command). Does nothing
-- while one is on, so a request can't queue a second storm behind it.
function StormService.forceStart(): boolean
	if active then
		return false
	end
	devForce = true
	return true
end

function StormService.start()
	Remotes.get("StormFeed")
	Workspace:SetAttribute("StormActive", false)
	local nextAt = now() + cfg.FirstDelaySeconds
	Workspace:SetAttribute("StormNextAt", nextAt)
	while true do
		task.wait(1)
		-- Studio only: setting Workspace.StormForce starts a storm now, for testing
		local forced = RunService:IsStudio() and Workspace:GetAttribute("StormForce") == true
		if forced then
			Workspace:SetAttribute("StormForce", nil)
		end
		forced = forced or devForce
		devForce = false
		-- a developer can pause the schedule (2026-12-14); a forced storm still runs
		local auto = EventControl.isAuto("Storm")
		if forced or (auto and now() >= nextAt) then
			runStorm()
			nextAt = now() + Activities.stormWait(cfg, rng:NextNumber())
		elseif not auto then
			nextAt = now() + Activities.stormWait(cfg, rng:NextNumber())
		end
		-- no "next storm" time while paused, so the Weather Vane stays quiet
		Workspace:SetAttribute("StormNextAt", if EventControl.isAuto("Storm") then nextAt else nil)
	end
end

return StormService

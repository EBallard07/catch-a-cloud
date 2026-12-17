--!strict
-- Server-authoritative catching. The client asks to start a catch, plays the
-- minigame, and submits its input. The server checks range, timing and
-- plausibility with the shared CatchMath rules, then grants the cloud.
-- Nothing the client says is trusted as a result.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchMath = require(Shared:WaitForChild("CatchMath"))
local CatchConfig = require(Shared.Config:WaitForChild("CatchConfig"))
local ActivityConfig = require(Shared.Config:WaitForChild("ActivityConfig"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Economy = require(Shared:WaitForChild("Economy"))
local UpgradeConfig = require(Shared.Config:WaitForChild("UpgradeConfig"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local RarityConfig = require(Shared.Config:WaitForChild("RarityConfig"))
local Sizes = require(Shared:WaitForChild("Sizes"))
local SizeConfig = require(Shared.Config:WaitForChild("SizeConfig"))

local BoostService = require(script.Parent:WaitForChild("BoostService"))
local CloudService = require(script.Parent:WaitForChild("CloudService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EconomyService = require(script.Parent:WaitForChild("EconomyService"))
local IntroService = require(script.Parent:WaitForChild("IntroService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local StormService = require(script.Parent:WaitForChild("StormService"))

local StormConfig = ActivityConfig.Storm :: any
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local TowService = require(script.Parent:WaitForChild("TowService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local CatchService = {}

type Challenge = {
	id: string,
	cloudId: string,
	-- the cloud's record when the catch began (D27, Codex review): range checks,
	-- the grant and the reward read this, never a fresh lookup by id, so a cloud
	-- that moves mid-catch still lands and can't be confused with a new one
	cloud: CloudService.CloudRecord,
	style: string, -- always "Track" (D27); kept so Telemetry lines up with older events
	variant: string?, -- Golden or Rainbow when the catch began (D23); kept even if it ends mid-minigame
	tier: string, -- rarity rolled when the catch began (D31); locked like the variant
	lucky: boolean, -- paid luck was part of the roll (D7): the cloud is marked lucky
	startTime: number, -- server time the minigame begins
	seed: number,
	trackDifficulty: number,
	trackHitRadius: number,
}

type PlayerState = {
	challenge: Challenge?,
	lastAttempt: number,
	recatchUntil: { [string]: number }, -- cloudId -> server time
}

local states: { [Player]: PlayerState } = {}
local STYLE = "Track" -- D27: everyone catches with Track; Ring was removed

-- True if this save has never caught a cloud (D27 S4b: that catch is Golden).
local function firstCatch(data: any): boolean
	for _, n in data.stats.catches do
		if n > 0 then
			return false
		end
	end
	return true
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

-- Is the cloud (as recorded) within catch range of the player right now?
local function inRange(player: Player, cloud: CloudService.CloudRecord, extra: number): boolean
	local pos = rootPosition(player)
	if not pos then
		return false
	end
	local cloudPos = CloudService.positionAt(cloud, now())
	return (cloudPos - pos).Magnitude <= CatchConfig.CatchRange + CatchConfig.RangeTolerance + extra
end

type SubmitResult = {
	success: boolean,
	reason: string?,
	fluff: number?,
	variant: string?,
	tier: string?, -- rarity tier (D31)
	size: string?, -- D52 cloud size (Little to King)
	bookBonus: number?, -- Sunbeams for a new Cloud Book entry (D23)
	newEntry: boolean?,
	bookComplete: boolean?,
	bookPage: string?, -- D25: the world page the entry is on
}

-- Applies a passed challenge. Fails with "not_ready" if the save could not be
-- written, so the player is never told they caught something that wasn't kept.
local function grant(
	player: Player,
	state: PlayerState,
	challenge: Challenge,
	extra: { [string]: any }
): SubmitResult
	local cloud = challenge.cloud
	-- the player must still be in the cloud's world (D25): a portal trip mid-catch voids it
	if cloud.world ~= WorldService.worldOf(player) then
		Telemetry.catchResult(player, challenge.style, false, { reason = "other_world" })
		return { success = false, reason = "other_world" }
	end
	local reward =
		EconomyService.rewardCatch(player, cloud, challenge.variant, challenge.tier, challenge.lucky)
	if not reward.granted then
		Telemetry.catchResult(player, challenge.style, false, { reason = "save_unavailable" })
		return { success = false, reason = "not_ready" }
	end
	state.recatchUntil[cloud.id] = now() + CatchConfig.RecatchCooldown
	extra.fluff = reward.fluff
	extra.variant = challenge.variant
	extra.tier = challenge.tier
	extra.size = cloud.size
	Telemetry.catchResult(player, challenge.style, true, extra)
	local feed = Remotes.get("CatchFeed") :: RemoteEvent
	feed:FireAllClients(
		player.UserId,
		cloud.id,
		cloud.cloudType,
		challenge.variant,
		challenge.tier,
		cloud.size
	)
	-- a caught roaming cloud poofs and comes back somewhere else (D27)
	CloudService.caught(cloud)
	-- the new cloud floats behind you until you reach your island (D31 S4)
	TowService.begin(
		player,
		reward.uid,
		{ cloudType = cloud.cloudType, variant = challenge.variant, tier = challenge.tier, size = cloud.size }
	)
	-- every catch, starters too, counts toward the guided opening (D27 S4b);
	-- the garden it used to grow is retired (D31)
	IntroService.record(player, "catch", 1)
	-- Sky Quests and the Cloud Storm (D24) never count starter clouds
	if not cloud.isStarter then
		QuestService.record(player, "catch", { cloudType = cloud.cloudType, variant = challenge.variant }, 1)
		StormService.recordCatch(cloud, player, reward.uid)
	end
	return {
		success = true,
		fluff = reward.fluff,
		variant = challenge.variant,
		tier = challenge.tier,
		size = cloud.size,
		bookBonus = reward.bookBonus,
		newEntry = reward.newEntry,
		bookComplete = reward.bookComplete,
		bookPage = reward.bookPage,
	}
end

local function onBeginCatch(player: Player, cloudId: any): (any, string?)
	local state = states[player]
	if not state or not DataService.isLoaded(player) then
		return nil, "not_ready" -- no catching until the save is loaded, so nothing is lost
	end
	if type(cloudId) ~= "string" or #cloudId > 16 then
		return nil, "bad_cloud"
	end
	local t = now()
	if t - state.lastAttempt < CatchConfig.AttemptCooldown then
		return nil, "cooldown"
	end
	-- W2: lightning from the Storm King stuns for a moment
	if StormService.isStunned(player) then
		return nil, "stunned"
	end
	state.lastAttempt = t

	local cloud = CloudService.getCloud(cloudId)
	if not cloud then
		return nil, "no_cloud"
	end
	local def = CloudTypes[cloud.cloudType]
	if not def or not def.enabled then
		return nil, "no_cloud"
	end
	-- only clouds in the world the server says the player is in (D25), so
	-- moving a character next to another island's cloud catches nothing
	if cloud.world ~= WorldService.worldOf(player) then
		return nil, "other_world"
	end
	-- D37: a Nursery cloud is its island owner's alone
	if cloud.onlyFor and cloud.onlyFor ~= player.UserId then
		return nil, "not_yours"
	end
	if CatchConfig.PerPlayerCatches and (state.recatchUntil[cloudId] or 0) > t then
		return nil, "recently_caught"
	end
	if not inRange(player, cloud, 0) then
		return nil, "out_of_range"
	end

	-- the net upgrade widens the catch window (D17); never required to catch anything
	local data = DataService.read(player)
	local net = Economy.upgradeEffect(UpgradeConfig.net, data and data.upgrades.net, 1)
	-- D31: the rarity is rolled now and locked; starter clouds stay Common
	local netTier = UpgradeConfig.net.tiers[if data then data.upgrades.net else 0]
	local luck = if netTier and netTier.luck then netTier.luck else 1
	-- D7: paid luck (Lucky Catch, Server Luck) multiplies the net's, capped; 1
	-- for players Roblox restricts from paid random items
	local paidLuck = if cloud.isStarter then 1 else BoostService.paidLuck(player)
	local tier = if cloud.isStarter
		then RarityConfig.StarterTier
		else Rarity.roll(RarityConfig :: any, math.random(), luck * paidLuck)

	local steady = Economy.upgradeEffect(UpgradeConfig.steady, data and data.upgrades.steady, 0)
	local sizeWobble, sizeHit = Sizes.trackTuning(SizeConfig :: any, cloud.size, steady)

	local challenge: Challenge = {
		id = HttpService:GenerateGUID(false),
		cloudId = cloudId,
		cloud = cloud,
		style = STYLE,
		-- a player's very first catch is always Golden (D27 S4b): a big first moment
		variant = CloudService.variantOf(cloud) or (if data and firstCatch(data) then "Golden" else nil),
		tier = tier,
		lucky = paidLuck > 1,
		startTime = t + CatchConfig.LeadIn,
		seed = math.random(1, 2 ^ 30),
		-- the starter cloud wobbles less and has a bigger net so the first catch is easy;
		-- D52: bigger clouds wobble more with a smaller target; D53 Steady Hands calms the wobble
		-- W2: storm clouds are harder than their Rainy look
		trackDifficulty = def.trackDifficulty * (if cloud.isStarter then 0.6 else 1) * (if cloud.isStorm
			then StormConfig.TrackDifficultyMult
			else 1) * sizeWobble,
		trackHitRadius = def.trackHitRadius * (if cloud.isStarter then 1.5 else 1) * (if cloud.isStorm
			then StormConfig.TrackHitMult
			else 1) * net * sizeHit,
	}
	-- a previous challenge still here was never submitted (the client dropped it); count it as abandoned so every
	-- catchStarted has a matching catchResult and catch rates add up
	local previous = state.challenge
	if previous then
		Telemetry.catchResult(player, previous.style, false, { reason = "abandoned" })
	end
	state.challenge = challenge
	Telemetry.catchStarted(player, STYLE)

	-- only send what the client needs to draw the minigame
	return {
		id = challenge.id,
		style = challenge.style,
		startTime = challenge.startTime,
		seed = challenge.seed,
		trackDifficulty = challenge.trackDifficulty,
		trackHitRadius = challenge.trackHitRadius,
		trackDuration = CatchConfig.Track.duration,
		sampleInterval = CatchConfig.Track.sampleInterval,
	},
		nil
end

-- Takes the player's active challenge if it matches; each challenge is single-use.
local function takeChallenge(player: Player, challengeId: any, style: string): (PlayerState?, Challenge?)
	local state = states[player]
	if not state or type(challengeId) ~= "string" then
		return nil, nil
	end
	local challenge = state.challenge
	if not challenge or challenge.id ~= challengeId or challenge.style ~= style then
		return nil, nil
	end
	state.challenge = nil
	return state, challenge
end

local function onSubmitTrack(player: Player, challengeId: any, samples: any): SubmitResult
	local state, challenge = takeChallenge(player, challengeId, "Track")
	if not state or not challenge then
		return { success = false, reason = "no_challenge" }
	end
	local rules = {
		duration = CatchConfig.Track.duration,
		sampleInterval = CatchConfig.Track.sampleInterval,
		hitRadius = challenge.trackHitRadius,
		maxSpeed = CatchConfig.Track.maxSpeed,
		passFraction = CatchConfig.Track.passFraction,
	}
	-- the player cannot finish faster than the tracking window allows
	local t = now()
	if t < challenge.startTime + rules.duration * 0.85 then
		Telemetry.catchResult(player, "Track", false, { reason = "too_early" })
		return { success = false, reason = "timing" }
	end
	if t > challenge.startTime + rules.duration + 5 then
		Telemetry.catchResult(player, "Track", false, { reason = "timeout" })
		return { success = false, reason = "timeout" }
	end
	if not inRange(player, challenge.cloud, 10) then
		Telemetry.catchResult(player, "Track", false, { reason = "out_of_range" })
		return { success = false, reason = "out_of_range" }
	end
	local params = CatchMath.trackParams(challenge.seed, challenge.trackDifficulty)
	local passed, fraction, reason = CatchMath.scoreTrack(params, rules, samples)
	if not passed then
		Telemetry.catchResult(player, "Track", false, { reason = reason or "missed", fraction = fraction })
		return { success = false, reason = if reason then "invalid" else "missed" }
	end
	return grant(player, state, challenge, { fraction = fraction })
end

-- Drops the player's open challenge, if any (for example when they fall off an
-- island mid-minigame). Nothing is granted; Telemetry records why.
function CatchService.cancel(player: Player, reason: string)
	local state = states[player]
	local challenge = state and state.challenge
	if state and challenge then
		state.challenge = nil
		Telemetry.catchResult(player, challenge.style, false, { reason = reason })
	end
end

function CatchService.start()
	local function add(player: Player)
		states[player] = { challenge = nil, lastAttempt = -math.huge, recatchUntil = {} }
	end
	Players.PlayerAdded:Connect(add)
	for _, player in Players:GetPlayers() do
		add(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

	-- a fall mid-minigame ends the challenge; nothing is granted (D21)
	WorldService.onFell(function(player)
		CatchService.cancel(player, "fell")
	end)

	local begin = Remotes.get("BeginCatch") :: RemoteFunction
	begin.OnServerInvoke = onBeginCatch
	local track = Remotes.get("SubmitTrack") :: RemoteFunction
	track.OnServerInvoke = onSubmitTrack
end

return CatchService

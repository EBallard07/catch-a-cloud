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
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local DevAccess = require(Shared:WaitForChild("DevAccess"))
local Economy = require(Shared:WaitForChild("Economy"))
local UpgradeConfig = require(Shared.Config:WaitForChild("UpgradeConfig"))

local CloudService = require(script.Parent:WaitForChild("CloudService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EconomyService = require(script.Parent:WaitForChild("EconomyService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local StormService = require(script.Parent:WaitForChild("StormService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local CatchService = {}

type Challenge = {
	id: string,
	cloudId: string,
	style: string,
	variant: string?, -- Golden or Rainbow when the catch began (D23); kept even if it ends mid-minigame
	startTime: number, -- server time the minigame begins
	seed: number,
	-- ring
	period: number,
	target: number,
	window: number,
	-- track
	trackDifficulty: number,
	trackHitRadius: number,
}

type PlayerState = {
	challenge: Challenge?,
	lastAttempt: number,
	recatchUntil: { [string]: number }, -- cloudId -> server time
}

local states: { [Player]: PlayerState } = {}
local joinCount = 0 -- players seen this server, for the style by join order (D21)
local STYLE_SET = {}
for _, style in CatchConfig.Styles do
	STYLE_SET[style] = true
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

-- Is the cloud within catch range of the player right now?
local function inRange(player: Player, cloudId: string, extra: number): boolean
	local cloud = CloudService.getCloud(cloudId)
	local pos = rootPosition(player)
	if not cloud or not pos then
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
	local cloud = CloudService.getCloud(challenge.cloudId)
	if not cloud then
		return { success = false, reason = "no_cloud" }
	end
	-- the player must still be in the cloud's world (D25): a portal trip mid-catch voids it
	if cloud.world ~= WorldService.worldOf(player) then
		Telemetry.catchResult(player, challenge.style, false, { reason = "other_world" })
		return { success = false, reason = "other_world" }
	end
	local reward = EconomyService.rewardCatch(player, cloud, challenge.variant)
	if not reward.granted then
		Telemetry.catchResult(player, challenge.style, false, { reason = "save_unavailable" })
		return { success = false, reason = "not_ready" }
	end
	state.recatchUntil[cloud.id] = now() + CatchConfig.RecatchCooldown
	extra.fluff = reward.fluff
	extra.variant = challenge.variant
	Telemetry.catchResult(player, challenge.style, true, extra)
	local feed = Remotes.get("CatchFeed") :: RemoteEvent
	feed:FireAllClients(player.UserId, cloud.id, cloud.cloudType, challenge.variant)
	-- Sky Quests and the Cloud Storm (D24) never count starter clouds
	if not cloud.isStarter then
		QuestService.record(player, "catch", { cloudType = cloud.cloudType, variant = challenge.variant }, 1)
		StormService.recordCatch(cloud)
	end
	return {
		success = true,
		fluff = reward.fluff,
		variant = challenge.variant,
		bookBonus = reward.bookBonus,
		newEntry = reward.newEntry,
		bookComplete = reward.bookComplete,
		bookPage = reward.bookPage,
	}
end

local function onBeginCatch(player: Player, cloudId: any, style: any): (any, string?)
	local state = states[player]
	if not state or not DataService.isLoaded(player) then
		return nil, "not_ready" -- no catching until the save is loaded, so nothing is lost
	end
	if type(cloudId) ~= "string" or #cloudId > 16 then
		return nil, "bad_cloud"
	end
	if type(style) ~= "string" or not STYLE_SET[style] then
		return nil, "bad_style"
	end
	-- players other than the owner play the style they were given on join (D21),
	-- so the Ring vs Track comparison (D15) stays a fair split
	if
		not DevAccess.canUseDevTools(player.UserId, game.CreatorType == Enum.CreatorType.User, game.CreatorId)
	then
		local assigned = player:GetAttribute("CatchStyle")
		if type(assigned) == "string" and STYLE_SET[assigned] then
			style = assigned
		end
	end
	local t = now()
	if t - state.lastAttempt < CatchConfig.AttemptCooldown then
		return nil, "cooldown"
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
	if CatchConfig.PerPlayerCatches and (state.recatchUntil[cloudId] or 0) > t then
		return nil, "recently_caught"
	end
	if not inRange(player, cloudId, 0) then
		return nil, "out_of_range"
	end

	-- the net upgrade widens the catch window (D17); never required to catch anything
	local data = DataService.read(player)
	local net = Economy.upgradeEffect(UpgradeConfig.net, data and data.upgrades.net, 1)

	local challenge: Challenge = {
		id = HttpService:GenerateGUID(false),
		cloudId = cloudId,
		style = style,
		variant = CloudService.variantOf(cloud),
		startTime = t + CatchConfig.LeadIn,
		seed = math.random(1, 2 ^ 30),
		-- the starter cloud gets a wider window so the first catch is easy
		period = def.ringPeriod * (if cloud.isStarter then 1.25 else 1),
		target = def.ringTarget,
		window = def.ringWindow * (if cloud.isStarter then 1.8 else 1) * net,
		trackDifficulty = def.trackDifficulty * (if cloud.isStarter then 0.6 else 1),
		trackHitRadius = def.trackHitRadius * (if cloud.isStarter then 1.5 else 1) * net,
	}
	-- a previous challenge still here was never submitted (the ring timed out on
	-- the client, or the client dropped it); count it as abandoned so every
	-- catchStarted has a matching catchResult and catch rates add up
	local previous = state.challenge
	if previous then
		Telemetry.catchResult(player, previous.style, false, { reason = "abandoned" })
	end
	state.challenge = challenge
	Telemetry.catchStarted(player, style)

	-- only send what the client needs to draw the minigame
	return {
		id = challenge.id,
		style = challenge.style,
		startTime = challenge.startTime,
		seed = challenge.seed,
		period = challenge.period,
		target = challenge.target,
		window = challenge.window,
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

local function onSubmitRing(player: Player, challengeId: any, tapTime: any): SubmitResult
	local state, challenge = takeChallenge(player, challengeId, "Ring")
	if not state or not challenge then
		return { success = false, reason = "no_challenge" }
	end
	if type(tapTime) ~= "number" or tapTime ~= tapTime then
		return { success = false, reason = "bad_input" }
	end
	local t = now()
	-- the tap must be recent and not from the future (limits replay or forged timing)
	if tapTime > t + 0.05 or tapTime < t - CatchConfig.MaxLatency then
		Telemetry.catchResult(player, "Ring", false, { reason = "stale_time" })
		return { success = false, reason = "timing" }
	end
	local elapsed = tapTime - challenge.startTime
	if elapsed > challenge.period * CatchConfig.RingTimeoutCycles then
		Telemetry.catchResult(player, "Ring", false, { reason = "timeout" })
		return { success = false, reason = "timeout" }
	end
	if not inRange(player, challenge.cloudId, 10) then
		Telemetry.catchResult(player, "Ring", false, { reason = "out_of_range" })
		return { success = false, reason = "out_of_range" }
	end
	local hit = CatchMath.isRingHit(
		elapsed,
		challenge.period,
		challenge.target,
		challenge.window,
		CatchConfig.RingGrace
	)
	if not hit then
		Telemetry.catchResult(player, "Ring", false, { reason = "missed" })
		return { success = false, reason = "missed" }
	end
	return grant(player, state, challenge, {})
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
	if not inRange(player, challenge.cloudId, 10) then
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
		joinCount += 1
		player:SetAttribute("CatchStyle", DevAccess.styleForJoin(joinCount, CatchConfig.Styles))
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
	local ring = Remotes.get("SubmitRing") :: RemoteFunction
	ring.OnServerInvoke = onSubmitRing
	local track = Remotes.get("SubmitTrack") :: RemoteFunction
	track.OnServerInvoke = onSubmitTrack
end

return CatchService

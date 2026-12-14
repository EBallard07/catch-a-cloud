--!strict
-- Lightweight telemetry for catches (Track only since D27; the style field stays) and
-- check the "first catch within 10 seconds" gate. Uses Roblox's built-in
-- AnalyticsService custom events only (no third-party services, per D13),
-- and prints a summary to the server output for playtest sessions.

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")

local Telemetry = {}

type StyleStats = { started: number, success: number, fail: number, reasons: { [string]: number } }

local styles: { [string]: StyleStats } = {}
local joinTime: { [Player]: number } = {}
local firstCatchSeconds: { number } = {}

local function stats(style: string): StyleStats
	local s = styles[style]
	if not s then
		s = { started = 0, success = 0, fail = 0, reasons = {} }
		styles[style] = s
	end
	return s
end

local function logCustom(player: Player, name: string, value: number?)
	-- analytics must never break gameplay
	pcall(function()
		AnalyticsService:LogCustomEvent(player, name, value or 1)
	end)
end

-- A named custom event, e.g. "WorldTrip_CandySky" (D25).
function Telemetry.event(player: Player, name: string, value: number?)
	logCustom(player, name, value)
end

-- Economy event (AnalyticsService:LogEconomyEvent). `amount` is positive;
-- `flow` is "Source" (earned) or "Sink" (spent). Signature checked against
-- the Creator Hub reference on 2026-12-07.
function Telemetry.economy(
	player: Player,
	flow: "Source" | "Sink",
	currency: string,
	amount: number,
	endingBalance: number,
	transactionType: string,
	itemSku: string
)
	if amount <= 0 then
		return
	end
	pcall(function()
		AnalyticsService:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType[flow],
			currency,
			amount,
			endingBalance,
			transactionType,
			itemSku
		)
	end)
end

function Telemetry.catchStarted(player: Player, style: string)
	stats(style).started += 1
	logCustom(player, "CatchStarted_" .. style)
end

function Telemetry.catchResult(player: Player, style: string, success: boolean, extra: { [string]: any })
	local s = stats(style)
	if success then
		s.success += 1
		logCustom(player, "CatchSuccess_" .. style)
		if type(extra.variant) == "string" then
			logCustom(player, "CatchVariant_" .. extra.variant) -- D23 Golden and Rainbow catches
		end
		if type(extra.tier) == "string" then
			logCustom(player, "CatchTier_" .. extra.tier) -- D31 rarity odds, checked against config
		end
		if type(extra.size) == "string" then
			logCustom(player, "CatchSize_" .. extra.size) -- D52 how often each size is caught
		end
		local joined = joinTime[player]
		if joined then
			local seconds = os.clock() - joined
			joinTime[player] = nil -- only the first catch counts
			table.insert(firstCatchSeconds, seconds)
			logCustom(player, "FirstCatchSeconds", math.floor(seconds * 10) / 10)
			print(string.format("[Telemetry] %s first catch after %.1f s (%s)", player.Name, seconds, style))
		end
	else
		s.fail += 1
		local reason = tostring(extra.reason or "unknown")
		s.reasons[reason] = (s.reasons[reason] or 0) + 1
		logCustom(player, "CatchFail_" .. style)
	end
end

function Telemetry.summary(): string
	local lines = { "[Telemetry] catch summary" }
	for style, s in styles do
		local reasons = {}
		for reason, n in s.reasons do
			table.insert(reasons, reason .. "=" .. n)
		end
		local rate = if s.started > 0 then s.success / s.started * 100 else 0
		table.insert(
			lines,
			string.format(
				"  %s: started %d, caught %d (%.0f%%), failed %d [%s]",
				style,
				s.started,
				s.success,
				rate,
				s.fail,
				table.concat(reasons, ", ")
			)
		)
	end
	if #firstCatchSeconds > 0 then
		local sum = 0
		for _, v in firstCatchSeconds do
			sum += v
		end
		table.insert(
			lines,
			string.format(
				"  first catch: %d players, average %.1f s",
				#firstCatchSeconds,
				sum / #firstCatchSeconds
			)
		)
	end
	return table.concat(lines, "\n")
end

function Telemetry.start()
	-- join time is measured from character spawn, which is when play begins
	local function track(player: Player)
		player.CharacterAdded:Once(function()
			joinTime[player] = os.clock()
		end)
	end
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		joinTime[player] = nil
	end)
	game:BindToClose(function()
		print(Telemetry.summary())
	end)
	while true do
		task.wait(120)
		print(Telemetry.summary())
	end
end

return Telemetry

--!strict
-- Soft stealing and the pen lock (D31 S5, PLAN.md section 26). A player can
-- hold a Snatch prompt on a cloud someone else is towing, or on a cloud in an
-- unlocked pen. They tow it home to their visitor pen, where it earns for them
-- for a few minutes; then it floats back to its owner. Loans are only in
-- memory (Snatch.luau has the rules): the cloud never leaves its owner's save,
-- and a loan ends before either player's save closes (DataService.onLeaving).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Snatch = require(Shared:WaitForChild("Snatch"))
local Economy = require(Shared:WaitForChild("Economy"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local SnatchConfig = require(Shared.Config:WaitForChild("SnatchConfig"))
local PenConfig = require(Shared.Config:WaitForChild("PenConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local PenService = require(script.Parent:WaitForChild("PenService"))
local TowService = require(script.Parent:WaitForChild("TowService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local Loaned = require(script.Parent.Parent:WaitForChild("Loaned"))

local SnatchService = {}

local cfg: any = SnatchConfig
local st = Snatch.new()
local limiter = RateLimiter.new(2, 4)
local holds: { [Player]: Snatch.Hold } = {} -- when each player began holding a Snatch prompt

type Result = { ok: boolean, reason: string?, untilT: number?, readyAt: number?, on: boolean? }

local function now(): number
	return os.time()
end

local function feed(player: Player?, ...: any)
	if player and player.Parent then
		(Remotes.get("SnatchFeed") :: RemoteEvent):FireClient(player, ...)
	end
end

local function rootPos(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

local function near(a: Vector3?, b: Vector3?): boolean
	return a ~= nil and b ~= nil and (a - b).Magnitude <= cfg.Range
end

local function optedOut(data: any): boolean
	return data ~= nil and data.settings.noSnatch == true
end

-- Attributes every client reads to decide which prompts to show.
local function publish(player: Player)
	local data = DataService.read(player)
	if not data then
		return
	end
	player:SetAttribute("NoSnatch", optedOut(data))
	player:SetAttribute("SnatchSafe", data.island.level <= cfg.SafeLevel)
	local lock = st.locks[player.UserId]
	player:SetAttribute("PensLockedUntil", lock and lock.untilT or 0)
	player:SetAttribute("PensLockReadyAt", lock and lock.readyAt or 0)
end

-- Ends the owner's loan. `leaving` is a player whose save is about to close:
-- a cloud they were towing stays in their collection rather than docking.
local function finish(ownerId: number, reason: string, leaving: Player?)
	local t = now()
	local loan = Snatch.finish(cfg, st, ownerId, t)
	if not loan then
		return
	end
	local owner = Players:GetPlayerByUserId(loan.owner)
	local borrower = Players:GetPlayerByUserId(loan.borrower)
	local entry = loan.entry
	local ownerData = owner and DataService.read(owner)
	if ownerData then
		Loaned.clear(ownerData, loan.uid) -- home again: it can be placed or traded
		DataService.refresh(owner :: Player)
	end
	local fromName = if owner then owner.DisplayName else "someone"
	if borrower then
		local earned = Snatch.earned(cfg, loan, PenService.rate(entry), t)
		local paid = 0
		if earned > 0 then
			DataService.update(borrower, function(data)
				local balance = Economy.addToBalance(data.currency, earned, EconomyConfig.MaxBalance)
				if balance then
					paid = balance - data.currency -- the balance clamps at the cap
					data.currency = balance
				end
			end)
		end
		TowService.endBorrowed(borrower)
		PenService.setVisitor(borrower, nil)
		feed(borrower, "ended", reason, paid, fromName)
		if paid > 0 then
			local data = DataService.read(borrower)
			Telemetry.economy(
				borrower,
				"Source",
				"Sunbeams",
				paid,
				data and data.currency or 0,
				"Gameplay",
				"Visitor"
			)
		end
	end
	if owner then
		if loan.slot then
			PenService.pause(owner, loan.slot, nil)
		elseif owner ~= leaving then
			PenService.dock(owner, { loan.uid }) -- a towed cloud floats into a pen if one is free
		end
		feed(owner, "back", reason, entry.type, entry.variant, entry.tier)
	end
	local someone = owner or borrower
	if someone then
		Telemetry.event(someone, "SnatchEnd_" .. reason)
	end
end

local function onSnatch(player: Player, kind: any, ownerId: any, key: any): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local hold = holds[player]
	holds[player] = nil -- one hold, one try
	if not Snatch.heldLongEnough(cfg, hold, kind, ownerId, key, os.clock()) then
		return { ok = false, reason = "hold" } -- the prompt wasn't really held (Codex review)
	end
	local owner = if type(ownerId) == "number" then Players:GetPlayerByUserId(ownerId) else nil
	local ownerData = owner and DataService.read(owner)
	local data = DataService.read(player)
	if not (owner and ownerData and data) then
		return { ok = false, reason = "gone" }
	end
	local uid: string?, slot: string?, where: Vector3?
	if kind == "tow" then
		local list = TowService.list(owner)
		local i = tonumber(key)
		uid = i and list[i]
		where = rootPos(owner)
	elseif kind == "pen" then
		local n = tonumber(key)
		if n and n == math.floor(n) and n >= 1 and n <= PenConfig.MaxPens then
			slot = tostring(n)
			local pen = ownerData.pens[slot :: string]
			if pen and not PenService.isPaused(owner, slot :: string) then
				uid = pen.uid
			end
			where = PenService.padPosition(owner, n)
		end
	end
	local entry = uid and ownerData.clouds[uid]
	if not (uid and entry) then
		return { ok = false, reason = "gone" }
	end
	local t = now()
	local attempt: Snatch.Attempt = {
		owner = owner.UserId,
		borrower = player.UserId,
		uid = uid,
		fromPen = kind == "pen",
		ownerLevel = ownerData.island.level,
		ownerOptOut = optedOut(ownerData),
		borrowerOptOut = optedOut(data),
		inRange = near(rootPos(player), where),
	}
	local ok, why = Snatch.check(cfg, st, attempt, t)
	if not ok then
		return { ok = false, reason = why }
	end
	local loan = Snatch.start(cfg, st, attempt, slot, entry, t)
	Loaned.mark(ownerData, uid) -- still in the owner's save, but not theirs to move until home
	DataService.refresh(owner)
	if slot then
		PenService.pause(owner, slot, {
			by = player.DisplayName,
			backAt = t + cfg.TowSeconds + cfg.VisitSeconds,
		})
	else
		TowService.drop(owner, uid)
	end
	TowService.beginBorrowed(player, loan.entry, owner.UserId)
	local e = loan.entry
	feed(
		owner,
		"borrowed",
		player.DisplayName,
		e.type,
		e.variant,
		e.tier,
		t + cfg.TowSeconds + cfg.VisitSeconds
	)
	feed(player, "got", owner.DisplayName, e.type, e.variant, e.tier, loan.phaseEnds)
	Telemetry.event(player, if slot then "SnatchPen" else "SnatchTow")
	return { ok = true }
end

-- The borrower reached home: into the visitor pen, where it earns.
local function onBorrowedHome(player: Player)
	local t = now()
	local loan = Snatch.arrive(cfg, st, player.UserId, t)
	TowService.endBorrowed(player)
	if not loan then
		return
	end
	local owner = Players:GetPlayerByUserId(loan.owner)
	local rate = PenService.rate(loan.entry)
	PenService.setVisitor(player, {
		entry = loan.entry,
		from = if owner then owner.DisplayName else "someone",
		start = t,
		ends = loan.phaseEnds,
		rate = rate,
	})
	if owner and loan.slot then
		PenService.pause(owner, loan.slot, { by = player.DisplayName, backAt = loan.phaseEnds })
	end
	feed(player, "visiting", rate, loan.phaseEnds)
	feed(owner, "backAt", loan.phaseEnds)
end

local function onTakeBack(player: Player, borrowerId: any): Result
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local loan, side = Snatch.loanOf(st, player.UserId)
	if not loan or side ~= "owner" or loan.borrower ~= borrowerId then
		return { ok = false, reason = "gone" }
	end
	if loan.phase ~= "tow" then
		return { ok = false, reason = "visiting" } -- it's in their visitor pen: it'll be back soon
	end
	local borrower = Players:GetPlayerByUserId(loan.borrower)
	local where = borrower and TowService.borrowedPosition(borrower)
	if not near(rootPos(player), where) then
		return { ok = false, reason = "too_far" }
	end
	finish(player.UserId, "taken_back")
	return { ok = true }
end

local function onLock(player: Player): Result
	local data = DataService.read(player)
	if not data then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	if data.island.level <= cfg.SafeLevel then
		return { ok = false, reason = "always_safe" }
	end
	local ok, why, lock = Snatch.lock(cfg, st, player.UserId, now())
	publish(player)
	if not ok then
		return { ok = false, reason = why, untilT = lock and lock.untilT, readyAt = lock and lock.readyAt }
	end
	Telemetry.event(player, "PensLocked")
	return { ok = true, untilT = lock and lock.untilT, readyAt = lock and lock.readyAt }
end

local function onSetSnatch(player: Player, on: any): Result
	if type(on) ~= "boolean" or not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local written = DataService.update(player, function(data)
		data.settings.noSnatch = if on then nil else true
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	publish(player)
	if not on then
		-- opting out ends every loan at once, from either side (Codex review)
		for _, ownerId in Snatch.ownersOf(st, player.UserId) do
			finish(ownerId, "opt_out")
		end
	end
	return { ok = true, on = on }
end

-- The player's cloud that is out on loan, if any (fusing skips it, D31 S6).
function SnatchService.awayUid(player: Player): string?
	local loan = st.loans[player.UserId]
	return loan and loan.uid
end

function SnatchService.start()
	(Remotes.get("Snatch") :: RemoteFunction).OnServerInvoke = onSnatch;
	(Remotes.get("TakeBack") :: RemoteFunction).OnServerInvoke = onTakeBack;
	(Remotes.get("LockPens") :: RemoteFunction).OnServerInvoke = onLock;
	(Remotes.get("SetSnatch") :: RemoteFunction).OnServerInvoke = onSetSnatch;
	(Remotes.get("SnatchHold") :: RemoteEvent).OnServerEvent:Connect(function(player, kind, ownerId, key)
		if (kind == "tow" or kind == "pen") and type(ownerId) == "number" and type(key) == "number" then
			holds[player] = { kind = kind, owner = ownerId, key = tostring(key), at = os.clock() }
		end
	end)
	TowService.onBorrowedHome(onBorrowedHome)
	-- D41: a teleport right after a snatch leaves the cloud behind
	WorldService.onTrip(function(player)
		if Snatch.leftBehind(cfg, st, player.UserId, now()) then
			local ownerId = st.byBorrower[player.UserId]
			if ownerId then
				finish(ownerId, "left_behind")
			end
		end
	end)

	DataService.onLoaded(function(player)
		publish(player)
	end)
	-- a loan ends before either save closes, so nothing is paid twice or lost
	DataService.onLeaving(function(player)
		for _, ownerId in Snatch.ownersOf(st, player.UserId) do
			finish(ownerId, "left", player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
		holds[player] = nil
		st.locks[player.UserId] = nil
	end)

	local tick = 0
	while true do
		task.wait(1)
		tick += 1
		local t = now()
		for _, loan in Snatch.due(st, t) do
			local ok, err = pcall(finish, loan.owner, if loan.phase == "tow" then "tow_timeout" else "time")
			if not ok then
				warn("[SnatchService] " .. tostring(err))
			end
		end
		if tick % 3 == 0 then
			for _, player in Players:GetPlayers() do
				publish(player)
			end
		end
		if tick % 30 == 0 then
			Snatch.sweep(st, t)
		end
	end
end

return SnatchService

--!strict
-- Soft stealing rules (D31 S5, PLAN.md section 26). Pure Luau so Lune can
-- test them. Loans live only in server memory and are never saved: the cloud
-- stays in its owner's save the whole time, so a loan can never lose a cloud.
-- One earning place per cloud: while a pen's cloud is away its owner's pen
-- pauses, and only the borrower's visitor pen earns (PenService does both).
--
-- Abuse limits (Codex review): a cloud that just came home is safe for
-- ImmuneSeconds; an owner has at most one cloud away and a borrower holds at
-- most one; the lock button and the "Let others snatch" setting stop it.

local Snatch = {}

export type Config = {
	TeleportKeepSeconds: number?,
	TowSeconds: number,
	VisitSeconds: number,
	ImmuneSeconds: number,
	LockSeconds: number,
	LockCooldown: number,
	SafeLevel: number,
	TowHold: number,
	PenHold: number,
	HoldGrace: number,
}

-- When the client said it began holding a Snatch prompt (server clock).
export type Hold = { kind: string, owner: number, key: string, at: number }

export type Loan = {
	owner: number,
	borrower: number,
	uid: string,
	slot: string?, -- the owner's pen it came from, or nil if it was being towed
	entry: { type: string, variant: string?, tier: string? }, -- a copy, to draw and rate it
	phase: string, -- "tow" (the borrower carries it home) or "visit" (in their visitor pen)
	started: number,
	visitStart: number?,
	phaseEnds: number,
}

export type Lock = { untilT: number, readyAt: number }

export type State = {
	loans: { [number]: Loan }, -- by owner
	byBorrower: { [number]: number }, -- borrower -> owner
	immune: { [string]: number }, -- "owner:uid" -> safe until
	locks: { [number]: Lock }, -- by owner
}

export type Attempt = {
	owner: number,
	borrower: number,
	uid: string,
	fromPen: boolean,
	ownerLevel: number,
	ownerOptOut: boolean,
	borrowerOptOut: boolean,
	inRange: boolean,
}

function Snatch.new(): State
	return { loans = {}, byBorrower = {}, immune = {}, locks = {} }
end

local function immuneKey(owner: number, uid: string): string
	return tostring(owner) .. ":" .. uid
end

-- Whether the owner's pens are locked right now (the button, or a new island).
function Snatch.isLocked(cfg: Config, st: State, owner: number, level: any, now: number): boolean
	if type(level) ~= "number" or level <= cfg.SafeLevel then
		return true
	end
	local lock = st.locks[owner]
	return lock ~= nil and now < lock.untilT
end

-- Presses the lock button. Returns ok, reason ("cooldown"), and the lock.
function Snatch.lock(cfg: Config, st: State, owner: number, now: number): (boolean, string?, Lock?)
	local lock = st.locks[owner]
	if lock and now < lock.readyAt then
		return false, "cooldown", lock
	end
	local new = { untilT = now + cfg.LockSeconds, readyAt = now + cfg.LockSeconds + cfg.LockCooldown }
	st.locks[owner] = new
	return true, nil, new
end

-- Checks a snatch. Returns ok and, if not, why. Checks in the order a player
-- would want to hear them.
function Snatch.check(cfg: Config, st: State, a: Attempt, now: number): (boolean, string?)
	if a.owner == a.borrower then
		return false, "yours"
	end
	if a.borrowerOptOut then
		return false, "you_opted_out"
	end
	if a.ownerOptOut then
		return false, "protected"
	end
	if type(a.ownerLevel) ~= "number" or a.ownerLevel <= cfg.SafeLevel then
		return false, "new_player"
	end
	if a.fromPen and Snatch.isLocked(cfg, st, a.owner, a.ownerLevel, now) then
		return false, "locked"
	end
	if not a.inRange then
		return false, "too_far"
	end
	if (st.immune[immuneKey(a.owner, a.uid)] or 0) > now then
		return false, "immune"
	end
	if st.loans[a.owner] then
		return false, "owner_busy"
	end
	if st.byBorrower[a.borrower] then
		return false, "you_busy"
	end
	return true, nil
end

-- Starts a loan (after `check` said yes). The borrower tows it home first.
function Snatch.start(cfg: Config, st: State, a: Attempt, slot: string?, entry: any, now: number): Loan
	local loan: Loan = {
		owner = a.owner,
		borrower = a.borrower,
		uid = a.uid,
		slot = slot,
		entry = { type = entry.type, variant = entry.variant, tier = entry.tier, size = entry.size },
		phase = "tow",
		started = now,
		visitStart = nil,
		phaseEnds = now + cfg.TowSeconds,
	}
	st.loans[a.owner] = loan
	st.byBorrower[a.borrower] = a.owner
	return loan
end

-- The loan a player is in, as owner or borrower, and which side they are.
-- Did this player really hold the prompt for this cloud long enough? The
-- prompt lives on the client, so the server times it from the client's
-- "began holding" note to the Snatch call (Codex review).
function Snatch.heldLongEnough(
	cfg: Config,
	hold: Hold?,
	kind: any,
	owner: any,
	key: any,
	clock: number
): boolean
	if not hold or hold.kind ~= kind or hold.owner ~= owner or hold.key ~= tostring(key) then
		return false
	end
	local need = if kind == "tow" then cfg.TowHold else cfg.PenHold
	return clock - hold.at >= need - cfg.HoldGrace
end

-- Every loan this player is part of, as owner ids (Snatch.finish keys): a
-- player can lend one cloud and borrow another at once (Codex review).
function Snatch.ownersOf(st: State, userId: number): { number }
	local out = {}
	if st.loans[userId] then
		table.insert(out, userId)
	end
	local owner = st.byBorrower[userId]
	if owner and st.loans[owner] then
		table.insert(out, owner)
	end
	return out
end

function Snatch.loanOf(st: State, userId: number): (Loan?, string?)
	local own = st.loans[userId]
	if own then
		return own, "owner"
	end
	local owner = st.byBorrower[userId]
	local loan = owner and st.loans[owner]
	if loan then
		return loan, "borrower"
	end
	return nil, nil
end

-- D41: true when `borrower` is towing a cloud borrowed less than
-- TeleportKeepSeconds ago, so a teleport leaves it behind (it goes back to its
-- owner) instead of carrying it off in one tap.
function Snatch.leftBehind(cfg: Config, st: State, borrower: number, now: number): boolean
	local owner = st.byBorrower[borrower]
	local loan = owner and st.loans[owner]
	if not loan or loan.phase ~= "tow" then
		return false
	end
	return now - loan.started < (cfg.TeleportKeepSeconds or 0)
end

-- The borrower reached home: the cloud goes in their visitor pen and earns.
function Snatch.arrive(cfg: Config, st: State, borrower: number, now: number): Loan?
	local owner = st.byBorrower[borrower]
	local loan = owner and st.loans[owner]
	if not loan or loan.phase ~= "tow" then
		return nil
	end
	loan.phase = "visit"
	loan.visitStart = now
	loan.phaseEnds = now + cfg.VisitSeconds
	return loan
end

-- What the borrower has earned so far: the cloud's rate for the time it has
-- spent in their visitor pen, up to VisitSeconds. Towing earns nothing.
function Snatch.earned(cfg: Config, loan: Loan, rate: number, now: number): number
	if loan.phase ~= "visit" or not loan.visitStart or rate <= 0 then
		return 0
	end
	return math.floor(rate * math.clamp(now - loan.visitStart, 0, cfg.VisitSeconds))
end

-- Loans whose tow or visit time is up.
function Snatch.due(st: State, now: number): { Loan }
	local out = {}
	for _, loan in st.loans do
		if now >= loan.phaseEnds then
			table.insert(out, loan)
		end
	end
	return out
end

-- Ends the owner's loan (time up, taken back, someone left or opted out):
-- the cloud is safe for ImmuneSeconds. Returns the loan that ended, or nil.
function Snatch.finish(cfg: Config, st: State, owner: number, now: number): Loan?
	local loan = st.loans[owner]
	if not loan then
		return nil
	end
	st.loans[owner] = nil
	st.byBorrower[loan.borrower] = nil
	st.immune[immuneKey(owner, loan.uid)] = now + cfg.ImmuneSeconds
	return loan
end

-- Forgets immunity and locks that ran out, so the tables don't grow forever.
function Snatch.sweep(st: State, now: number)
	for key, untilT in st.immune do
		if untilT <= now then
			st.immune[key] = nil
		end
	end
	for owner, lock in st.locks do
		if lock.readyAt <= now then
			st.locks[owner] = nil
		end
	end
end

return Snatch

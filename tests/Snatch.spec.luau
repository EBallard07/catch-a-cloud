--!strict
-- Soft stealing (D31 S5, PLAN.md section 26): who can snatch, the pen lock,
-- the tow and visit timers, what the borrower earns, leaving, and repeats.
local Snatch = require("../src/shared/Snatch")
local SnatchConfig = require("../src/shared/Config/SnatchConfig")

local tests = {}
local cfg: any = SnatchConfig
local T0 = 1_800_000_000
local OWNER, SAM, ALEX = 1, 2, 3

local function attempt(over: { [string]: any }?): any
	local a: any = {
		owner = OWNER,
		borrower = SAM,
		uid = "7",
		fromPen = false,
		ownerLevel = cfg.SafeLevel + 1,
		ownerOptOut = false,
		borrowerOptOut = false,
		inRange = true,
	}
	for k, v in over or {} do
		a[k] = v
	end
	return a
end

local function try(st: any, over: { [string]: any }?, now: number?): (boolean, string?)
	return Snatch.check(cfg, st, attempt(over), now or T0)
end

tests["Snatch: who can and can't snatch"] = function()
	local st = Snatch.new()
	assert(try(st), "a towed cloud from a grown island can be snatched")
	local function why(over: any): string?
		local _, reason = try(st, over)
		return reason
	end
	assert(why({ borrower = OWNER }) == "yours", "not your own cloud")
	assert(why({ borrowerOptOut = true }) == "you_opted_out", "opted out can't snatch")
	assert(why({ ownerOptOut = true }) == "protected", "opted out can't be snatched")
	assert(why({ ownerLevel = cfg.SafeLevel }) == "new_player", "new islands are safe")
	assert(why({ ownerLevel = "x" }) == "new_player", "a bad level reads as safe")
	assert(why({ inRange = false }) == "too_far", "walk up first")
end

tests["Snatch: the pen lock and its wait"] = function()
	local st = Snatch.new()
	local level = cfg.SafeLevel + 1
	assert(try(st, { fromPen = true }), "an unlocked pen")
	assert(Snatch.lock(cfg, st, OWNER, T0), "press the lock")
	local _, why = try(st, { fromPen = true }, T0 + 1)
	assert(why == "locked", "a locked pen can't be snatched")
	assert(try(st, { fromPen = false }, T0 + 1), "the lock guards pens, not clouds you tow")
	assert(not Snatch.isLocked(cfg, st, OWNER, level, T0 + cfg.LockSeconds), "the lock runs out")
	local ok, reason = Snatch.lock(cfg, st, OWNER, T0 + cfg.LockSeconds + 1)
	assert(not ok and reason == "cooldown", "then it has to wait")
	assert(Snatch.lock(cfg, st, OWNER, T0 + cfg.LockSeconds + cfg.LockCooldown), "and can be pressed again")
	assert(Snatch.isLocked(cfg, st, OWNER, cfg.SafeLevel, T0 + 9999), "new islands are always locked")
end

tests["Snatch: tow home, visit, earn, then home again"] = function()
	local st = Snatch.new()
	local loan = Snatch.start(cfg, st, attempt(), "2", { type = "Sunny", tier = "Rare" }, T0)
	assert(loan.phase == "tow" and loan.phaseEnds == T0 + cfg.TowSeconds, "first the borrower tows it")
	assert(Snatch.earned(cfg, loan, 5, T0 + 30) == 0, "towing earns nothing")
	local same, side = Snatch.loanOf(st, SAM)
	assert(same == loan and side == "borrower", "found from the borrower")
	assert(select(2, Snatch.loanOf(st, OWNER)) == "owner", "and from the owner")
	assert(Snatch.arrive(cfg, st, SAM, T0 + 20) == loan, "home: into the visitor pen")
	assert(loan.phaseEnds == T0 + 20 + cfg.VisitSeconds, "the visit timer starts on arrival")
	assert(Snatch.arrive(cfg, st, SAM, T0 + 21) == nil, "arriving twice does nothing")
	assert(Snatch.earned(cfg, loan, 5, T0 + 80) == 300, "60 s of a 5/s cloud")
	local cap = 5 * cfg.VisitSeconds
	assert(Snatch.earned(cfg, loan, 5, T0 + 99999) == cap, "never more than the visit (the bound)")
	assert(#Snatch.due(st, T0 + 20 + cfg.VisitSeconds - 1) == 0, "not due yet")
	assert(#Snatch.due(st, T0 + 20 + cfg.VisitSeconds) == 1, "due when the visit ends")
	assert(Snatch.finish(cfg, st, OWNER, T0 + 200) == loan, "it floats home")
	assert(Snatch.loanOf(st, SAM) == nil and Snatch.loanOf(st, OWNER) == nil, "nobody is in a loan")
end

tests["Snatch: a borrower who never gets home loses it back"] = function()
	local st = Snatch.new()
	Snatch.start(cfg, st, attempt(), nil, { type = "Sunny" }, T0)
	local due = Snatch.due(st, T0 + cfg.TowSeconds)
	assert(#due == 1 and due[1].phase == "tow", "the tow times out")
end

tests["Snatch: one loan each, and a cloud home is safe for a while"] = function()
	local st = Snatch.new()
	Snatch.start(cfg, st, attempt(), "1", { type = "Sunny" }, T0)
	local _, why = try(st, { borrower = ALEX, uid = "8" })
	assert(why == "owner_busy", "an owner has one cloud away at most")
	_, why = try(st, { owner = ALEX, uid = "9" })
	assert(why == "you_busy", "a borrower holds one at most")
	Snatch.finish(cfg, st, OWNER, T0 + 60)
	_, why = try(st, { borrower = ALEX }, T0 + 61)
	assert(why == "immune", "the same cloud is safe after it comes home")
	assert(try(st, { borrower = ALEX, uid = "8" }, T0 + 61), "other clouds are not")
	assert(try(st, { borrower = ALEX }, T0 + 60 + cfg.ImmuneSeconds), "and later it can go again")
	-- worst case: one cloud away at most TowSeconds + VisitSeconds in every cycle
	local away = cfg.TowSeconds + cfg.VisitSeconds
	assert(away / (away + cfg.ImmuneSeconds) < 0.35, "a cloud is home most of the time")
end

tests["Snatch: leaving ends the loan from either side"] = function()
	local st = Snatch.new()
	Snatch.start(cfg, st, attempt(), "1", { type = "Sunny" }, T0)
	-- the borrower leaves: the service finds the owner and ends it
	local loan, side = Snatch.loanOf(st, SAM)
	assert(loan and side == "borrower")
	assert(Snatch.finish(cfg, st, loan.owner, T0 + 5), "ended")
	assert(Snatch.finish(cfg, st, OWNER, T0 + 6) == nil, "ending twice does nothing")
	Snatch.sweep(st, T0 + 5 + cfg.ImmuneSeconds)
	assert(next(st.immune) == nil, "old immunity is swept")
end

tests["Snatch: the opt-out setting saves and loads"] = function()
	local DataSchema = require("../src/shared/DataSchema")
	local d: any = DataSchema.template()
	assert(d.settings.noSnatch == nil, "on by default")
	d.settings.noSnatch = true
	local loaded = assert(DataSchema.load(d))
	assert(loaded.settings.noSnatch == true, "an opt-out survives a load")
	local junk: any = DataSchema.template()
	junk.settings.noSnatch = "yes"
	local fixed = assert(DataSchema.load(junk))
	assert(fixed.settings.noSnatch == nil, "junk reads as on, never fatal")
	assert(DataSchema.view(loaded).settings.noSnatch == true, "the client sees it")
end

tests["Snatch: the server times the hold from the client's note (Codex review)"] = function()
	local hold: any = { kind = "pen", owner = OWNER, key = "2", at = 100 }
	assert(not Snatch.heldLongEnough(cfg, nil, "pen", OWNER, 2, 200), "no note, no snatch")
	assert(not Snatch.heldLongEnough(cfg, hold, "pen", OWNER, 2, 100.5), "a tap is not a hold")
	assert(
		Snatch.heldLongEnough(cfg, hold, "pen", OWNER, 2, 100 + cfg.PenHold - cfg.HoldGrace),
		"jitter forgiven"
	)
	assert(not Snatch.heldLongEnough(cfg, hold, "pen", OWNER, 3, 110), "another pen")
	assert(not Snatch.heldLongEnough(cfg, hold, "tow", OWNER, 2, 110), "another kind")
	assert(not Snatch.heldLongEnough(cfg, hold, "pen", ALEX, 2, 110), "another owner")
	local tow: any = { kind = "tow", owner = OWNER, key = "1", at = 0 }
	assert(Snatch.heldLongEnough(cfg, tow, "tow", OWNER, 1, cfg.TowHold), "a tow needs the shorter hold")
end

tests["Snatch: owners of every loan a player is in, both sides (Codex review)"] = function()
	local st = Snatch.new()
	Snatch.start(cfg, st, attempt({ owner = OWNER, borrower = SAM, uid = "7" }), nil, {}, T0)
	Snatch.start(cfg, st, attempt({ owner = SAM, borrower = ALEX, uid = "9" }), nil, {}, T0)
	local owners = Snatch.ownersOf(st, SAM)
	table.sort(owners)
	assert(#owners == 2 and owners[1] == OWNER and owners[2] == SAM, "both of Sam's loans")
	assert(#Snatch.ownersOf(st, ALEX) == 1 and #Snatch.ownersOf(st, 99) == 0)
end

tests["D41: a teleport right after a snatch leaves the cloud behind"] = function()
	local st = Snatch.new()
	assert(not Snatch.leftBehind(cfg, st, SAM, T0), "no loan, nothing to leave")
	Snatch.start(cfg, st, attempt(), nil, { type = "Sunny" }, T0)
	assert(Snatch.leftBehind(cfg, st, SAM, T0 + 1), "a fresh snatch rode a teleport")
	assert(not Snatch.leftBehind(cfg, st, SAM, T0 + cfg.TeleportKeepSeconds), "an older tow can come home")
	assert(not Snatch.leftBehind(cfg, st, OWNER, T0 + 1), "the owner's own trip is not a borrower's")
	Snatch.arrive(cfg, st, SAM, T0 + 2)
	assert(not Snatch.leftBehind(cfg, st, SAM, T0 + 3), "a cloud already in the visitor pen stays")
end

return tests

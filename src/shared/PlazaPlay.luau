--!strict
-- D42 Plaza play rules (obby, minigames, Easter eggs). Pure Luau: configs and
-- clocks are passed in, so Lune can test every rule. The save keeps a small
-- `plaza` table; minigame runs live only in the server's memory.

local PlazaPlay = {}

export type State = {
	obby: boolean, -- cleared the obby at least once
	obbyDay: number, -- UTC day of the last paid daily clear
	eggs: { [string]: boolean },
	playDay: number, -- UTC day the fluff count below belongs to
	playFluff: number, -- fluff earned from plaza play that day
}

export type Run = { started: number, last: number, seen: { [string]: boolean }, count: number }

function PlazaPlay.template(): State
	return { obby = false, obbyDay = 0, eggs = {}, playDay = 0, playFluff = 0 }
end

local function isCount(v: any): boolean
	return type(v) == "number" and v >= 0 and v == math.floor(v)
end

-- Loading: known egg ids only, sane numbers.
function PlazaPlay.clean(raw: any, cfg: any): State
	local out = PlazaPlay.template()
	if type(raw) ~= "table" then
		return out
	end
	out.obby = raw.obby == true
	out.obbyDay = if isCount(raw.obbyDay) then raw.obbyDay else 0
	out.playDay = if isCount(raw.playDay) then raw.playDay else 0
	out.playFluff = if isCount(raw.playFluff) then raw.playFluff else 0
	if type(raw.eggs) == "table" then
		for _, egg in cfg.Eggs do
			if raw.eggs[egg.id] == true then
				out.eggs[egg.id] = true
			end
		end
	end
	return out
end

function PlazaPlay.dayOf(t: number): number
	return math.floor(t / 86400)
end

-- How much of `amount` fluff fits under today's cap; counts it as given.
function PlazaPlay.grant(state: State, day: number, amount: number, cfg: any): number
	if state.playDay ~= day then
		state.playDay = day
		state.playFluff = 0
	end
	local room = math.max(0, cfg.DailyFluffCap - state.playFluff)
	local got = math.clamp(math.floor(amount), 0, room)
	state.playFluff += got
	return got
end

-- The obby's finish: whether this is the first clear ever, and how much
-- fluff today's first clear pays (before the daily cap).
function PlazaPlay.finishObby(state: State, day: number, cfg: any): (boolean, number)
	local first = not state.obby
	state.obby = true
	local fluff = 0
	if state.obbyDay ~= day then
		state.obbyDay = day
		fluff = cfg.Obby.dailyFluff
	end
	return first, fluff
end

-- The checkpoint a fall should land on: only the next one in order counts, so
-- skipping ahead (or touching from far away) never moves you forward.
function PlazaPlay.reach(current: number, touched: number, cfg: any): number
	if touched == current + 1 and touched <= cfg.Obby.checkpoints then
		return touched
	end
	return current
end

function PlazaPlay.newRun(t: number): Run
	return { started = t, last = -math.huge, seen = {}, count = 0 }
end

-- Sunbeam Dash: counts orb `id` if the run is still on, the orb is new, it is
-- one of the track's orbs and it came no faster than a fair run allows.
function PlazaPlay.dashOrb(run: Run, id: any, t: number, cfg: any): boolean
	local d = cfg.Dash
	local n = tonumber(id)
	if not n or n ~= math.floor(n) or n < 1 or n > d.orbs then
		return false
	end
	local key = tostring(n)
	if run.seen[key] or t - run.started > d.seconds + d.grace or t - run.last < d.minGap then
		return false
	end
	run.seen[key] = true
	run.last = t
	run.count += 1
	return true
end

-- Fluff Toss: where the ring is at time t, from -1 (left) to 1 (right).
function PlazaPlay.ringAt(t: number, cfg: any): number
	return math.sin(t / cfg.Toss.period * 2 * math.pi)
end

-- Fluff Toss: a toss the server heard at `t` goes through if the ring was in
-- the middle at any moment within the network delay before it.
function PlazaPlay.tossHits(t: number, cfg: any): boolean
	local c = cfg.Toss
	local steps = 8
	for i = 0, steps do
		if math.abs(PlazaPlay.ringAt(t - c.latency * i / steps, cfg)) <= c.window then
			return true
		end
	end
	return false
end

-- An Easter egg found: false if unknown or found before; true and whether
-- that was the last of them.
function PlazaPlay.findEgg(state: State, id: any, cfg: any): (boolean, boolean)
	local known = false
	for _, egg in cfg.Eggs do
		if egg.id == id then
			known = true
		end
	end
	if not known or state.eggs[id] then
		return false, false
	end
	state.eggs[id] = true
	return true, PlazaPlay.eggCount(state) == #cfg.Eggs
end

function PlazaPlay.eggCount(state: State): number
	local n = 0
	for _ in state.eggs do
		n += 1
	end
	return n
end

-- Puddle Hop: is a player still standing on the tiles? `dx`, `dy`, `dz` are
-- the root's offset from PuddleCentre, which sits at the tiles' top face. A
-- popped tile drops the player onto the lobe ground about 4 studs below, so
-- anyone whose root is under the tile tops is out (a standing root is ~3 up).
function PlazaPlay.onPuddle(dx: number, dy: number, dz: number, half: number): boolean
	return math.abs(dx) <= half and math.abs(dz) <= half and dy > 0.5 and dy < 12
end

-- Puddle Hop: how many players are left standing when the round ends. Up to
-- `winners`, but always fewer than started, so a round of 2 or 3 is a real
-- game instead of an instant win for everyone.
function PlazaPlay.puddleWinners(started: number, winners: number): number
	return math.max(1, math.min(winners, started - 1))
end

-- W3 (2026-12-17): a round with one player is the solo mode (stay on for
-- `soloSeconds`); two or more play last one standing.
function PlazaPlay.puddleSolo(started: number): boolean
	return started == 1
end

-- W3: whether an obby clear of `seconds` beats the server's best so far.
-- Clears faster than `floor` seconds are not counted (a skipped course).
function PlazaPlay.betterObbyTime(best: number?, seconds: number, floor: number): boolean
	return seconds >= floor and (best == nil or seconds < best)
end

return PlazaPlay

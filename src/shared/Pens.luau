--!strict
-- Cloud pen rules (D31 S2, PLAN.md section 26). Pure Luau: configs are passed
-- in, so Lune can test every rule. Each pen remembers what it held at `since`
-- (`pending`); what it holds now is worked out from the time, so nothing
-- ticks and nothing is written every second. Each action checks everything
-- first and only then changes the data, so a refused action changes nothing.

local Rarity = if script then require(script.Parent.Rarity) else require("./Rarity")
local Sizes = if script then require(script.Parent.Sizes) else require("./Sizes")

local Pens = {}

export type Pen = { uid: string, pending: number, since: number }
export type Config = {
	PensByLevel: { number },
	MaxPens: number,
	BaseRate: { [string]: number },
	VariantIncome: { [string]: number },
	HoldSeconds: number,
	HoldSteps: { { level: number, seconds: number } }?,
	VariantBoost: { level: number, mult: number }?,
	Ranch: { worlds: { string }, pens: number, homeBonus: number }?,
}
-- what the rules need besides the pen config
export type Ctx = {
	cfg: Config,
	cloudTypes: { [string]: any }, -- CloudTypes: each has `world`
	rarity: Rarity.Config,
	sizes: Sizes.Config?, -- D52 cloud sizes (nil = every cloud counts as Little)
	polish: number?, -- D53 Pen Polish for this player (nil = 1)
	boost: number?, -- D7: Fast Pens and 2x Sunbeams for this player (nil = 1)
	extra: number?, -- D7: pens the Extra Pen pass opens for this player (nil = 0)
}

-- D39 (Emile approved 2026-12-11): every Sky World has a Cloud Ranch with a
-- row of pens for each player. A ranch pen's save key is "<WorldId>:<n>"; it
-- opens with its world and pays like a home pen, plus homeBonus for a cloud
-- from that same world. Home pens keep their keys "1".."7".

-- The world and pen number of a ranch key, or nil for a home pen.
function Pens.ranchOf(cfg: Config, key: any): (string?, number?)
	if type(key) ~= "string" or not cfg.Ranch then
		return nil, nil
	end
	local world, n = string.match(key, "^(%a+):(%d+)$")
	local num = tonumber(n)
	if not world or not num or not table.find(cfg.Ranch.worlds, world) then
		return nil, nil
	end
	if num < 1 or num > cfg.Ranch.pens then
		return nil, nil
	end
	return world, num
end

function Pens.ranchKey(world: string, n: number): string
	return world .. ":" .. n
end

-- Is ranch pen `key` open for this save (its world is open)?
local function ranchOpen(cfg: Config, data: any, key: any): boolean
	local world = Pens.ranchOf(cfg, key)
	return world ~= nil and type(data.worlds) == "table" and data.worlds[world] == true
end

-- How many pens are open at an island level, plus `extra` from the Extra
-- Pen pass (D7), never past MaxPens.
function Pens.count(cfg: Config, level: any, extra: number?): number
	local n = if type(level) == "number"
		then cfg.PensByLevel[math.clamp(math.floor(level), 1, #cfg.PensByLevel)]
		else nil
	local more = if type(extra) == "number" and extra > 0 then math.floor(extra) else 0
	return math.min((n or cfg.PensByLevel[1]) + more, cfg.MaxPens)
end

-- How many pens this player has open (their level and their Extra Pen pass).
function Pens.open(ctx: Ctx, data: any): number
	return Pens.count(ctx.cfg, if type(data.island) == "table" then data.island.level else 1, ctx.extra)
end

local function levelOf(data: any): number
	return if type(data) == "table"
			and type(data.island) == "table"
			and type(data.island.level) == "number"
		then data.island.level
		else 1
end

-- How long a pen keeps filling at an island level (D37 Pen Barn, Sky Palace).
function Pens.holdSeconds(cfg: Config, level: any): number
	local hold = cfg.HoldSeconds
	if type(level) == "number" then
		for _, step in cfg.HoldSteps or {} do
			if level >= step.level and step.seconds > hold then
				hold = step.seconds
			end
		end
	end
	return hold
end

-- Sunbeams per second a cloud entry earns in a pen. `level` is the owner's
-- island level (D37 Upper Tier); nil counts as no buildings.
function Pens.rate(ctx: Ctx, entry: any, level: number?): number
	if type(entry) ~= "table" then
		return 0
	end
	local def = ctx.cloudTypes[entry.type]
	local base = def and ctx.cfg.BaseRate[def.world]
	if not base then
		return 0
	end
	local variant = if entry.variant then ctx.cfg.VariantIncome[entry.variant] or 1 else 1
	local vb = ctx.cfg.VariantBoost
	if variant > 1 and vb and type(level) == "number" and level >= vb.level then
		variant *= vb.mult
	end
	local boost = if type(ctx.boost) == "number" and ctx.boost > 0 then ctx.boost else 1
	local polish = if type(ctx.polish) == "number" and ctx.polish > 0 then ctx.polish else 1
	return base
		* variant
		* Rarity.incomeMultiplier(ctx.rarity, entry.tier)
		* Sizes.incomeMultiplier(ctx.sizes, entry.size)
		* boost
		* polish
end

-- What a cloud earns in pen `key`: its rate, plus the ranch bonus when it sits
-- in the ranch of its own world (D39).
function Pens.penRate(ctx: Ctx, entry: any, key: any, level: number?): number
	local rate = Pens.rate(ctx, entry, level)
	local world = Pens.ranchOf(ctx.cfg, key)
	local def = world and type(entry) == "table" and ctx.cloudTypes[entry.type]
	if def and def.world == world and ctx.cfg.Ranch then
		rate *= 1 + ctx.cfg.Ranch.homeBonus
	end
	return rate
end

-- What a pen holds at `now`: its pending plus what it made since, up to the
-- hold. `key` is the pen's slot (for the ranch bonus; nil = a home pen).
function Pens.held(ctx: Ctx, data: any, pen: Pen, now: number, key: any): number
	local level = levelOf(data)
	local rate = Pens.penRate(ctx, data.clouds[pen.uid], key, level)
	local cap = rate * Pens.holdSeconds(ctx.cfg, level)
	local made = rate * math.max(0, now - pen.since)
	return math.min(cap, math.max(0, pen.pending) + made)
end

-- The pen a cloud sits in, or nil.
function Pens.slotOf(data: any, uid: string): string?
	for slot, pen in data.pens do
		if pen.uid == uid then
			return slot
		end
	end
	return nil
end

-- Every uid in a pen, as a set (trades and fusing skip these).
function Pens.penned(data: any): { [string]: boolean }
	local set = {}
	for _, pen in data.pens or {} do
		set[pen.uid] = true
	end
	return set
end

local function slotKey(ctx: Ctx, data: any, slot: any): string?
	if type(slot) == "string" and string.find(slot, ":", 1, true) then
		return if ranchOpen(ctx.cfg, data, slot) then slot else nil
	end
	local n = tonumber(slot)
	if not n or n ~= math.floor(n) or n < 1 or n > Pens.open(ctx, data) then
		return nil
	end
	return tostring(n)
end

-- Takes what a pen holds, whole Sunbeams only (the fraction stays). Returns
-- the amount; the caller adds it to the balance in the same update.
function Pens.collect(ctx: Ctx, data: any, slot: any, now: number): (number, string?)
	local key = slotKey(ctx, data, slot)
	local pen = key and data.pens[key]
	if not pen then
		return 0, "empty"
	end
	local held = Pens.held(ctx, data, pen, now, key)
	local paid = math.floor(held)
	pen.pending = held - paid
	pen.since = now
	return paid, nil
end

-- Puts cloud `uid` in pen `slot`. A cloud already in the slot leaves it (its
-- Sunbeams are collected first and returned). Returns ok, reason, collected.
function Pens.place(ctx: Ctx, data: any, slot: any, uid: any, now: number): (boolean, string?, number)
	local key = slotKey(ctx, data, slot)
	if not key then
		return false, "locked", 0
	end
	if type(uid) ~= "string" or not data.clouds[uid] then
		return false, "no_cloud", 0
	end
	if Pens.slotOf(data, uid) then
		return false, "in_pen", 0
	end
	local paid = 0
	if data.pens[key] then
		paid = Pens.collect(ctx, data, key, now)
	end
	data.pens[key] = { uid = uid, pending = 0, since = now }
	return true, nil, paid
end

-- Empties pen `slot`, collecting what it holds. Returns ok, reason, collected.
function Pens.clear(ctx: Ctx, data: any, slot: any, now: number): (boolean, string?, number)
	local key = slotKey(ctx, data, slot)
	-- a pen kept from an Extra Pen pass the player no longer has can still be emptied
	local n = tonumber(slot)
	if not key and n and n == math.floor(n) and n >= 1 and n <= ctx.cfg.MaxPens then
		key = tostring(n)
	elseif not key and Pens.ranchOf(ctx.cfg, slot) then
		key = slot -- a ranch pen can always be emptied
	end
	if not key or not data.pens[key] then
		return false, "empty", 0
	end
	local paid = Pens.collect(ctx, data, key, now)
	data.pens[key] = nil
	return true, nil, paid
end

-- A visitor's cheer (D31, replaces watering): adds `seconds` of the pen's rate
-- to what it holds (the hold still caps it). Returns ok, reason.
function Pens.cheer(ctx: Ctx, data: any, slot: any, seconds: number, now: number): (boolean, string?)
	local key = slotKey(ctx, data, slot)
	local pen = key and data.pens[key]
	if not pen then
		return false, "empty"
	end
	local rate = Pens.penRate(ctx, data.clouds[pen.uid], key, levelOf(data))
	if rate <= 0 then
		return false, "empty"
	end
	-- settle what it made so far, then add the cheer
	pen.pending = Pens.held(ctx, data, pen, now, key) + rate * seconds
	pen.since = now
	return true, nil
end

-- Sunbeams per second from every pen.
function Pens.totalRate(ctx: Ctx, data: any): number
	local total = 0
	for key, pen in data.pens do
		total += Pens.penRate(ctx, data.clouds[pen.uid], key, levelOf(data))
	end
	return total
end

-- The first empty open pen, or nil.
function Pens.firstEmpty(ctx: Ctx, data: any): string?
	for i = 1, Pens.open(ctx, data) do
		if not data.pens[tostring(i)] then
			return tostring(i)
		end
	end
	return nil
end

-- Loading: keeps only pens that are open, hold a cloud the player owns (each
-- cloud in one pen) and have sane numbers. A pen past the open count (an
-- island level went down) is dropped; its cloud stays in the collection.
-- Pass ownership isn't known while a save loads, so a pen the Extra Pen pass
-- opened is kept (`passPens`): it stays put if the pass is ever missing.
function Pens.clean(raw: any, ctx: Ctx, data: any, now: number, passPens: number?): { [string]: Pen }
	local out: { [string]: Pen } = {}
	if type(raw) ~= "table" then
		return out
	end
	local open = Pens.count(ctx.cfg, if type(data.island) == "table" then data.island.level else 1, passPens)
	local used = {}
	local keys = {}
	for i = 1, open do
		table.insert(keys, tostring(i))
	end
	-- D39: ranch pens in worlds this save has opened, in a fixed order
	local ranch = ctx.cfg.Ranch
	if ranch then
		for _, world in ranch.worlds do
			for n = 1, ranch.pens do
				local key = Pens.ranchKey(world, n)
				if ranchOpen(ctx.cfg, data, key) then
					table.insert(keys, key)
				end
			end
		end
	end
	for _, key in keys do
		local pen = raw[key]
		if
			type(pen) == "table"
			and type(pen.uid) == "string"
			and type(data.clouds) == "table"
			and data.clouds[pen.uid] ~= nil
			and not used[pen.uid]
		then
			used[pen.uid] = true
			local pending = if type(pen.pending) == "number" and pen.pending == pen.pending
				then pen.pending
				else 0
			local since = if type(pen.since) == "number" and pen.since == pen.since then pen.since else now
			out[key] = {
				uid = pen.uid,
				pending = math.clamp(pending, 0, 1e12),
				since = math.min(since, now), -- a clock from the future can't pay ahead
			}
		end
	end
	return out
end

return Pens

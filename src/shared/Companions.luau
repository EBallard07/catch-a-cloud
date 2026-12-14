--!strict
-- D43 companion pets: pure rules (tested with Lune). Who has earned which
-- companion, limited event windows, and which one follows you. Looks only:
-- nothing here touches rewards, catches or prices.

local Companions = {}

export type State = {
	owned: { [string]: boolean },
	equipped: string?,
	events: { [string]: number }, -- limited pet id -> catches in its world when you first played the event
}

function Companions.template(): State
	return { owned = {}, equipped = nil, events = {} }
end

local function count(t: any): number
	local n = 0
	for _, v in (if type(t) == "table" then t else {}) do
		if v then
			n += 1
		end
	end
	return n
end

-- All of a player's catches of clouds from `world` (or all catches if nil).
function Companions.catches(data: any, world: string?, cloudTypes: { [string]: any }): number
	local stats = type(data.stats) == "table" and type(data.stats.catches) == "table" and data.stats.catches
		or {}
	local n = 0
	for cloudType, c in stats do
		local ct = cloudTypes[cloudType]
		if type(c) == "number" and (world == nil or (ct and ct.world == world)) then
			n += c
		end
	end
	return n
end

-- Is the limited companion's event on at `now`? Permanent ones are always on.
function Companions.isOffered(pet: any, now: number): boolean
	local e = pet.event
	return e == nil or (now >= e.starts and now < e.ends)
end

-- How far along `id` is: have, need. Event goals count only catches made
-- since the player first played during the event.
function Companions.progress(cfg: any, data: any, id: string, cloudTypes: { [string]: any }): (number, number)
	local pet = cfg.List[id]
	if not pet then
		return 0, 1
	end
	local goal = pet.goal
	local have = 0
	local plaza = if type(data.plaza) == "table" then data.plaza else {}
	if goal.kind == "eggs" then
		have = count(plaza.eggs)
	elseif goal.kind == "worlds" then
		have = count(data.worlds)
	elseif goal.kind == "level" then
		have = type(data.island) == "table" and tonumber(data.island.level) or 1
	elseif goal.kind == "book" then
		have = count(data.book)
	elseif goal.kind == "catches" then
		have = Companions.catches(data, nil, cloudTypes)
	elseif goal.kind == "obby" then
		have = if plaza.obby == true then 1 else 0
	elseif goal.kind == "event" then
		local state = data.companions
		local base = state and state.events and state.events[id]
		if type(base) == "number" then
			have = math.max(0, Companions.catches(data, goal.world, cloudTypes) - base)
		end
	end
	return math.min(have, goal.n), goal.n
end

-- Starts event counting for offered limited pets and grants every companion
-- whose goal is done. Returns the ids newly earned.
function Companions.tick(cfg: any, data: any, now: number, cloudTypes: { [string]: any }): { string }
	local state: State = data.companions
	local earned = {}
	for _, id in cfg.Order do
		local pet = cfg.List[id]
		if pet and not state.owned[id] then
			local offered = Companions.isOffered(pet, now)
			if pet.goal.kind == "event" then
				if offered and state.events[id] == nil then
					state.events[id] = Companions.catches(data, pet.goal.world, cloudTypes)
				elseif not offered then
					-- the event ended: the next time it runs, counting starts over
					state.events[id] = nil
				end
			end
			if offered then
				local have, need = Companions.progress(cfg, data, id, cloudTypes)
				if have >= need then
					state.owned[id] = true
					state.events[id] = nil
					table.insert(earned, id)
				end
			end
		end
	end
	return earned
end

-- Would tick change anything? Lets the server skip a save write (and a view
-- send) on the quiet checks, which are nearly all of them.
function Companions.pending(cfg: any, data: any, now: number, cloudTypes: { [string]: any }): boolean
	local state: State = data.companions
	for _, id in cfg.Order do
		local pet = cfg.List[id]
		if pet and not state.owned[id] then
			local offered = Companions.isOffered(pet, now)
			if pet.goal.kind == "event" and offered ~= (state.events[id] ~= nil) then
				return true
			end
			if offered then
				local have, need = Companions.progress(cfg, data, id, cloudTypes)
				if have >= need then
					return true
				end
			end
		end
	end
	return false
end

-- Picks which owned companion follows you (nil sends it home). Returns ok
-- and why not: "unknown" or "not_owned".
function Companions.equip(cfg: any, data: any, id: any): (boolean, string?)
	if id == nil then
		data.companions.equipped = nil
		return true, nil
	end
	if type(id) ~= "string" or not cfg.List[id] then
		return false, "unknown"
	end
	if not data.companions.owned[id] then
		return false, "not_owned"
	end
	data.companions.equipped = id
	return true, nil
end

-- Repairs a saved table: known ids only, the followed one owned, event
-- starts as whole non-negative numbers.
function Companions.clean(raw: any, cfg: any): State
	local out = Companions.template()
	if type(raw) ~= "table" then
		return out
	end
	if type(raw.owned) == "table" then
		for id, v in raw.owned do
			if v == true and cfg.List[id] then
				out.owned[id] = true
			end
		end
	end
	if type(raw.equipped) == "string" and out.owned[raw.equipped] then
		out.equipped = raw.equipped
	end
	if type(raw.events) == "table" then
		for id, n in raw.events do
			local pet = cfg.List[id]
			if pet and pet.event and type(n) == "number" and n >= 0 and n == n and n < math.huge then
				out.events[id] = math.floor(n)
			end
		end
	end
	return out
end

return Companions

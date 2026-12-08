--!strict
-- Sky Quest rules (D24, PLAN.md section 19). Pure Luau: the config and the
-- random numbers are passed in, so Lune can test every rule. The server
-- (QuestService) changes the saved list; the client (QuestUI) only reads it.
--
-- A saved quest is just { id, progress }. Its goal, reward and text come from
-- the config by id, so tuning applies to quests players already have.

local Quests = {}

export type Def = {
	id: string,
	event: string,
	cloudType: string?,
	variant: string?,
	world: string?, -- D25: offered only once the player has opened this Sky World
	goal: number,
	reward: number,
	text: string,
}
export type Config = { ActiveCount: number, Pool: { Def }, PenMinutes: number? }
export type Entry = { id: string, progress: number }
export type Info = { cloudType: string?, variant: string? }
export type Done = { id: string, reward: number }
-- may this player have this quest? (D25: world quests need the world open)
export type Eligible = (def: Def) -> boolean

function Quests.def(cfg: Config, id: any): Def?
	for _, def in cfg.Pool do
		if def.id == id then
			return def
		end
	end
	return nil
end

-- "Catch 6 clouds"
function Quests.describe(def: Def): string
	return (string.gsub(def.text, "%%d", tostring(def.goal)))
end

-- Drops unknown, repeated or (with `eligible`) not-allowed quests and keeps
-- progress a whole number below the goal. Returns a new list; the input is not changed.
function Quests.clean(cfg: Config, active: { any }, eligible: Eligible?): { Entry }
	local out: { Entry } = {}
	local seen = {}
	for _, entry in active do
		local def = type(entry) == "table" and Quests.def(cfg, entry.id) or nil
		if def and not seen[def.id] and #out < cfg.ActiveCount and (not eligible or eligible(def)) then
			seen[def.id] = true
			local progress = if type(entry.progress) == "number" and entry.progress == entry.progress
				then math.floor(entry.progress)
				else 0
			table.insert(out, { id = def.id, progress = math.clamp(progress, 0, def.goal - 1) })
		end
	end
	return out
end

-- Adds new quests until there are cfg.ActiveCount, never two of the same, and
-- not `avoid` (the one just finished) unless nothing else is left, and only
-- quests `eligible` allows. `roll` returns a random number in [0, 1). Changes
-- `active` in place.
function Quests.fill(cfg: Config, active: { Entry }, roll: () -> number, avoid: string?, eligible: Eligible?)
	while #active < cfg.ActiveCount do
		local open, fallback = {}, {}
		for _, def in cfg.Pool do
			local taken = false
			for _, entry in active do
				if entry.id == def.id then
					taken = true
					break
				end
			end
			if not taken and (not eligible or eligible(def)) then
				table.insert(if def.id == avoid then fallback else open, def.id)
			end
		end
		if #open == 0 then
			open = fallback
		end
		if #open == 0 then
			return -- the pool is smaller than ActiveCount
		end
		local index = math.clamp(math.floor(roll() * #open) + 1, 1, #open)
		table.insert(active, { id = open[index], progress = 0 })
	end
end

-- Does this event move this quest forward?
function Quests.matches(def: Def, event: string, info: Info?): boolean
	if def.event ~= event then
		return false
	end
	if def.cloudType and (not info or info.cloudType ~= def.cloudType) then
		return false
	end
	if def.variant and (not info or info.variant ~= def.variant) then
		return false
	end
	return true
end

-- Moves every matching quest forward by `amount`. Finished quests are removed
-- from `active` and returned with their reward, so each pays exactly once.
function Quests.apply(cfg: Config, active: { Entry }, event: string, info: Info?, amount: number): { Done }
	local done: { Done } = {}
	if amount <= 0 then
		return done
	end
	for i = #active, 1, -1 do
		local entry = active[i]
		local def = Quests.def(cfg, entry.id)
		if def and Quests.matches(def, event, info) then
			entry.progress += amount
			if entry.progress >= def.goal then
				table.remove(active, i)
				table.insert(done, 1, { id = def.id, reward = def.reward })
			end
		end
	end
	return done
end

-- What a finished quest pays (D31 S7): its listed reward, or PenMinutes of
-- the player's pen income if that is more, so quests stay worth doing as
-- pens grow. A bad rate reads as no pens.
function Quests.payout(cfg: Config, reward: number, penRate: any): number
	local rate = if type(penRate) == "number" and penRate == penRate and penRate > 0 then penRate else 0
	return math.max(reward, math.floor(rate * (cfg.PenMinutes or 0) * 60))
end

return Quests

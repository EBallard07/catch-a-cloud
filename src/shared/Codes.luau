--!strict
-- Limited-time codes (D28b, PLAN.md section 23): rules for redeeming a code.
-- The code list itself lives in ServerStorage/CodeList (never sent to
-- players); this module only decides. A code is case-insensitive, works
-- between its start and end time (UTC seconds), can be limited to low island
-- levels (to help new players), and each player redeems it once. Rewards are
-- Sunbeams, fluff and decor items, all things that can be earned for free.
-- Pure Luau: configs are passed in.

local Codes = {}

export type Reward = {
	sunbeams: number?,
	fluff: number?,
	decor: { [string]: number }?,
	items: { [string]: number }?, -- D28c shop collectables (never Robux ones)
}
export type Code = {
	code: string,
	starts: number, -- UTC seconds; 0 = always started
	ends: number, -- UTC seconds; 0 = never ends
	maxLevel: number?, -- only islands at or below this level may redeem
	reward: Reward,
}

local MAX_SAVED = 200 -- redeemed codes kept in a save
local MAX_LENGTH = 24

-- How a typed code is compared: trimmed, upper case, letters and digits only.
function Codes.normalize(typed: any): string?
	if type(typed) ~= "string" or #typed > 64 then
		return nil
	end
	local clean = typed:upper():gsub("[^%w]", "")
	if #clean == 0 or #clean > MAX_LENGTH then
		return nil
	end
	return clean
end

-- Finds the code in `list` that `typed` names, or nil.
function Codes.find(list: { Code }, typed: any): Code?
	local key = Codes.normalize(typed)
	if not key then
		return nil
	end
	for _, c in list do
		if Codes.normalize(c.code) == key then
			return c
		end
	end
	return nil
end

-- May this save redeem `typed` now? Returns the code, or nil and why:
-- "unknown", "not_yet", "expired", "used", "too_high" (island above maxLevel)
-- or "full" (the save has redeemed the most codes it can keep).
function Codes.check(data: any, list: { Code }, typed: any, now: number): (Code?, string?)
	local c = Codes.find(list, typed)
	if not c then
		return nil, "unknown"
	end
	if c.starts > 0 and now < c.starts then
		return nil, "not_yet"
	end
	if c.ends > 0 and now >= c.ends then
		return nil, "expired"
	end
	local key = Codes.normalize(c.code) :: string
	if data.codes[key] then
		return nil, "used"
	end
	if c.maxLevel and data.island.level > c.maxLevel then
		return nil, "too_high"
	end
	local n = 0
	for _ in data.codes do
		n += 1
	end
	if n >= MAX_SAVED then
		return nil, "full"
	end
	return c, nil
end

-- Pays the code's reward and marks it used. Call only after check passed.
-- Sunbeams and fluff stop at `maxBalance`; decor stops at `decorMax` each.
-- Unknown decor ids are skipped. Collectables go through `grantItem`, which
-- the caller supplies (it knows the shop rules); without it they are skipped.
function Codes.redeem(
	data: any,
	c: Code,
	maxBalance: number,
	decorItems: { [string]: any },
	decorMax: number,
	grantItem: ((data: any, id: string, count: number) -> ())?
)
	local r = c.reward
	if r.sunbeams and r.sunbeams > 0 then
		data.currency = math.min(maxBalance, data.currency + math.floor(r.sunbeams))
	end
	if r.fluff and r.fluff > 0 then
		data.fluff = math.min(maxBalance, data.fluff + math.floor(r.fluff))
	end
	for id, count in r.decor or {} do
		if decorItems[id] and count > 0 then
			local have = data.island.items[id] or 0
			data.island.items[id] = math.max(have, math.min(decorMax, have + math.floor(count)))
		end
	end
	if grantItem then
		for id, count in r.items or {} do
			if count > 0 then
				grantItem(data, id, count)
			end
		end
	end
	data.codes[Codes.normalize(c.code) :: string] = true
end

-- Repairs a save's redeemed codes: only normalized keys set to true, at most 200.
function Codes.clean(raw: any): { [string]: boolean }
	local out = {}
	local n = 0
	if type(raw) == "table" then
		for key, value in raw do
			if n < MAX_SAVED and value == true and Codes.normalize(key) == key then
				out[key] = true
				n += 1
			end
		end
	end
	return out
end

-- Checks a code list for mistakes a developer could make: duplicates, a
-- reward with nothing in it, an end before the start. Returns the problems.
-- `items` (optional) is CollectableConfig.Items, to check collectable rewards.
function Codes.audit(list: { Code }, decorItems: { [string]: any }, items: { [string]: any }?): { string }
	local problems = {}
	local seen = {}
	for i, c in list do
		local key = Codes.normalize(c.code)
		if not key then
			table.insert(problems, "code " .. i .. " has a bad name")
		elseif seen[key] then
			table.insert(problems, "code " .. key .. " is listed twice")
		else
			seen[key] = true
		end
		if c.ends > 0 and c.ends <= c.starts then
			table.insert(problems, "code " .. tostring(key) .. " ends before it starts")
		end
		local r = c.reward
		local gives = (r.sunbeams or 0) > 0 or (r.fluff or 0) > 0
		for id, count in r.decor or {} do
			if not decorItems[id] then
				table.insert(problems, "code " .. tostring(key) .. " gives unknown decor " .. id)
			elseif count > 0 then
				gives = true
			end
		end
		for id, count in r.items or {} do
			local item = items and items[id]
			if not item then
				table.insert(problems, "code " .. tostring(key) .. " gives unknown item " .. id)
			elseif item.robuxProduct then
				table.insert(problems, "code " .. tostring(key) .. " gives Robux item " .. id)
			elseif count > 0 then
				gives = true
			end
		end
		if not gives then
			table.insert(problems, "code " .. tostring(key) .. " gives nothing")
		end
	end
	return problems
end

return Codes

--!strict
-- Being kind to other islands (D27 S6, PLAN.md section 22): a visitor can water
-- each growing plot on someone else's island once a day (at most a few waters
-- a day in all) and give each island one Heart a day. This module keeps the
-- visitor's daily record, saved as `social`, and decides what is allowed. It
-- never touches the other player's save; SocialService does that. Days are UTC
-- day numbers (os.time() // 86400), so every server agrees when a day ends.
-- Pure Luau: the config is passed in.

local Social = {}

export type State = {
	day: number, -- the UTC day these counts belong to
	waters: number, -- waters given today, all islands together
	watered: { [string]: boolean }, -- "<ownerUserId>:<plot>" watered today
	hearts: { [string]: boolean }, -- "<ownerUserId>" given a Heart today
}

type Config = { MaxWatersPerDay: number, MaxHeartsPerDay: number }

local MAX_KEYS = 64 -- saved keys per map, so a save can never grow without bound
local MAX_KEY_LENGTH = 24

function Social.template(): State
	return { day = 0, waters = 0, watered = {}, hearts = {} }
end

function Social.today(now: number): number
	return now // 86400
end

-- Starts a fresh day's record if `today` is a new day.
function Social.rollDay(state: State, today: number)
	if state.day ~= today then
		state.day = today
		state.waters = 0
		state.watered = {}
		state.hearts = {}
	end
end

local function count(map: { [string]: boolean }): number
	local n = 0
	for _ in map do
		n += 1
	end
	return n
end

-- May this visitor water plot `plot` on `ownerId`'s island today? Never changes
-- `state` (it may be the live save). Returns true,
-- or false and why: "self" (your own island), "watered" (this plot, today) or
-- "tired" (today's waters are used up).
function Social.canWater(
	state: State,
	today: number,
	visitorId: number,
	ownerId: number,
	plot: number,
	cfg: Config
): (boolean, string?)
	if visitorId == ownerId then
		return false, "self"
	end
	if state.day ~= today then
		return true, nil -- a new day: nothing given yet
	end
	if state.watered[ownerId .. ":" .. plot] then
		return false, "watered"
	end
	if state.waters >= cfg.MaxWatersPerDay or count(state.watered) >= MAX_KEYS then
		return false, "tired"
	end
	return true, nil
end

function Social.recordWater(state: State, today: number, ownerId: number, plot: number)
	Social.rollDay(state, today)
	state.watered[ownerId .. ":" .. plot] = true
	state.waters += 1
end

-- May this visitor give `ownerId`'s island a Heart today? Reasons: "self",
-- "given" (already today) or "tired".
function Social.canHeart(
	state: State,
	today: number,
	visitorId: number,
	ownerId: number,
	cfg: Config
): (boolean, string?)
	if visitorId == ownerId then
		return false, "self"
	end
	if state.day ~= today then
		return true, nil
	end
	if state.hearts[tostring(ownerId)] then
		return false, "given"
	end
	if count(state.hearts) >= math.min(cfg.MaxHeartsPerDay, MAX_KEYS) then
		return false, "tired"
	end
	return true, nil
end

function Social.recordHeart(state: State, today: number, ownerId: number)
	Social.rollDay(state, today)
	state.hearts[tostring(ownerId)] = true
end

local function cleanMap(raw: any, pattern: string): { [string]: boolean }
	local out = {}
	local n = 0
	if type(raw) == "table" then
		for key, value in raw do
			if
				n < MAX_KEYS
				and type(key) == "string"
				and #key <= MAX_KEY_LENGTH
				and key:match(pattern)
				and value == true
			then
				out[key] = true
				n += 1
			end
		end
	end
	return out
end

-- Repairs a saved record; anything broken starts the day over, never fatal.
function Social.clean(raw: any): State
	local state = Social.template()
	if type(raw) ~= "table" then
		return state
	end
	local day, waters = raw.day, raw.waters
	if type(day) == "number" and day == math.floor(day) and day >= 0 then
		state.day = day
	end
	if type(waters) == "number" and waters == math.floor(waters) and waters >= 0 then
		state.waters = math.min(waters, 1000)
	end
	state.watered = cleanMap(raw.watered, "^%d+:%d+$")
	state.hearts = cleanMap(raw.hearts, "^%d+$")
	return state
end

return Social

--!strict
-- Sky island rules (D27 S5): levels, decor slots, the decor shop and the Island
-- Score. Each action checks everything first and only then changes the data,
-- so a refused action changes nothing. Pure Luau: configs are passed in.

local Island = {}

type Level = { sunbeams: number, fluff: number, catches: number, slots: number }
type Config = { MaxLevel: number, Levels: { Level }, LevelPoints: number, BookPoints: number }
type Item = { id: string, price: number, points: number }
type Decor = { Items: { [string]: Item }, MaxOwned: number }

export type State = {
	level: number,
	decor: { [string]: string }, -- slot number as a string -> item id
	items: { [string]: number }, -- item id -> how many owned (placed ones included)
	hearts: number,
}

function Island.template(): State
	return { level = 1, decor = {}, items = {}, hearts = 0 }
end

function Island.totalCatches(data: any): number
	local n = 0
	if type(data.stats) == "table" and type(data.stats.catches) == "table" then
		for _, c in data.stats.catches do
			if type(c) == "number" then
				n += c
			end
		end
	end
	return n
end

function Island.slots(cfg: Config, level: number): number
	local def = cfg.Levels[math.clamp(level, 1, cfg.MaxLevel)]
	return def.slots
end

-- What the next level needs, or nil at the top level.
function Island.nextLevel(cfg: Config, level: number): Level?
	if level >= cfg.MaxLevel then
		return nil
	end
	return cfg.Levels[level + 1]
end

-- Can this save grow its island? Returns true, or false and the first thing missing.
function Island.check(data: any, cfg: Config): (boolean, string?)
	local nextDef = Island.nextLevel(cfg, data.island.level)
	if not nextDef then
		return false, "max_level"
	end
	if Island.totalCatches(data) < nextDef.catches then
		return false, "catches"
	end
	if data.currency < nextDef.sunbeams then
		return false, "sunbeams"
	end
	if data.fluff < nextDef.fluff then
		return false, "fluff"
	end
	return true, nil
end

function Island.levelUp(data: any, cfg: Config): (boolean, string?)
	local ok, why = Island.check(data, cfg)
	if not ok then
		return false, why
	end
	local nextDef = cfg.Levels[data.island.level + 1]
	data.currency -= nextDef.sunbeams
	data.fluff -= nextDef.fluff
	data.island.level += 1
	return true, nil
end

-- How many of `itemId` sit in slots now.
local function placedCount(island: State, itemId: string): number
	local n = 0
	for _, id in island.decor do
		if id == itemId then
			n += 1
		end
	end
	return n
end
Island.placedCount = placedCount

function Island.buy(data: any, itemId: any, decor: Decor): (boolean, string?)
	local item = type(itemId) == "string" and decor.Items[itemId] or nil
	if not item then
		return false, "bad_item"
	end
	local owned = data.island.items[item.id] or 0
	if owned >= decor.MaxOwned then
		return false, "too_many"
	end
	if data.currency < item.price then
		return false, "sunbeams"
	end
	data.currency -= item.price
	data.island.items[item.id] = owned + 1
	return true, nil
end

-- Puts an owned item in a slot (replacing what was there), or clears the slot
-- when `itemId` is nil. A player can place each item as many times as they own it.
function Island.place(data: any, slot: any, itemId: any, cfg: Config, decor: Decor): (boolean, string?)
	local island: State = data.island
	if
		type(slot) ~= "number"
		or slot ~= math.floor(slot)
		or slot < 1
		or slot > Island.slots(cfg, island.level)
	then
		return false, "bad_slot"
	end
	local key = tostring(slot)
	if itemId == nil then
		if island.decor[key] == nil then
			return false, "empty"
		end
		island.decor[key] = nil
		return true, nil
	end
	if type(itemId) ~= "string" or not decor.Items[itemId] then
		return false, "bad_item"
	end
	if island.decor[key] == itemId then
		return false, "same"
	end
	if placedCount(island, itemId) >= (island.items[itemId] or 0) then
		return false, "none_left"
	end
	island.decor[key] = itemId
	return true, nil
end

function Island.decorPoints(island: State, decor: Decor): number
	local points = 0
	for _, id in island.decor do
		local item = decor.Items[id]
		if item then
			points += item.points
		end
	end
	return points
end

-- Island Score = level x LevelPoints + decor points + BookPoints per Cloud Book entry + Hearts.
function Island.score(data: any, cfg: Config, decor: Decor): number
	local entries = 0
	if type(data.book) == "table" then
		for _, n in data.book do
			if type(n) == "number" and n > 0 then
				entries += 1
			end
		end
	end
	local island: State = data.island
	return island.level * cfg.LevelPoints
		+ Island.decorPoints(island, decor)
		+ entries * cfg.BookPoints
		+ island.hearts
end

local function count(value: any, max: number): number
	if type(value) ~= "number" or value ~= value then
		return 0
	end
	return math.clamp(math.floor(value), 0, max)
end

-- Repairs a saved island: a bad level becomes 1, unknown items and slots above
-- the level's count are dropped, counts are clamped, and a slot never holds
-- more of an item than the player owns. Never a reason to reject a save.
function Island.clean(raw: any, cfg: Config, decor: Decor): State
	local island = Island.template()
	if type(raw) ~= "table" then
		return island
	end
	island.level = math.max(1, count(raw.level, cfg.MaxLevel))
	island.hearts = count(raw.hearts, 1e9)
	if type(raw.items) == "table" then
		for id, n in raw.items do
			if type(id) == "string" and decor.Items[id] then
				local c = count(n, decor.MaxOwned)
				if c > 0 then
					island.items[id] = c
				end
			end
		end
	end
	if type(raw.decor) == "table" then
		local slots = Island.slots(cfg, island.level)
		for key, id in raw.decor do
			local n = tonumber(key)
			if
				type(key) == "string"
				and n
				and n == math.floor(n)
				and n >= 1
				and n <= slots
				and type(id) == "string"
				and decor.Items[id]
				and placedCount(island, id) < (island.items[id] or 0)
			then
				island.decor[tostring(n)] = id
			end
		end
	end
	return island
end

return Island

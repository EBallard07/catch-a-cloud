--!strict
-- Sky island rules (D27 S5): levels, decor slots, the decor shop and the Island
-- Score. Each action checks everything first and only then changes the data,
-- so a refused action changes nothing. Pure Luau: configs are passed in.

local Island = {}

type Level = { sunbeams: number, fluff: number, catches: number, slots: number }
type Config = {
	MaxLevel: number,
	Levels: { Level },
	LevelPoints: number,
	BookPoints: number,
}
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

export type Building = { level: number, id: string, name: string, icon: string, text: string }

-- D37: the building a level builds, or nil (level 1 builds none).
function Island.buildingAt(cfg: any, level: number): Building?
	for _, b in cfg.Buildings or {} do
		if b.level == level then
			return b
		end
	end
	return nil
end

-- D37: has an island at `level` built building `id`? (Unknown ids: no.)
function Island.has(cfg: any, level: any, id: string): boolean
	if type(level) ~= "number" then
		return false
	end
	for _, b in cfg.Buildings or {} do
		if b.id == id then
			return level >= b.level
		end
	end
	return false
end

-- D37: every building an island at `level` has, lowest level first.
function Island.buildings(cfg: any, level: number): { Building }
	local out = {}
	for _, b in cfg.Buildings or {} do
		if level >= b.level then
			table.insert(out, b)
		end
	end
	table.sort(out, function(a, b)
		return a.level < b.level
	end)
	return out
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

-- Where decor slot `n` sits, as studs outward (away from the shared island)
-- and to the right, from the home island's top centre (D27 S5). Slots 1 and 2
-- are the back corners of the home top, beside the spawn pad and clear of the
-- six plots. D49: the rest are dealt in turn to five gardens, the castle
-- courtyard (`cfg.Courtyard`) and one per lobe (`cfg.Lobes`). Returns also the
-- garden: 0 the home top, 1 the courtyard, 2 and up each lobe.
function Island.slotOffset(cfg: any, n: number): (number, number, number)
	if n <= 2 then
		return -7, if n == 1 then -12 else 12, 0
	end
	local court = cfg.Courtyard or {}
	local lobes = cfg.Lobes or {}
	local gardens = 1 + #lobes
	local i = n - 3 -- 0-based past the top
	local garden = i % gardens -- 0 the courtyard, k the k-th lobe
	local nth = i // gardens + 1 -- this slot's place in its garden
	local perLobe = cfg.GardenSlots or 4
	-- once the lobes are full, the rest go to the courtyard
	if garden > 0 and nth > perLobe then
		local extra = i - gardens * perLobe
		garden = 0
		nth = perLobe + 1 + extra
	end
	if garden == 0 then
		local spot = court[nth] or court[#court] or { angle = 0, d = 26 }
		local a = math.rad(spot.angle)
		return spot.d * math.cos(a), spot.d * math.sin(a), 1
	end
	local lobe = lobes[garden]
	local la = math.rad(lobe.angle)
	local cx, cy = lobe.d * math.cos(la), lobe.d * math.sin(la)
	local around = la + math.rad(45 + (nth - 1) * 90)
	local r = cfg.GardenRadius or 20
	return cx + r * math.cos(around), cy + r * math.sin(around), 1 + garden
end

-- How much bigger decor is drawn at slot `n` (D49: decor in the lobe
-- gardens is bigger; the home top and the castle courtyard keep size 1).
function Island.slotScale(cfg: any, n: number): number
	local _, _, garden = Island.slotOffset(cfg, n)
	return if garden >= 2 then (cfg.DecorScale or 1) else 1
end

-- The lowest empty slot this level has, or nil when every slot is full.
function Island.firstEmptySlot(island: State, cfg: Config): number?
	for n = 1, Island.slots(cfg, island.level) do
		if island.decor[tostring(n)] == nil then
			return n
		end
	end
	return nil
end

-- Which caught clouds float round the island: the player's most caught Cloud
-- Book entries, most first (ties by name, so every server agrees), at most `max`.
function Island.floatingClouds(data: any, max: number): { { cloudType: string, variant: string } }
	local entries = {}
	if type(data.book) == "table" then
		for key, n in data.book do
			if type(key) == "string" and type(n) == "number" and n > 0 then
				local cloudType, variant = key:match("^(%w+):(%w+)$")
				if cloudType and variant then
					table.insert(entries, { key = key, n = n, cloudType = cloudType, variant = variant })
				end
			end
		end
	end
	table.sort(entries, function(a, b)
		if a.n ~= b.n then
			return a.n > b.n
		end
		return a.key < b.key
	end)
	local out = {}
	for i = 1, math.min(max, #entries) do
		out[i] = { cloudType = entries[i].cloudType, variant = entries[i].variant }
	end
	return out
end

-- Island Score = level x LevelPoints + decor points + BookPoints per Cloud Book entry + Hearts,
-- plus `extra` (D48: the castle styles a save has, from Kingdom.points).
function Island.score(data: any, cfg: Config, decor: Decor, extra: number?): number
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
		+ (extra or 0)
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
function Island.clean(raw: any, cfg: Config, decor: Decor, room: number?): State
	local island = Island.template()
	if type(raw) ~= "table" then
		return island
	end
	island.level = math.max(1, count(raw.level, cfg.MaxLevel))
	island.hearts = count(raw.hearts, 1e9)
	if type(raw.items) == "table" then
		for id, n in raw.items do
			if type(id) == "string" and decor.Items[id] then
				local c = count(n, decor.MaxOwned + (room or 0)) -- room: refunded trades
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

-- The land of a home island as circles (D38): the round core, then each lobe.
-- `ox`, `oz` is the island's outward line (away from its spawn); lobe angles
-- turn from it toward the right (-oz, ox). Used for roaming clouds and scenery.
function Island.landSpots(
	cfg: { FullRadius: number, Lobes: { { angle: number, d: number, radius: number } } },
	x: number,
	y: number,
	z: number,
	ox: number,
	oz: number
): { { x: number, y: number, z: number, r: number } }
	local spots = { { x = x, y = y, z = z, r = cfg.FullRadius } }
	local rx, rz = -oz, ox
	for _, lobe in cfg.Lobes do
		local a = math.rad(lobe.angle)
		local dx = ox * math.cos(a) + rx * math.sin(a)
		local dz = oz * math.cos(a) + rz * math.sin(a)
		table.insert(spots, { x = x + dx * lobe.d, y = y, z = z + dz * lobe.d, r = lobe.radius })
	end
	return spots
end

return Island

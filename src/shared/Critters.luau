--!strict
-- Critter hunt rules (D25 slice B, PLAN.md section 20). Pure Luau: the config
-- is passed in, so Lune can test every rule. CritterService changes the save;
-- CritterController and StickerUI only read it.

local Critters = {}

export type Def = { id: string, world: string }
export type Config = { List: { Def }, FirstFindReward: number, IslandReward: number }

function Critters.def(cfg: Config, id: any): Def?
	if type(id) ~= "string" then
		return nil
	end
	for _, def in cfg.List do
		if def.id == id then
			return def
		end
	end
	return nil
end

-- The critter ids hiding on one island, in config order.
function Critters.inWorld(cfg: Config, worldId: string): { string }
	local ids = {}
	for _, def in cfg.List do
		if def.world == worldId then
			table.insert(ids, def.id)
		end
	end
	return ids
end

-- How many of an island's critters are found, and how many it has.
function Critters.count(cfg: Config, found: { [string]: boolean }, worldId: string): (number, number)
	local n, total = 0, 0
	for _, id in Critters.inWorld(cfg, worldId) do
		total += 1
		if found[id] then
			n += 1
		end
	end
	return n, total
end

-- Keeps only known critter ids. Returns a new set; the input is not changed.
function Critters.clean(cfg: Config, found: any): { [string]: boolean }
	local out = {}
	if type(found) == "table" then
		for id, value in found do
			if value == true and Critters.def(cfg, id) then
				out[id] = true
			end
		end
	end
	return out
end

-- Marks a critter found. Returns ok, then a reason ("unknown" | "already") or
-- the Sunbeams it is worth and whether it finished its island. Sunbeams are
-- paid by the caller, which applies the balance cap.
function Critters.find(
	cfg: Config,
	data: { critters: { [string]: boolean } },
	id: any
): (boolean, string?, number, boolean)
	local def = Critters.def(cfg, id)
	if not def then
		return false, "unknown", 0, false
	end
	if data.critters[def.id] then
		return false, "already", 0, false
	end
	data.critters[def.id] = true
	local n, total = Critters.count(cfg, data.critters, def.world)
	local islandDone = n == total
	local reward = cfg.FirstFindReward + (if islandDone then cfg.IslandReward else 0)
	return true, nil, reward, islandDone
end

return Critters

--!strict
-- Tow rules (D31 S4, PLAN.md section 26). Pure Luau so Lune can test them.
-- A tow list is only in server memory: the clouds are already saved in the
-- collection, so leaving the game, a crash or a lost tow loses nothing.

local Pens = if script then require(script.Parent.Pens) else require("./Pens")
local Rarity = if script then require(script.Parent.Rarity) else require("./Rarity")

local Tow = {}

export type Config = {
	Max: number,
	SlowFrom: string,
	SlowFactor: number,
	DockRange: number,
	DockHeight: number,
}

-- Adds `uid` to the tow list if there is room. Returns whether it was added.
-- `max` (D53 Tow Rope) replaces cfg.Max when given.
function Tow.add(cfg: Config, list: { string }, uid: any, max: number?): boolean
	local room = if type(max) == "number" then max else cfg.Max
	if type(uid) ~= "string" or #list >= room or table.find(list, uid) then
		return false
	end
	table.insert(list, uid)
	return true
end

-- Drops tows whose cloud is gone (traded, gifted) or already in a pen (placed
-- by hand). Returns whether anything was dropped.
function Tow.prune(data: any, list: { string }): boolean
	local changed = false
	for i = #list, 1, -1 do
		local uid = list[i]
		if not data.clouds[uid] or Pens.slotOf(data, uid) then
			table.remove(list, i)
			changed = true
		end
	end
	return changed
end

-- Arriving home: each towed cloud, in the order caught, goes into the first
-- empty open pen. The list is emptied; clouds that found no pen simply wait
-- in the collection. Returns { uid = slot } for each docked cloud, and how
-- many found no pen.
function Tow.dock(ctx: Pens.Ctx, data: any, list: { string }, now: number): ({ [string]: string }, number)
	Tow.prune(data, list)
	local docked: { [string]: string } = {}
	local left = 0
	for _, uid in list do
		local slot = Pens.firstEmpty(ctx, data)
		if slot and Pens.place(ctx, data, slot, uid, now) then
			docked[uid] = slot
		else
			left += 1
		end
	end
	table.clear(list)
	return docked, left
end

-- Walk speed factor while towing: slower if any towed cloud is SlowFrom or up.
function Tow.speed(cfg: Config, rarity: Rarity.Config, data: any, list: { string }): number
	local slowRank = Rarity.rank(rarity, cfg.SlowFrom)
	for _, uid in list do
		local entry = data.clouds[uid]
		if entry and Rarity.rank(rarity, entry.tier) >= slowRank then
			return cfg.SlowFactor
		end
	end
	return 1
end

-- Whether a position is home: within DockRange (flat) of the island centre
-- and DockHeight above or below its top.
-- Takes Vector3s or plain { X, Y, Z } tables (Lune tests).
type Point = { X: number, Y: number, Z: number }
function Tow.atHome(cfg: Config, center: Point, pos: Point): boolean
	local dx, dz = pos.X - center.X, pos.Z - center.Z
	local flat = math.sqrt(dx * dx + dz * dz)
	return flat <= cfg.DockRange and math.abs(pos.Y - center.Y) <= cfg.DockHeight
end

return Tow

--!strict
-- Shop rules (D28c, PLAN.md section 23): buying, equipping and what worn items
-- do. Pure Luau: configs are passed in, so every rule is tested in Lune.
--
-- Save shape (`data.shop`): owned { [itemId] = count }, equipped { [slot] =
-- itemId }, receipts { purchaseId } (Robux receipts already granted, newest
-- last, so a receipt is never paid twice).

local Collectables = {}

export type Shop = {
	owned: { [string]: number },
	equipped: { [string]: string },
	receipts: { string },
}

export type Effects = {
	walkSpeed: number,
	jumpBoost: number, -- 0.15 = 15 % higher jumps
	glideFall: number?, -- nil = no glide
	trail: string?,
	aura: string?,
	hat: string?,
	face: string?,
	back: string?,
	neck: string?,
}

local MAX_RECEIPTS = 50
-- Slots drawn on the character (D44 adds face, back and neck).
local LOOK_SLOTS = { "trail", "aura", "hat", "face", "back", "neck" }

Collectables.LookSlots = LOOK_SLOTS

function Collectables.template(): Shop
	return { owned = {}, equipped = {}, receipts = {} }
end

-- May this save buy `item` with Sunbeams now? Returns true, or false and why:
-- "unknown", "not_sold" (a storm prize), "robux" (sold for Robux only), "max" (owns the most it can),
-- "full" (pet, but the cloud collection is full), "sunbeams" or "fluff".
function Collectables.canBuy(
	data: any,
	item: any,
	cfg: any,
	cloudCount: number,
	cloudCap: number
): (boolean, string?)
	if type(item) ~= "table" or cfg.Items[item.id] ~= item then
		return false, "unknown"
	end
	if item.stormOnly or item.supporterOnly or item.prize then
		return false, "not_sold"
	end
	if not item.sunbeams then
		return false, "robux"
	end
	if item.kind == "Pet" then
		if cloudCount >= cloudCap then
			return false, "full"
		end
	elseif (data.shop.owned[item.id] or 0) >= cfg.MaxOwned then
		return false, "max"
	end
	if data.currency < item.sunbeams then
		return false, "sunbeams"
	end
	if data.fluff < (item.fluff or 0) then
		return false, "fluff"
	end
	return true, nil
end

-- Gives `count` of `item` (a purchase, a code, a Robux receipt, a dev unlock).
-- Pets become clouds through `addCloud`; everything else is counted, capped
-- at MaxOwned. Returns how many were actually given.
function Collectables.grant(
	data: any,
	item: any,
	count: number,
	cfg: any,
	addCloud: (
		data: any,
		cloudType: string,
		now: number,
		cap: number,
		variant: string?
	) -> string?,
	now: number,
	cloudCap: number
): number
	count = math.floor(count)
	if count <= 0 then
		return 0
	end
	if item.kind == "Pet" then
		local given = 0
		for _ = 1, count do
			if addCloud(data, item.cloud.type, now, cloudCap, item.cloud.variant) then
				given += 1
			end
		end
		return given
	end
	local have = data.shop.owned[item.id] or 0
	local after = math.max(have, math.min(cfg.MaxOwned, have + count))
	data.shop.owned[item.id] = after
	return after - have
end

-- Pays for and gives one `item`. Call only after canBuy passed.
function Collectables.buy(
	data: any,
	item: any,
	cfg: any,
	addCloud: any,
	now: number,
	cloudCap: number
): boolean
	if Collectables.grant(data, item, 1, cfg, addCloud, now, cloudCap) < 1 then
		return false
	end
	data.currency -= item.sunbeams
	data.fluff -= item.fluff or 0
	return true
end

-- Wears an owned item in its slot (replacing what was there). Returns false
-- and why: "unknown", "not_owned" or "no_slot" (pets are picked in Pets).
function Collectables.equip(data: any, id: any, cfg: any): (boolean, string?)
	local item = if type(id) == "string" then cfg.Items[id] else nil
	if not item then
		return false, "unknown"
	end
	if not item.slot then
		return false, "no_slot"
	end
	if (data.shop.owned[id] or 0) < 1 then
		return false, "not_owned"
	end
	data.shop.equipped[item.slot] = id
	return true, nil
end

-- Takes off whatever is in `slot`. Returns false for a slot that doesn't exist.
function Collectables.unequip(data: any, slot: any, cfg: any): boolean
	if type(slot) ~= "string" or not table.find(cfg.Slots, slot) then
		return false
	end
	data.shop.equipped[slot] = nil
	return true
end

-- What the worn items do, capped to the small edge whatever the config says.
function Collectables.effects(data: any, cfg: any): Effects
	local out: Effects = { walkSpeed = cfg.BaseWalkSpeed, jumpBoost = 0 }
	for slot, id in data.shop.equipped do
		local item = cfg.Items[id]
		local e = item and item.effect
		if e then
			if e.walkSpeed then
				out.walkSpeed = math.max(out.walkSpeed, e.walkSpeed)
			end
			if e.jump then
				out.jumpBoost = math.max(out.jumpBoost, e.jump)
			end
			if e.glideFall then
				out.glideFall = e.glideFall
			end
		end
		if table.find(LOOK_SLOTS, slot) then
			(out :: any)[slot] = id
		end
	end
	out.walkSpeed = math.clamp(out.walkSpeed, cfg.BaseWalkSpeed, cfg.MaxWalkSpeed)
	out.jumpBoost = math.clamp(out.jumpBoost, 0, cfg.MaxJumpBoost)
	if out.glideFall then
		out.glideFall = math.clamp(out.glideFall, -math.huge, cfg.MinGlideFall)
	end
	return out
end

-- Remembers a Robux receipt. Returns false if it was already granted.
function Collectables.recordReceipt(data: any, purchaseId: string): boolean
	if table.find(data.shop.receipts, purchaseId) then
		return false
	end
	table.insert(data.shop.receipts, purchaseId)
	while #data.shop.receipts > MAX_RECEIPTS do
		table.remove(data.shop.receipts, 1)
	end
	return true
end

-- Repairs a save's shop: known items only, whole counts 1..MaxOwned (plus
-- `room`, for refunded trades), worn
-- items owned and in their own slot, receipts as strings (newest 50).
function Collectables.clean(raw: any, cfg: any, room: number?): Shop
	local out = Collectables.template()
	if type(raw) ~= "table" then
		return out
	end
	if type(raw.owned) == "table" then
		for id, n in raw.owned do
			local item = cfg.Items[id]
			if item and item.kind ~= "Pet" and type(n) == "number" and n >= 1 then
				out.owned[id] = math.min(cfg.MaxOwned + (room or 0), math.floor(n))
			end
		end
	end
	if type(raw.equipped) == "table" then
		for _, id in raw.equipped do
			local item = if type(id) == "string" then cfg.Items[id] else nil
			-- D45: an item worn in an old slot ("movement") moves to its own slot
			if item and item.slot and out.owned[id] then
				out.equipped[item.slot] = id
			end
		end
	end
	if type(raw.receipts) == "table" then
		for _, r in raw.receipts do
			if type(r) == "string" and #r <= 64 then
				table.insert(out.receipts, r)
			end
		end
		while #out.receipts > MAX_RECEIPTS do
			table.remove(out.receipts, 1)
		end
	end
	return out
end

-- Items of one kind in shop order.
function Collectables.ofKind(cfg: any, kind: string): { any }
	local list = {}
	for _, item in cfg.Items do
		if item.kind == kind then
			table.insert(list, item)
		end
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end

-- D44: the owned items worn in `slots` (an Inventory tab), sorted by slot
-- then shop order. `owned` is the save's shop.owned (id -> count).
function Collectables.ownedIn(cfg: any, owned: { [string]: number }?, slots: { string }): { any }
	local list = {}
	for id, n in owned or {} do
		local item = cfg.Items[id]
		if item and item.slot and table.find(slots, item.slot) and type(n) == "number" and n >= 1 then
			table.insert(list, item)
		end
	end
	table.sort(list, function(a, b)
		local sa, sb = table.find(slots, a.slot) or 0, table.find(slots, b.slot) or 0
		if sa ~= sb then
			return sa < sb
		end
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.id < b.id
	end)
	return list
end

return Collectables

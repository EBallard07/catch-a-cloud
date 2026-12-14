--!strict
-- Gifts and trades between two saves (D28d, PLAN.md sections 22 and 23).
-- Two saves can't be written in one step, so a hand-off is durable and
-- two-phase instead (never called "atomic"):
--   prepare: the giver's items leave their save and wait in
--            outbox[id] = { to, kind, bundle }; the save is written.
--   commit:  (trades) a record Transfer_<id> becomes "committed".
--   send:    the bundle is messaged to the receiver's profile, which keeps it
--            even if they leave; the outbox entry is then removed.
--   receive: the receiver adds the bundle once (`received` remembers ids).
-- If a server stops anywhere, the next load of the giver's save recovers:
-- committed or gift -> send again (receive ignores repeats); not committed ->
-- the items go back. So nothing is lost or copied.
-- Pure Luau: this module makes every decision; the server only does the I/O.

local Transfer = {}

export type CloudCopy = { type: string, variant: string?, tier: string?, lucky: boolean?, size: string? } -- tier: D31, nil = Common; lucky: D7; size: D52, nil = Little
export type Bundle = { clouds: { CloudCopy }, decor: { [string]: number }, items: { [string]: number } }
export type Offer = { clouds: { string }, decor: { [string]: number }, items: { [string]: number } }
export type Entry = { to: number, kind: string, at: number, bundle: Bundle }

-- What the rules need from config (DataSchema and the services pass it in).
export type Config = {
	decorItems: { [string]: any },
	decorMax: number,
	items: { [string]: any }, -- CollectableConfig.Items
	itemMax: number,
	cloudTypes: { [string]: any }, -- valid cloud type ids
	variants: { [string]: any }, -- valid rare variants (Normal is nil)
	tiers: { [string]: any }?, -- valid rarity tiers (D31); nil tier = the lowest
	sizes: { [string]: any }?, -- valid cloud sizes (D52); nil size = the smallest
	plainSize: string?, -- the smallest size, never saved
}

-- A cloud's stack key, "Sunny:Golden:Epic" (D31). Clients offer clouds by this
-- key, so tiers of one kind never mix. A cloud with no tier is Common.
-- D52: a cloud bigger than Little adds its size, "Sunny:Golden:Epic:Giant",
-- so sizes never mix either and every older key still means a Little cloud.
function Transfer.stackKey(c: any): string
	local key = c.type .. ":" .. (c.variant or "Normal") .. ":" .. (c.tier or "Common")
	return if type(c.size) == "string" then key .. ":" .. c.size else key
end

-- The parts of a stack key: type, variant ("Normal" for none), tier, size
-- (nil for Little). Nil if the key is malformed.
function Transfer.parseStack(stack: any): (string?, string?, string?, string?)
	if type(stack) ~= "string" or #stack > 64 then
		return nil, nil, nil, nil
	end
	local t, v, r = string.match(stack, "^(%w+):(%w+):(%w+)$")
	if t then
		return t, v, r, nil
	end
	local t4, v4, r4, s4 = string.match(stack, "^(%w+):(%w+):(%w+):(%w+)$")
	return t4, v4, r4, s4
end

-- Older clients send "Sunny:Golden"; that means the Common one, never a rarer one.
local function asStack(kind: string): string
	return if string.match(kind, "^%w+:%w+$") then kind .. ":Common" else kind
end

Transfer.MAX_CLOUDS = 4 -- per side
Transfer.MAX_KINDS = 4 -- decor kinds and collectable kinds, per side
Transfer.MAX_EACH = 10 -- of one decor or collectable, per side
Transfer.MAX_OUTBOX = 20
Transfer.MAX_RECEIVED = 200
Transfer.ROOM = 40 -- receiving may go this far past the collection cap, so nothing is lost
-- A refund gives everything back even past a cap (the sender may have filled
-- the freed space meanwhile); saves keep up to this much past an item cap.
Transfer.REFUND_ROOM = Transfer.MAX_OUTBOX * Transfer.MAX_EACH
-- Clouds: catching and receiving stop at cap + ROOM, and a trade only moves
-- clouds between the collection and the outbox (at most MAX_OUTBOX entries of
-- MAX_CLOUDS), so collection + outbox never passes cap + REFUND_CLOUDS and a
-- refund up to that ceiling always fits whole (Codex S9 review: no math.huge).
Transfer.REFUND_CLOUDS = Transfer.ROOM + Transfer.MAX_OUTBOX * Transfer.MAX_CLOUDS

function Transfer.emptyOffer(): Offer
	return { clouds = {}, decor = {}, items = {} }
end

local function kindsIn(t: { [string]: number }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

local function wholeCount(n: any): boolean
	return type(n) == "number" and n >= 1 and n <= Transfer.MAX_EACH and n == math.floor(n)
end

function Transfer.isEmpty(offer: Offer): boolean
	return #offer.clouds == 0 and next(offer.decor) == nil and next(offer.items) == nil
end

local function placed(island: any, id: string): number
	local n = 0
	for _, placedId in island.decor do
		if placedId == id then
			n += 1
		end
	end
	return n
end

-- May `data` hand over `offer`? Returns true, or false and why: "bad_offer",
-- "too_many", "no_cloud", "on_plot", "in_pen", "pet" (the last cloud of the kind set as
-- pet), "no_decor" (not enough unplaced), "no_item", "robux" (Robux items
-- never move) or "outbox_full".
function Transfer.checkOffer(
	data: any,
	offer: any,
	cfg: Config,
	away: { [string]: boolean }?
): (boolean, string?)
	if type(offer) ~= "table" or type(offer.clouds) ~= "table" then
		return false, "bad_offer"
	end
	if type(offer.decor) ~= "table" or type(offer.items) ~= "table" then
		return false, "bad_offer"
	end
	if #offer.clouds > Transfer.MAX_CLOUDS then
		return false, "too_many"
	end
	if kindsIn(offer.decor) > Transfer.MAX_KINDS or kindsIn(offer.items) > Transfer.MAX_KINDS then
		return false, "too_many"
	end
	local onPlot = {}
	for _, plot in data.plots do
		if plot.cloudUid then
			onPlot[plot.cloudUid] = true
		end
	end
	local inPen = {} -- D31: a cloud in a pen never leaves in a trade or gift
	for _, pen in data.pens or {} do
		inPen[pen.uid] = true
	end
	local seen = {}
	local petLeft = 0
	if data.pet then
		for _, cloud in data.clouds do
			if cloud.type .. ":" .. (cloud.variant or "Normal") == data.pet then
				petLeft += 1
			end
		end
	end
	for i, uid in offer.clouds do
		if type(i) ~= "number" or type(uid) ~= "string" or seen[uid] then
			return false, "bad_offer"
		end
		seen[uid] = true
		local cloud = data.clouds[uid]
		if not cloud then
			return false, "no_cloud"
		end
		if onPlot[uid] then
			return false, "on_plot"
		end
		if inPen[uid] then
			return false, "in_pen"
		end
		if away and away[uid] then
			return false, "borrowed" -- out on loan (D31 S5): it can't leave until it's home
		end
		if data.pet and cloud.type .. ":" .. (cloud.variant or "Normal") == data.pet then
			petLeft -= 1
			if petLeft < 1 then
				return false, "pet"
			end
		end
	end
	for id, n in offer.decor do
		if type(id) ~= "string" or not cfg.decorItems[id] or not wholeCount(n) then
			return false, "bad_offer"
		end
		if (data.island.items[id] or 0) - placed(data.island, id) < n then
			return false, "no_decor"
		end
	end
	for id, n in offer.items do
		local item = if type(id) == "string" then cfg.items[id] else nil
		if not item or item.kind == "Pet" or not wholeCount(n) then
			return false, "bad_offer"
		end
		if item.robuxProduct or item.supporterOnly then
			return false, "robux"
		end
		if (data.shop.owned[id] or 0) < n then
			return false, "no_item"
		end
	end
	if kindsIn(data.outbox) >= Transfer.MAX_OUTBOX then
		return false, "outbox_full"
	end
	return true, nil
end

-- Clients never see cloud uids, so they offer clouds by kind
-- ("Sunny:Golden"). Turns kinds into uids of clouds not on a plot, lowest uid
-- first. Returns nil and "no_cloud" if the save doesn't have enough.
function Transfer.pickClouds(data: any, kinds: any, away: { [string]: boolean }?): ({ string }?, string?)
	if type(kinds) ~= "table" or #kinds > Transfer.MAX_CLOUDS then
		return nil, "too_many"
	end
	local onPlot = {}
	for _, plot in data.plots do
		if plot.cloudUid then
			onPlot[plot.cloudUid] = true
		end
	end
	local inPen = {} -- D31: a cloud in a pen never leaves in a trade or gift
	for _, pen in data.pens or {} do
		inPen[pen.uid] = true
	end
	local uids = {}
	for uid in data.clouds do
		table.insert(uids, uid)
	end
	table.sort(uids, function(x, y)
		return (tonumber(x) or 0) < (tonumber(y) or 0)
	end)
	local used = {}
	local out = {}
	for _, kind in kinds do
		if type(kind) ~= "string" then
			return nil, "bad_offer"
		end
		local found = nil
		for _, uid in uids do
			local c = data.clouds[uid]
			if
				not used[uid]
				and not onPlot[uid]
				and not inPen[uid]
				and not (away and away[uid])
				and Transfer.stackKey(c) == asStack(kind)
			then
				found = uid
				break
			end
		end
		if not found then
			return nil, "no_cloud"
		end
		used[found] = true
		table.insert(out, found)
	end
	return out, nil
end

-- The offer as copies (what the other side would get). Call after checkOffer.
function Transfer.bundleOf(data: any, offer: Offer): Bundle
	local b: Bundle = { clouds = {}, decor = table.clone(offer.decor), items = table.clone(offer.items) }
	for _, uid in offer.clouds do
		local c = data.clouds[uid]
		table.insert(
			b.clouds,
			{ type = c.type, variant = c.variant, tier = c.tier, lucky = c.lucky, size = c.size }
		)
	end
	return b
end

-- Would `incoming` fit in `data` once `outgoing` (its own offer, or nil) has
-- left? Counts can't pass their caps, and receiving never trims, so a
-- transfer that doesn't fit must be refused before anything is prepared.
-- Returns true, or false and "decor_full" or "items_full". (Clouds are
-- checked by the caller against the collection cap.)
function Transfer.fits(data: any, incoming: Bundle, outgoing: Offer?, cfg: Config): (boolean, string?)
	for id, n in incoming.decor do
		local have = (data.island.items[id] or 0) - (if outgoing then outgoing.decor[id] or 0 else 0)
		if have + n > cfg.decorMax then
			return false, "decor_full"
		end
	end
	for id, n in incoming.items do
		local have = (data.shop.owned[id] or 0) - (if outgoing then outgoing.items[id] or 0 else 0)
		if have + n > cfg.itemMax then
			return false, "items_full"
		end
	end
	return true, nil
end

-- How many clouds a bundle brings.
function Transfer.cloudsIn(b: Bundle): number
	return #b.clouds
end

-- Prepare: moves the offer out of `data` into outbox[id]. Call only after
-- checkOffer passed, in the same update. Returns the entry.
function Transfer.take(data: any, offer: Offer, id: string, to: number, kind: string, now: number): Entry
	local bundle = Transfer.bundleOf(data, offer)
	for _, uid in offer.clouds do
		data.clouds[uid] = nil
	end
	for itemId, n in offer.decor do
		local left = (data.island.items[itemId] or 0) - n
		data.island.items[itemId] = if left > 0 then left else nil
	end
	for itemId, n in offer.items do
		local left = (data.shop.owned[itemId] or 0) - n
		data.shop.owned[itemId] = if left > 0 then left else nil
		if left <= 0 then
			for slot, worn in data.shop.equipped do
				if worn == itemId then
					data.shop.equipped[slot] = nil
				end
			end
		end
	end
	local entry: Entry = { to = to, kind = kind, at = now, bundle = bundle }
	data.outbox[id] = entry
	return entry
end

-- Adds `n` to `have` up to `max`, never taking away what is already over it.
function Transfer.capAdd(have: number, n: number, max: number): number
	return math.max(have, math.min(max, have + n))
end

-- Adds a bundle's contents to `data` (receiving, or getting items back).
-- Receiving: counts stop at their caps (Transfer.fits checked first) and
-- clouds may go Transfer.ROOM past `cap`. A refund (`refund` true) is never
-- trimmed: it gives back what the player owned before.
function Transfer.add(
	data: any,
	b: Bundle,
	cfg: Config,
	addCloud: (any, string, number, number, string?, string?, boolean?, string?) -> string?,
	now: number,
	cap: number,
	refund: boolean?
)
	local cloudCap = if refund then cap + Transfer.REFUND_CLOUDS else cap + Transfer.ROOM
	local room = if refund then Transfer.REFUND_ROOM else 0
	for _, c in b.clouds do
		addCloud(data, c.type, now, cloudCap, c.variant, c.tier, c.lucky, c.size)
	end
	for id, n in b.decor do
		data.island.items[id] = Transfer.capAdd(data.island.items[id] or 0, n, cfg.decorMax + room)
	end
	for id, n in b.items do
		data.shop.owned[id] = Transfer.capAdd(data.shop.owned[id] or 0, n, cfg.itemMax + room)
	end
end

-- Receive: adds the bundle once per transfer id. False if already received.
function Transfer.receive(
	data: any,
	id: string,
	b: Bundle,
	cfg: Config,
	addCloud: any,
	now: number,
	cap: number
): boolean
	if table.find(data.received, id) then
		return false
	end
	Transfer.add(data, b, cfg, addCloud, now, cap)
	table.insert(data.received, id)
	while #data.received > Transfer.MAX_RECEIVED do
		table.remove(data.received, 1)
	end
	return true
end

-- Gives an outbox entry back to its owner and removes it. False if missing.
function Transfer.refund(data: any, id: string, cfg: Config, addCloud: any, now: number, cap: number): boolean
	local entry = data.outbox[id]
	if not entry then
		return false
	end
	data.outbox[id] = nil
	Transfer.add(data, entry.bundle, cfg, addCloud, now, cap, true)
	return true
end

-- What recovery does with an outbox entry, given the trade record's state
-- (nil = no record): "send" (gift, or a committed trade), "refund" (aborted
-- trade) or "abort" (no record yet: write "aborted" unless committed, then
-- ask again with the state that was written).
function Transfer.recovery(entry: Entry, record: string?): string
	if entry.kind == "gift" then
		return "send"
	end
	if record == "committed" then
		return "send"
	elseif record == "aborted" then
		return "refund"
	end
	return "abort"
end

-- The commit step for the record: committed unless already aborted.
function Transfer.commitState(current: string?): string
	return if current == "aborted" then "aborted" else "committed"
end

-- The abort step for the record: aborted unless already committed.
function Transfer.abortState(current: string?): string
	return if current == "committed" then "committed" else "aborted"
end

-- A bundle from a save or a message, repaired: only known things, whole
-- counts. Returns nil if nothing usable is left.
function Transfer.cleanBundle(raw: any, cfg: Config): Bundle?
	if type(raw) ~= "table" then
		return nil
	end
	local b: Bundle = { clouds = {}, decor = {}, items = {} }
	local any = false
	if type(raw.clouds) == "table" then
		for _, c in raw.clouds do
			if
				type(c) == "table"
				and type(c.type) == "string"
				and cfg.cloudTypes[c.type]
				and (c.variant == nil or cfg.variants[c.variant])
				and (c.tier == nil or (cfg.tiers ~= nil and cfg.tiers[c.tier] ~= nil))
				and #b.clouds < Transfer.MAX_CLOUDS * 2
			then
				local lucky = if c.lucky == true then true else nil
				-- D52: an unknown size reads as Little rather than losing the cloud
				local size = if type(c.size) == "string"
						and cfg.sizes
						and cfg.sizes[c.size]
						and c.size ~= cfg.plainSize
					then c.size
					else nil
				table.insert(
					b.clouds,
					{ type = c.type, variant = c.variant, tier = c.tier, lucky = lucky, size = size }
				)
				any = true
			end
		end
	end
	if type(raw.decor) == "table" then
		for id, n in raw.decor do
			if type(id) == "string" and cfg.decorItems[id] and type(n) == "number" and n >= 1 then
				b.decor[id] = math.min(cfg.decorMax, math.floor(n))
				any = true
			end
		end
	end
	if type(raw.items) == "table" then
		for id, n in raw.items do
			local item = if type(id) == "string" then cfg.items[id] else nil
			if item and item.kind ~= "Pet" and type(n) == "number" and n >= 1 then
				b.items[id] = math.min(cfg.itemMax, math.floor(n))
				any = true
			end
		end
	end
	return if any then b else nil
end

-- Repairs a saved outbox. A broken entry is never dropped with items in it:
-- what can be read of it comes back as an orphan bundle for the owner.
-- Returns (outbox, orphans).
function Transfer.cleanOutbox(raw: any, cfg: Config): ({ [string]: Entry }, { Bundle })
	local out: { [string]: Entry } = {}
	local orphans: { Bundle } = {}
	if type(raw) ~= "table" then
		return out, orphans
	end
	local n = 0
	for id, e in raw do
		local bundle = if type(e) == "table" then Transfer.cleanBundle(e.bundle, cfg) else nil
		local ok = type(id) == "string"
			and #id <= 64
			and type(e) == "table"
			and type(e.to) == "number"
			and (e.kind == "trade" or e.kind == "gift")
			and n < Transfer.MAX_OUTBOX
		if ok and bundle then
			out[id] =
				{ to = e.to, kind = e.kind, at = if type(e.at) == "number" then e.at else 0, bundle = bundle }
			n += 1
		elseif bundle then
			table.insert(orphans, bundle)
		end
	end
	return out, orphans
end

-- Repairs the received list: strings only, newest 200.
function Transfer.cleanReceived(raw: any): { string }
	local out = {}
	if type(raw) == "table" then
		for _, id in raw do
			if type(id) == "string" and #id <= 64 then
				table.insert(out, id)
			end
		end
	end
	while #out > Transfer.MAX_RECEIVED do
		table.remove(out, 1)
	end
	return out
end

return Transfer

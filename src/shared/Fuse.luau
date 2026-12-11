--!strict
-- Fusing (D31 S6, PLAN.md section 26): three of the same cloud (same kind,
-- variant and tier) fuse into one cloud of the next tier. Secret is the top.
-- Pure Luau so Lune can test it. Only free clouds fuse: never one in a pen,
-- one being towed home, or one out on loan (the caller passes those as
-- `exclude`). Checks everything first, then changes the data.

local Rarity = if script then require(script.Parent.Rarity) else require("./Rarity")
local Transfer = if script then require(script.Parent.Transfer) else require("./Transfer")

local Fuse = {}

Fuse.COUNT = 3

-- The free uids of `stack`, oldest first, skipping pens, legacy plots and `exclude`.
function Fuse.free(data: any, stack: string, exclude: { [string]: boolean }?): { string }
	local busy: { [string]: boolean } = {}
	for _, pen in data.pens or {} do
		busy[pen.uid] = true
	end
	for _, plot in data.plots or {} do
		if plot.cloudUid then
			busy[plot.cloudUid] = true
		end
	end
	local out = {}
	for uid, entry in data.clouds do
		if not busy[uid] and not (exclude and exclude[uid]) and Transfer.stackKey(entry) == stack then
			table.insert(out, uid)
		end
	end
	table.sort(out, function(a, b)
		return (tonumber(a) or 0) < (tonumber(b) or 0)
	end)
	return out
end

-- Fuses three of `stack` ("Type:Variant:Tier"). Returns the new cloud's uid
-- and its tier, or nil and why: "bad_stack", "top" (Secret can't go higher),
-- "not_enough". `giveBack` (D37 Cloud Workshop): the newest of the three
-- stays in the collection.
function Fuse.fuse(
	rarity: Rarity.Config,
	data: any,
	stack: any,
	now: number,
	exclude: { [string]: boolean }?,
	giveBack: boolean?
): (string?, string?)
	if type(stack) ~= "string" or #stack > 64 then
		return nil, "bad_stack"
	end
	local cloudType, variant, tier = string.match(stack, "^(%w+):(%w+):(%w+)$")
	if not (cloudType and variant and tier) or not Rarity.isTier(rarity, tier) then
		return nil, "bad_stack"
	end
	local nextTier = Rarity.next(rarity, tier)
	if not nextTier then
		return nil, "top"
	end
	local free = Fuse.free(data, stack, exclude)
	if #free < Fuse.COUNT then
		return nil, "not_enough"
	end
	-- a fused cloud made from any cloud caught with paid luck stays lucky (D7)
	local lucky = false
	local used = if giveBack then Fuse.COUNT - 1 else Fuse.COUNT
	for i = 1, used do
		lucky = lucky or data.clouds[free[i]].lucky == true
		data.clouds[free[i]] = nil
	end
	local uid = tostring(data.nextCloudUid)
	data.nextCloudUid += 1
	data.clouds[uid] = {
		type = cloudType,
		caughtAt = now,
		variant = if variant ~= "Normal" then variant else nil,
		tier = nextTier, -- never Common: the lowest result is Uncommon
		lucky = if lucky then true else nil,
	}
	return uid, nextTier
end

return Fuse

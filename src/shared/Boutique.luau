--!strict
-- D54: the Sky Boutique's pure rules. Which configured items are valid, how a
-- Roblox asset type maps to an accessory type, and which ids a player may try
-- on. Only ids in the cleaned list are ever accepted. No Roblox globals, so
-- Lune can test it.

local Boutique = {}

export type Item = { assetId: number, note: string? }
export type Accessory = { name: string, layered: boolean }

-- Roblox AssetTypeId -> Enum.AccessoryType name. Rigid accessories first,
-- then the layered clothing types.
local ACCESSORIES: { [number]: Accessory } = {
	[8] = { name = "Hat", layered = false },
	[41] = { name = "Hair", layered = false },
	[42] = { name = "Face", layered = false },
	[43] = { name = "Neck", layered = false },
	[44] = { name = "Shoulder", layered = false },
	[45] = { name = "Front", layered = false },
	[46] = { name = "Back", layered = false },
	[47] = { name = "Waist", layered = false },
	[64] = { name = "TShirt", layered = true },
	[65] = { name = "Shirt", layered = true },
	[66] = { name = "Pants", layered = true },
	[67] = { name = "Jacket", layered = true },
	[68] = { name = "Sweater", layered = true },
	[69] = { name = "Shorts", layered = true },
	[70] = { name = "LeftShoe", layered = true },
	[71] = { name = "RightShoe", layered = true },
	[72] = { name = "DressSkirt", layered = true },
}

local function isId(v: any): boolean
	return type(v) == "number" and v == math.floor(v) and v > 0 and v < 2 ^ 53
end

-- Valid ids only, no duplicates, the configured order kept, at most `max`.
function Boutique.clean(items: any, max: number?): { Item }
	local out: { Item } = {}
	if type(items) ~= "table" then
		return out
	end
	local seen: { [number]: boolean } = {}
	for _, entry in items do
		if max and #out >= max then
			break
		end
		if type(entry) == "table" and isId(entry.assetId) and not seen[entry.assetId] then
			seen[entry.assetId] = true
			local note = if type(entry.note) == "string" then entry.note else nil
			table.insert(out, { assetId = entry.assetId, note = note })
		end
	end
	return out
end

-- The accessory type for a Roblox AssetTypeId, or nil when it is not wearable here.
function Boutique.accessoryFor(assetTypeId: any): Accessory?
	if type(assetTypeId) ~= "number" then
		return nil
	end
	return ACCESSORIES[assetTypeId]
end

function Boutique.listed(list: { Item }, assetId: any): boolean
	if not isId(assetId) then
		return false
	end
	for _, item in list do
		if item.assetId == assetId then
			return true
		end
	end
	return false
end

-- May this player try on / wear `assetId` now? `worn` is the ids they already
-- wear from the boutique. Wearing an item they own goes through the same check.
function Boutique.canWear(list: { Item }, assetId: any, worn: { number }, max: number): (boolean, string?)
	if not Boutique.listed(list, assetId) then
		return false, "not_listed"
	end
	if table.find(worn, assetId) then
		return true, nil -- already on: a repeat changes nothing
	end
	if #worn >= max then
		return false, "too_many"
	end
	return true, nil
end

-- The worn ids after wearing `assetId` (no duplicates, order kept).
function Boutique.withWorn(worn: { number }, assetId: number): { number }
	local out = table.clone(worn)
	if not table.find(out, assetId) then
		table.insert(out, assetId)
	end
	return out
end

-- The worn ids after taking `assetId` off.
function Boutique.withoutWorn(worn: { number }, assetId: number): { number }
	local out: { number } = {}
	for _, id in worn do
		if id ~= assetId then
			table.insert(out, id)
		end
	end
	return out
end

-- "Free" or "<n> Robux" for a price from the Marketplace.
function Boutique.priceText(price: any): string
	if type(price) ~= "number" or price <= 0 then
		return "Free"
	end
	return string.format("%d Robux", math.floor(price))
end

return Boutique

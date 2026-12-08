--!strict
-- Cloud pet rules (D25 slice B, PLAN.md section 20). A pet is a kind of cloud
-- the player owns, "CottonCandy:Golden", never a uid: the client view never
-- carries uids. Cosmetic only, no bonus. Pure Luau so Lune can test it; the
-- server (PetService) changes the save, the clients only draw.

local Pets = {}

Pets.NORMAL = "Normal"
Pets.MAX_KIND = 32

-- "Sunny:Normal", "CottonCandy:Golden" ...
function Pets.kindOf(entry: { type: string, variant: string? }): string
	return entry.type .. ":" .. (entry.variant or Pets.NORMAL)
end

-- How many clouds of each kind the player owns.
function Pets.kinds(clouds: { [string]: any }): { [string]: number }
	local counts = {}
	for _, entry in clouds do
		if type(entry) == "table" and type(entry.type) == "string" then
			local kind = Pets.kindOf(entry)
			counts[kind] = (counts[kind] or 0) + 1
		end
	end
	return counts
end

function Pets.owns(clouds: { [string]: any }, kind: any): boolean
	if type(kind) ~= "string" then
		return false
	end
	for _, entry in clouds do
		if type(entry) == "table" and type(entry.type) == "string" and Pets.kindOf(entry) == kind then
			return true
		end
	end
	return false
end

-- Sets the pet (a kind the player owns) or puts it away (nil). Returns
-- true, or false and "bad_kind" | "not_owned". Changes data.pet only on success.
function Pets.choose(data: { clouds: { [string]: any }, pet: string? }, kind: any): (boolean, string?)
	if kind == nil then
		data.pet = nil
		return true, nil
	end
	if type(kind) ~= "string" or #kind > Pets.MAX_KIND or not string.match(kind, "^%w+:%w+$") then
		return false, "bad_kind"
	end
	if not Pets.owns(data.clouds, kind) then
		return false, "not_owned"
	end
	data.pet = kind
	return true, nil
end

-- "CottonCandy:Golden" -> "CottonCandy", "Golden"
function Pets.split(kind: any): (string?, string?)
	if type(kind) ~= "string" then
		return nil, nil
	end
	local cloudType, variant = string.match(kind, "^(%w+):(%w+)$")
	return cloudType, variant
end

export type Seen = { id: any, distance: number }

-- Which pets to draw: the nearest within maxDistance, at most maxCount, so a
-- crowded server never draws more than a phone can take.
function Pets.pickShown(seen: { Seen }, maxDistance: number, maxCount: number): { any }
	local near = {}
	for _, s in seen do
		if s.distance <= maxDistance then
			table.insert(near, s)
		end
	end
	table.sort(near, function(a, b)
		return a.distance < b.distance
	end)
	local out = {}
	for i = 1, math.min(maxCount, #near) do
		out[i] = near[i].id
	end
	return out
end

return Pets

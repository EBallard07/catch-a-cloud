--!strict
-- Rules for Golden and Rainbow clouds and the Cloud Book (D23, PLAN.md section
-- 18). Pure Luau: the config is passed in, so Lune can test every rule. The
-- server (CloudService, EconomyService) and the client (BookUI) share these.

local Variants = {}

Variants.NORMAL = "Normal"

export type Config = {
	Order: { string },
	Variants: { [string]: { fluffMultiplier: number, bookBonus: number } },
	NormalBookBonus: number,
	BookCompleteBonus: number,
}
export type Candidate = { id: string, isStarter: boolean, variant: string? }

-- Is this a real variant (not Normal, not junk)?
function Variants.isVariant(cfg: Config, variant: any): boolean
	return type(variant) == "string" and cfg.Variants[variant] ~= nil
end

function Variants.fluffMultiplier(cfg: Config, variant: string?): number
	local def = variant and cfg.Variants[variant]
	return if def then def.fluffMultiplier else 1
end

-- "Sunny:Normal", "Rainy:Golden" ...
function Variants.bookKey(cloudType: string, variant: string?): string
	return cloudType .. ":" .. (variant or Variants.NORMAL)
end

-- Every book entry: each cloud type in each column of cfg.Order.
function Variants.bookEntries(cfg: Config, cloudTypes: { string }): { string }
	local entries = {}
	for _, cloudType in cloudTypes do
		for _, variant in cfg.Order do
			table.insert(entries, cloudType .. ":" .. variant)
		end
	end
	return entries
end

-- Sunbeams for the first catch of one entry.
function Variants.bookBonus(cfg: Config, key: string): number
	local variant = string.match(key, ":(%w+)$")
	local def = variant and cfg.Variants[variant]
	return if def then def.bookBonus else cfg.NormalBookBonus
end

-- What catching `key` is worth from the book, before the book is updated:
-- the Sunbeam bonus, whether the entry is new, and whether it fills the page.
-- `entries` is the page the key belongs to (D25: one page per world). A page
-- already marked done (`pageDone`) never pays its complete bonus again.
function Variants.bookReward(
	cfg: Config,
	book: { [string]: number },
	key: string,
	entries: { string },
	pageDone: boolean?
): (number, boolean, boolean)
	if (book[key] or 0) > 0 then
		return 0, false, false
	end
	if pageDone then
		return Variants.bookBonus(cfg, key), true, false
	end
	local complete = true
	for _, entry in entries do
		if entry ~= key and (book[entry] or 0) <= 0 then
			complete = false
			break
		end
	end
	local bonus = Variants.bookBonus(cfg, key) + (if complete then cfg.BookCompleteBonus else 0)
	return bonus, true, complete
end

-- Is every entry of this page caught at least once?
function Variants.pageFull(book: { [string]: number }, entries: { string }): boolean
	for _, entry in entries do
		if (book[entry] or 0) <= 0 then
			return false
		end
	end
	return #entries > 0
end

-- Seconds until the next variant appears: every * (1 - jitter .. 1 + jitter).
-- `roll` is a random number in [0, 1).
function Variants.nextWait(every: number, jitter: number, roll: number): number
	return every * (1 - jitter + 2 * jitter * math.clamp(roll, 0, 1))
end

function Variants.countActive(candidates: { Candidate }, variant: string): number
	local n = 0
	for _, c in candidates do
		if c.variant == variant then
			n += 1
		end
	end
	return n
end

-- Picks a cloud to turn into a variant: never a starter cloud, never one that
-- already has a variant. `roll` is a random number in [0, 1). Nil if none fits.
function Variants.pickCloud(candidates: { Candidate }, roll: number): string?
	local open = {}
	for _, c in candidates do
		if not c.isStarter and c.variant == nil then
			table.insert(open, c.id)
		end
	end
	if #open == 0 then
		return nil
	end
	table.sort(open) -- the same roll always picks the same cloud
	local index = math.clamp(math.floor(roll * #open) + 1, 1, #open)
	return open[index]
end

return Variants

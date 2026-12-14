--!strict
-- Cloud size rules (D52). Pure Luau: the config is passed in, so Lune can
-- test every rule. The server rolls a size when a roaming cloud appears; the
-- client only reads the cloud's "Size" attribute.

local Sizes = {}

export type Config = {
	Order: { string },
	Sizes: { [string]: any },
	PlainSize: string,
}

-- Is this a real size name?
function Sizes.isSize(cfg: Config, size: any): boolean
	return type(size) == "string" and cfg.Sizes[size] ~= nil
end

-- The size a cloud has; a missing or unknown size reads as the smallest.
function Sizes.of(cfg: Config, size: any): string
	return if Sizes.isSize(cfg, size) then size else cfg.Order[1]
end

-- 1 for the smallest size, #Order for the biggest.
function Sizes.rank(cfg: Config, size: any): number
	return table.find(cfg.Order, Sizes.of(cfg, size)) or 1
end

-- The definition of a size (the smallest for missing or unknown).
function Sizes.def(cfg: Config, size: any): any
	return cfg.Sizes[Sizes.of(cfg, size)]
end

-- What a save keeps: nil for the smallest size, so saves stay small.
function Sizes.toSave(cfg: Config, size: any): string?
	local id = Sizes.of(cfg, size)
	return if id == cfg.Order[1] then nil else id
end

-- Rolls a size from `u` in [0, 1). `counts` (optional) is how many of each
-- size are out in this area now: a size at its maxPerArea is skipped, and
-- its share falls to the others, so the roll always returns a size.
function Sizes.roll(cfg: Config, u: number, counts: { [string]: number }?): string
	local open = {}
	local total = 0
	for _, id in cfg.Order do
		local def = cfg.Sizes[id]
		local cap = def.maxPerArea
		if not (cap and counts and (counts[id] or 0) >= cap) then
			table.insert(open, id)
			total += def.weight
		end
	end
	if total <= 0 then
		return cfg.Order[1]
	end
	local pick = math.clamp(if u == u then u else 0, 0, 0.999999999) * total
	for _, id in open do
		local w = cfg.Sizes[id].weight
		if pick < w then
			return id
		end
		pick -= w
	end
	return open[#open]
end

-- The chance of each size, 0 to 1, with nothing capped (for display).
function Sizes.chances(cfg: Config): { [string]: number }
	local total = 0
	for _, id in cfg.Order do
		total += cfg.Sizes[id].weight
	end
	local out = {}
	for _, id in cfg.Order do
		out[id] = if total > 0 then cfg.Sizes[id].weight / total else 0
	end
	return out
end

function Sizes.incomeMultiplier(cfg: Config?, size: any): number
	if not cfg then
		return 1
	end
	return Sizes.def(cfg, size).income
end

-- The Track minigame for a cloud of this size: (wobble multiplier, target
-- radius multiplier). `steady` (D53 Steady Hands, 0 to 1) calms the wobble.
function Sizes.trackTuning(cfg: Config, size: any, steady: number?): (number, number)
	local def = Sizes.def(cfg, size)
	local calm = math.clamp(if type(steady) == "number" and steady == steady then steady else 0, 0, 0.9)
	return def.wobble * (1 - calm), def.hitRadius
end

-- "Giant Sunny Cloud": the size word in front of a name, none for the smallest.
function Sizes.label(cfg: Config, size: any, name: string): string
	local id = Sizes.of(cfg, size)
	if id == cfg.Order[1] then
		return name
	end
	return cfg.Sizes[id].displayName .. " " .. name
end

return Sizes

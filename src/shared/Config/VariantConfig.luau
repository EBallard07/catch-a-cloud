--!strict
-- Golden and Rainbow clouds and the Cloud Book (D23, PLAN.md section 18). All
-- placeholders, tuned in playtests. Change values here, not in code.

local function rgb(r: number, g: number, b: number): Color3?
	-- Color3 does not exist under Lune tests; config stays loadable there.
	if Color3 then
		return Color3.fromRGB(r, g, b)
	end
	return nil
end

export type Variant = {
	id: string,
	displayName: string,
	fluffMultiplier: number, -- times the cloud type's fluff
	everySeconds: number, -- a roaming cloud turns this variant about this often
	lastsSeconds: number, -- and stays it this long
	maxAtOnce: number,
	bookBonus: number, -- Sunbeams, once, for the first catch of each cloud type in this variant
	color: Color3?,
}

local VariantConfig = {
	-- Cloud Book columns, in order. "Normal" is a cloud with no variant.
	Order = { "Normal", "Golden", "Rainbow" },
	Variants = {
		Golden = {
			id = "Golden",
			displayName = "Golden",
			fluffMultiplier = 3,
			everySeconds = 35,
			lastsSeconds = 60,
			maxAtOnce = 2,
			bookBonus = 15,
			color = rgb(255, 206, 64),
		},
		Rainbow = {
			id = "Rainbow",
			displayName = "Rainbow",
			fluffMultiplier = 5,
			everySeconds = 240,
			lastsSeconds = 45,
			maxAtOnce = 1,
			bookBonus = 40,
			color = rgb(255, 150, 220),
		},
	} :: { [string]: Variant },
	NormalBookBonus = 5, -- Sunbeams, once, for the first normal catch of each cloud type
	BookCompleteBonus = 100, -- Sunbeams, once, for filling the whole book
	Jitter = 0.3, -- each wait is everySeconds times (1 - Jitter) to (1 + Jitter)
}

return VariantConfig

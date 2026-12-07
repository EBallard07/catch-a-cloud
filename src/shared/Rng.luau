--!strict
-- Small deterministic random number generator (mulberry32).
-- Pure Luau: no Roblox globals, so it runs in Studio and under Lune tests.
-- The server and client both derive cloud motion from the same seed with this.

local Rng = {}
Rng.__index = Rng

export type Rng = typeof(setmetatable({} :: { state: number }, Rng))

function Rng.new(seed: number): Rng
	local self = setmetatable({ state = bit32.band(math.floor(seed), 0xFFFFFFFF) }, Rng)
	return self
end

-- Returns a float in [0, 1).
function Rng.next(self: Rng): number
	self.state = bit32.band(self.state + 0x6D2B79F5, 0xFFFFFFFF)
	local t = self.state
	-- 32-bit multiply split into 16-bit halves to stay exact in doubles
	local function mul32(a: number, b: number): number
		local aHi, aLo = bit32.rshift(a, 16), bit32.band(a, 0xFFFF)
		local bHi, bLo = bit32.rshift(b, 16), bit32.band(b, 0xFFFF)
		local lo = aLo * bLo
		local mid = bit32.band(aHi * bLo + aLo * bHi, 0xFFFF)
		return bit32.band(lo + bit32.lshift(mid, 16), 0xFFFFFFFF)
	end
	t = mul32(bit32.bxor(t, bit32.rshift(t, 15)), bit32.bor(t, 1))
	t = bit32.bxor(t, t + mul32(bit32.bxor(t, bit32.rshift(t, 7)), bit32.bor(t, 61)))
	t = bit32.band(t, 0xFFFFFFFF)
	return bit32.bxor(t, bit32.rshift(t, 14)) / 4294967296
end

-- Float in [min, max).
function Rng.range(self: Rng, min: number, max: number): number
	return min + (max - min) * self:next()
end

return Rng

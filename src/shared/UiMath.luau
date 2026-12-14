--!strict
-- Pure layout and animation maths for the D27 UI kit (PLAN.md section 22, S2b).
-- No Roblox types, so Lune can test it.

local UiMath = {}

UiMath.MIN_TAP = 44 -- points: the smallest tap target a phone player should get

-- A tap target size never below MIN_TAP.
function UiMath.tapSize(wanted: number): number
	return math.max(UiMath.MIN_TAP, wanted)
end

-- The numbers a counter shows while counting from `from` to `to` in `steps`
-- frames (eased out, whole numbers, always ending exactly on `to`).
function UiMath.countSteps(from: number, to: number, steps: number): { number }
	local list = {}
	local n = math.max(1, math.floor(steps))
	for i = 1, n do
		local t = i / n
		local eased = 1 - (1 - t) * (1 - t)
		list[i] = math.floor(from + (to - from) * eased + 0.5)
	end
	list[n] = to
	return list
end

-- Offsets (x, y in points, from the menu button's centre) for `count` buttons
-- fanned out in a column above it, `gap` points apart.
function UiMath.fanOffsets(count: number, size: number, gap: number): { { x: number, y: number } }
	local list = {}
	for i = 1, count do
		list[i] = { x = 0, y = -(size + gap) * i }
	end
	return list
end

-- 0..1 opacity for a name tag at `distance` studs: fully shown up close, fading
-- out between `fadeStart` and `fadeEnd`.
function UiMath.tagFade(distance: number, fadeStart: number, fadeEnd: number): number
	if distance <= fadeStart then
		return 1
	end
	if distance >= fadeEnd then
		return 0
	end
	return 1 - (distance - fadeStart) / (fadeEnd - fadeStart)
end

-- Phone pass (D34): the scale that makes a panel of natural size (w, h) fit
-- inside the space (availW, availH). Never grows past 1 and never shrinks
-- below `floor` (text must stay readable); sizes that are not positive
-- numbers leave the panel at 1.
UiMath.FIT_FLOOR = 0.5

function UiMath.fitScale(w: number, h: number, availW: number, availH: number, floor: number?): number
	if not (w > 0 and h > 0 and availW > 0 and availH > 0) then
		return 1
	end
	if w ~= w or h ~= h or availW ~= availW or availH ~= availH then
		return 1
	end
	local fit = math.min(1, availW / w, availH / h)
	return math.max(floor or UiMath.FIT_FLOOR, fit)
end

-- The centre Y and scale for a card of natural height `h` placed between a
-- band kept clear at the top (`top`) and one at the bottom (`bottom`) of a
-- screen `screenH` tall, all in the same units. The card is centred in the
-- space left and scaled down to fit it.
function UiMath.fitBetween(h: number, screenH: number, top: number, bottom: number): (number, number)
	local space = screenH - top - bottom
	local scale = UiMath.fitScale(1, h, 1, space)
	return top + space / 2, scale
end

-- A price short enough for a phone button: 12,000 / 150K / 2.5M (launch plan
-- L6 prices reach the millions; TextScaled made "2000000 Sunbeams" tiny).
function UiMath.shortPrice(n: number): string
	n = math.floor(n)
	local function trim(v: number, unit: string): string
		local s = string.format("%.1f", v):gsub("%.0$", "")
		return s .. unit
	end
	if n >= 1e6 then
		return trim(n / 1e6, "M")
	elseif n >= 1e5 then
		return trim(n / 1e3, "K")
	end
	local s = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (s:gsub("^,", ""))
end

return UiMath

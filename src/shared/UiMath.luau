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

return UiMath

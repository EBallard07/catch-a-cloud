--!strict
-- When a falling player is sent home instead of dying (D21). Pure Luau.

local FallCheck = {}

-- studs above the FallReset plane where a falling player counts as fallen,
-- so a fast fall that skips the plane's Touched event is still caught
FallCheck.Margin = 5

function FallCheck.isBelow(rootY: number, planeY: number): boolean
	return rootY < planeY + FallCheck.Margin
end

return FallCheck

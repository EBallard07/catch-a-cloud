--!strict
-- Picks which starter cloud the first-catch beam points at (D21). Pure Luau.

local Guide = {}

export type Candidate = { id: string, position: Vector3, isStarter: boolean }

-- The nearest starter cloud to `from`, or nil if there is none.
function Guide.pickStarter(from: Vector3, candidates: { Candidate }): Candidate?
	local best, bestDist = nil, math.huge
	for _, c in candidates do
		if c.isStarter then
			local d = (c.position - from).Magnitude
			if d < bestDist then
				best, bestDist = c, d
			end
		end
	end
	return best
end

return Guide

--!strict
-- Island maps (D32, PLAN.md section 27): how a Codex map is fitted onto a Sky
-- World's stand-in ground. Pure Luau (numbers and names only) so Lune can
-- test it; WorldMaps.luau on the server does the instance work.

local MapFit = {}

-- The map's own markers and return-portal art. The live Spawn and
-- PortalHome/Gate stay the real ones (play spots are measured from them), so
-- these copies are hidden.
local HIDE = { Spawn = true, Gate = true }
local HIDE_PREFIX = { "Return " }

-- Flat or airy pieces a player should pass through (paths, water, mist,
-- ribbons). Everything else keeps the collision Codex gave it.
local NO_COLLIDE_PREFIX = {
	"Cloud fringe",
	"Visitor trail",
	"Waterfall mist",
	"Waterfall ribbon",
	"Rainbow ribbon",
	"Lagoon",
	"Skate pond",
	"Constellation marker",
	"Bubble glint",
	"Impact foam",
}

local function startsWith(s: string, prefix: string): boolean
	return string.sub(s, 1, #prefix) == prefix
end

-- "Cloud fringe.105" -> "Cloud fringe" (Blender's duplicate suffix).
function MapFit.baseName(name: string): string
	return (string.gsub(name, "%.%d+$", ""))
end

-- The uniform scale that makes the map's long side (studs across, X or Z)
-- as wide as the floor. Uniform so props are never sheared. Nil when either
-- size is not a positive number.
function MapFit.scale(mapX: number, mapZ: number, floorDiameter: number): number?
	local long = math.max(mapX, mapZ)
	if not (long > 0 and floorDiameter > 0) or long ~= long or floorDiameter ~= floorDiameter then
		return nil
	end
	return floorDiameter / long
end

-- How far to move the scaled map up (positive) or down so the top of its
-- surface part sits on the floor's top. Both heights are world Y.
function MapFit.raise(surfaceTopY: number, floorTopY: number): number
	return floorTopY - surfaceTopY
end

-- What happens to one map part: "hide" (the map's own markers and portal
-- art), "pass" (no collision) or "keep".
function MapFit.role(name: string): "hide" | "pass" | "keep"
	local base = MapFit.baseName(name)
	if HIDE[base] then
		return "hide"
	end
	for _, prefix in HIDE_PREFIX do
		if startsWith(base, prefix) then
			return "hide"
		end
	end
	for _, prefix in NO_COLLIDE_PREFIX do
		if startsWith(base, prefix) then
			return "pass"
		end
	end
	return "keep"
end

-- The turn about Y (radians, Roblox's CFrame.Angles(0, yaw, 0)) that points
-- the map's own Gate marker (x, z from the map pivot) the same way as the
-- live PortalHome gate (x, z from the world pivot), so Codex's visitor trail
-- leads toward the real portal. Zero when either is at the centre.
function MapFit.yaw(mapX: number, mapZ: number, liveX: number, liveZ: number): number
	if (mapX == 0 and mapZ == 0) or (liveX == 0 and liveZ == 0) then
		return 0
	end
	-- CFrame.Angles(0, t, 0) moves (x, z) to (x cos t + z sin t, -x sin t + z cos t),
	-- which adds t to atan2(x, z)
	return math.atan2(liveX, liveZ) - math.atan2(mapX, mapZ)
end

-- A map piece whose top is this close above the floor (paths, frosting,
-- pebbles, shoreline) is walked through: the floor already carries players,
-- and our own pieces (pads, cubes, critters) may sit on it.
MapFit.LOW = 2.5

function MapFit.isLow(partTopY: number, floorTopY: number): boolean
	return partTopY - floorTopY < MapFit.LOW
end

-- A critter buried in a prop is lifted onto it only this far (an easy jump),
-- so the hunt stays reachable; past it, the prop makes room instead.
MapFit.MAX_LIFT = 6

function MapFit.canLift(rise: number): boolean
	return rise > 0 and rise <= MapFit.MAX_LIFT
end

-- The name of the part whose top is the walking surface: "<WorldId> surface".
function MapFit.surfaceName(worldId: string): string
	return worldId .. " surface"
end

return MapFit

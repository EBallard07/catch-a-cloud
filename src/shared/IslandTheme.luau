--!strict
-- Island themes (D7, Robux war room 2026-12-10): a Robux look that repaints
-- the owner's home island in one Sky World's colours. Looks only: 0 Island
-- Score points, no effect on play. There is no separate theme kit from Codex,
-- so each theme uses the flat palette of that world's Codex map (MapPaint, D33).
--
-- Every themed part carries a role: the home island's own parts by name (see
-- ROLES), the grown land by the ThemeRole attribute IslandBuilder sets. Pure
-- Luau (names and numbers only) so Lune can test it.

local MapPaint = if script then require(script.Parent.MapPaint) else require("./MapPaint")

local IslandTheme = {}

export type Role = "surface" | "edge" | "underside" | "trail"

-- the home island's own parts (World/Homes/Home_<n>) and their roles
IslandTheme.ROLES = {
	Top = "surface",
	GrassLip = "edge",
	Rock = "underside",
	Keel = "underside",
	Boulder1 = "underside",
	Boulder2 = "underside",
	Boulder3 = "underside",
	Boulder4 = "underside",
	Rail = "trail",
	Post = "trail",
	Bridge = "trail", -- the grown upper tier's bridge (IslandBuilder)
} :: { [string]: Role }

-- which palette entry paints each role
local PALETTE_KEY: { [string]: string } = {
	surface = "surface",
	edge = "rim",
	underside = "underside",
	trail = "Visitor trail",
}

-- The paint for one role in a world's palette, or nil (no theme, an unknown
-- world or role: the part keeps its own colour).
function IslandTheme.paint(worldId: string?, role: string?): MapPaint.Paint?
	local key = if role then PALETTE_KEY[role] else nil
	if not (worldId and key) then
		return nil
	end
	return MapPaint.paint(worldId, key)
end

-- The role of a part on a home island: its ThemeRole attribute (grown land)
-- or its name (the island's own parts).
function IslandTheme.roleOf(name: string, attribute: any): Role?
	if type(attribute) == "string" and PALETTE_KEY[attribute] then
		return attribute :: Role
	end
	return IslandTheme.ROLES[name]
end

return IslandTheme

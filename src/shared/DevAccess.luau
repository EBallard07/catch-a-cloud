--!strict
-- Who sees developer tools (D21). Pure Luau: the
-- caller passes what it read from `game`, so Lune can test it.
-- Studio is not a pass on its own: Studio test players (Player1, Player2) then
-- see what real players see, and the owner still gets the tools in Studio.

local DevAccess = {}

-- True for the place owner when a user (not a group) owns it.
-- `ownedByUser` is `game.CreatorType == Enum.CreatorType.User`.
function DevAccess.canUseDevTools(userId: number, ownedByUser: boolean, creatorId: number): boolean
	return ownedByUser and userId > 0 and userId == creatorId
end

return DevAccess

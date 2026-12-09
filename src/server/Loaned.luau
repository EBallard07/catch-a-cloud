--!strict
-- Clouds out on loan (D31 S5, Codex review): a cloud borrowed from someone's
-- tow is still a free cloud in its owner's save, so pens, trades and gifts
-- must skip it until it floats home. Keyed by the save table itself (weakly,
-- so a closed save is forgotten), which every DataService.update callback
-- already has in hand. No requires, so any service can use it.

local Loaned = {}

local byData: { [any]: { [string]: boolean } } = setmetatable({}, { __mode = "k" }) :: any
local EMPTY: { [string]: boolean } = table.freeze({})

function Loaned.mark(data: any, uid: string)
	local set = byData[data]
	if not set then
		set = {}
		byData[data] = set
	end
	set[uid] = true
end

function Loaned.clear(data: any, uid: string)
	local set = byData[data]
	if set then
		set[uid] = nil
	end
end

-- The loaned uids of this save, as a set (never nil).
function Loaned.of(data: any): { [string]: boolean }
	return byData[data] or EMPTY
end

return Loaned

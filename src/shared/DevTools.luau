--!strict
-- Developer tools (D28a, PLAN.md section 23): who counts as a developer, and
-- what "max money" and "unlock everything" do to a save. Pure Luau so every
-- rule is tested; DevService checks access on every call and runs these
-- inside one save update. Nothing here is a secret: the allow list itself
-- lives in ServerStorage.

local DevTools = {}

export type Access = {
	isStudio: boolean,
	userId: number,
	creatorType: string, -- "User" or "Group"
	creatorId: number,
	groupRank: number?, -- the player's rank in the owning group (Group places only)
	allowList: { number }?,
}

-- True for the place's own creator (or the owning group's owner, rank 255),
-- for anyone on the allow list, and for whoever is testing in Studio.
function DevTools.isDeveloper(a: Access): boolean
	if a.isStudio then
		return true
	end
	if a.creatorType == "User" and a.creatorId ~= 0 and a.userId == a.creatorId then
		return true
	end
	if a.creatorType == "Group" and (a.groupRank or 0) >= 255 then
		return true
	end
	for _, id in a.allowList or {} do
		if id == a.userId then
			return true
		end
	end
	return false
end

-- Sunbeams and fluff to the ceiling.
function DevTools.maxMoney(data: any, max: number)
	data.currency = max
	data.fluff = max
end

type Configs = {
	worlds: { [string]: any },
	hub: string,
	cloudTypes: { [string]: any },
	variants: { string }, -- "Normal" first, then the rare ones
	decorItems: { [string]: any },
	decorMaxOwned: number,
	collectionCap: number,
	now: number,
	addCloud: (data: any, cloudType: string, now: number, cap: number, variant: string?) -> string?,
}

local DECOR_GIVEN = 10 -- of each decor item: enough to fill many slots

-- Opens every Sky World, gives plenty of every decor item, fills the Cloud
-- Book (one of each cloud kind and variant) and adds one cloud of each to the
-- collection where there is room, so every pet can be chosen. Returns how
-- many clouds were added.
function DevTools.unlockAll(data: any, c: Configs): number
	for id in c.worlds do
		if id ~= c.hub then
			data.worlds[id] = true
		end
	end
	for id in c.decorItems do
		data.island.items[id] = math.max(data.island.items[id] or 0, math.min(DECOR_GIVEN, c.decorMaxOwned))
	end
	local owned = {}
	for _, cloud in data.clouds do
		owned[cloud.type .. ":" .. (cloud.variant or "Normal")] = true
	end
	local added = 0
	local ids = {}
	for id, def in c.cloudTypes do
		if def.enabled ~= false then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	for _, id in ids do
		for _, variant in c.variants do
			local key = id .. ":" .. variant
			data.book[key] = math.max(data.book[key] or 0, 1)
			if not owned[key] then
				local uid =
					c.addCloud(data, id, c.now, c.collectionCap, if variant == "Normal" then nil else variant)
				if uid then
					added += 1
				end
			end
		end
	end
	return added
end

-- Gives one of every shop collectable (Robux looks included: the developer
-- needs to see them). Pets are clouds and come from unlockAll. Returns how
-- many kinds were newly given.
function DevTools.unlockCollectables(data: any, items: { [string]: any }): number
	local given = 0
	for id, item in items do
		if item.kind ~= "Pet" and (data.shop.owned[id] or 0) < 1 then
			data.shop.owned[id] = 1
			given += 1
		end
	end
	return given
end

return DevTools

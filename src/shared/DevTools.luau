--!strict
-- Developer tools (D28a, PLAN.md section 23): who may use them, and what
-- "max money" and "unlock everything" do to a save. Pure Luau so every rule
-- is tested; DevService checks access on every call and runs these inside one
-- save update.
--
-- Access (Master, 2026-12-07): only players who type the secret developer
-- code in the Codes box. The code lives only in the place, in the
-- ModuleScript ServerStorage/DevCode returning { code = "...", version = 1 }
-- (see tools/DevCode.example.luau), never in this public repo. A save keeps
-- the version it unlocked; raising the version in the place takes access away
-- from everyone, and removing DevCode turns the tools off.

local Codes = if script then require(script.Parent.Codes) else require("./Codes")

local DevTools = {}

export type DevCode = { code: string, version: number }

local MIN_LENGTH = 8 -- a short code could be guessed

-- Reads the place's DevCode module. Nil when it is missing or broken.
function DevTools.devCode(raw: any): DevCode?
	if type(raw) ~= "table" then
		return nil
	end
	local key = Codes.normalize(raw.code)
	local version = raw.version
	if not key or #key < MIN_LENGTH then
		return nil
	end
	if type(version) ~= "number" or version < 1 or version ~= math.floor(version) then
		return nil
	end
	return { code = key, version = version }
end

-- Is `typed` the developer code? Same spelling rules as other codes.
function DevTools.isDevCode(cfg: DevCode?, typed: any): boolean
	return cfg ~= nil and Codes.normalize(typed) == cfg.code
end

-- Did this save unlock the tools with the current code?
function DevTools.hasAccess(data: any, cfg: DevCode?): boolean
	return cfg ~= nil and data.devAccess == cfg.version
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

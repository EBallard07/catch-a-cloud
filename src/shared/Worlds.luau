--!strict
-- Rules for Sky Worlds (D25, PLAN.md section 20): which worlds a save has
-- opened, what opening one costs, and which portal trips are allowed. Pure
-- Luau with no Roblox globals so Lune can test every path; WorldService and
-- the portal UI share it.

local Worlds = {}

export type Config = {
	Hub: string,
	Order: { string },
	Worlds: { [string]: { id: string, price: number, order: number } },
}

-- Is `worldId` a world in the config?
function Worlds.exists(cfg: Config, worldId: any): boolean
	return type(worldId) == "string" and cfg.Worlds[worldId] ~= nil
end

-- Can this save go to `worldId`? The hub and free worlds are always open.
function Worlds.isOpen(cfg: Config, data: any, worldId: any): boolean
	if not Worlds.exists(cfg, worldId) then
		return false
	end
	if worldId == cfg.Hub or cfg.Worlds[worldId].price <= 0 then
		return true
	end
	return type(data.worlds) == "table" and data.worlds[worldId] == true
end

-- Every open world id, in config order (for the client view).
function Worlds.openList(cfg: Config, data: any): { string }
	local list = {}
	for _, id in cfg.Order do
		if Worlds.isOpen(cfg, data, id) then
			table.insert(list, id)
		end
	end
	return list
end

-- Opens `worldId` for Sunbeams. Changes `data` only when it returns true;
-- otherwise returns false and why: "unknown", "already_open" or "short".
function Worlds.unlock(cfg: Config, data: any, worldId: any): (boolean, string?, number?)
	if not Worlds.exists(cfg, worldId) then
		return false, "unknown", nil
	end
	if Worlds.isOpen(cfg, data, worldId) then
		return false, "already_open", nil
	end
	local price = cfg.Worlds[worldId].price
	if type(data.currency) ~= "number" or data.currency < price then
		return false, "short", price
	end
	data.currency -= price
	data.worlds[worldId] = true
	return true, nil, price
end

-- Keeps only known, paid world ids set to true; anything else is dropped
-- (a world removed from the config, or broken data). Mutates and returns.
function Worlds.clean(cfg: Config, worlds: any): { [string]: boolean }
	local clean = {}
	if type(worlds) == "table" then
		for id, value in worlds do
			if value == true and Worlds.exists(cfg, id) and id ~= cfg.Hub then
				clean[id] = true
			end
		end
	end
	return clean
end

-- Where a portal leads. A portal named after a world goes there from the hub;
-- the "Home" portal in a world goes back to the hub. Returns the destination,
-- or nil and why: "unknown" or "wrong_side" (the player isn't where the
-- portal stands).
function Worlds.portalTarget(cfg: Config, portal: any, current: any): (string?, string?)
	if portal == "Home" then
		if current == cfg.Hub or not Worlds.exists(cfg, current) then
			return nil, "wrong_side"
		end
		return cfg.Hub, nil
	end
	if not Worlds.exists(cfg, portal) or portal == cfg.Hub then
		return nil, "unknown"
	end
	if current ~= cfg.Hub then
		return nil, "wrong_side"
	end
	return portal, nil
end

-- Cloud type ids that live in `worldId`, sorted.
function Worlds.cloudTypesIn(
	cloudTypes: { [string]: { world: string, enabled: boolean } },
	worldId: string
): { string }
	local list = {}
	for id, def in cloudTypes do
		if def.world == worldId and def.enabled then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

return Worlds

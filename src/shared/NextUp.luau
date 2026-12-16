--!strict
-- "What's next" for the HUD (Emile, 2026-12-16: "It's hard to see where the
-- next islands are and what the next upgrade for islands is"). Two short
-- lines read from the player's view: the next island level and what it
-- builds, and the next Sky World with its goals. Pure Luau, so Lune can test
-- it; NextUpController draws the lines and the beacon over the next gate.

local Island = if script then require(script.Parent.Island) else require("./Island")
local Worlds = if script then require(script.Parent.Worlds) else require("./Worlds")
local UiMath = if script then require(script.Parent.UiMath) else require("./UiMath")

local NextUp = {}

export type IslandStep = {
	level: number, -- the level it grows to
	ready: boolean, -- every need is met
	need: string, -- the need furthest from done, "12/25 catches", or "" when ready
	building: { name: string, icon: string }?, -- what that level builds
}

export type WorldStep = {
	id: string,
	name: string,
	done: number, -- goals done
	total: number,
	ready: boolean, -- every goal done (the server opens it on the next check)
}

-- The next island level, or nil when the island is fully grown.
function NextUp.island(cfg: any, view: any): IslandStep?
	local island = type(view) == "table" and view.island
	local level = type(island) == "table" and island.level
	if type(level) ~= "number" then
		return nil
	end
	local def = Island.nextLevel(cfg, level)
	if not def then
		return nil
	end
	local needs = {
		{ have = view.catchTotal or 0, want = def.catches, word = "catches" },
		{ have = view.currency or 0, want = def.sunbeams, word = "Sunbeams" },
		{ have = view.fluff or 0, want = def.fluff, word = "fluff" },
	}
	-- the one furthest from done is the one worth showing
	local worst, worstShare = nil, math.huge
	for _, n in needs do
		if n.want > 0 and n.have < n.want then
			local share = n.have / n.want
			if share < worstShare then
				worst, worstShare = n, share
			end
		end
	end
	local b = Island.buildingAt(cfg, level + 1)
	return {
		level = level + 1,
		ready = worst == nil,
		need = if worst
			then string.format(
				"%s/%s %s",
				UiMath.shortPrice(math.floor(worst.have)),
				UiMath.shortPrice(worst.want),
				worst.word
			)
			else "",
		building = if b then { name = b.name, icon = b.icon } else nil,
	}
end

-- The first Sky World (in order) the player hasn't opened, or nil when every
-- world is open.
function NextUp.world(cfg: any, view: any): WorldStep?
	if type(view) ~= "table" then
		return nil
	end
	for _, id in cfg.Order do
		if id ~= cfg.Hub and not Worlds.isOpen(cfg, view, id) then
			local goals = (type(view.worldGoals) == "table" and view.worldGoals[id]) or {}
			local done = 0
			for _, g in goals do
				if type(g) == "table" and (g.have or 0) >= (g.n or 0) then
					done += 1
				end
			end
			local total = #goals
			return {
				id = id,
				name = cfg.Worlds[id].displayName,
				done = done,
				total = total,
				ready = total > 0 and done == total,
			}
		end
	end
	return nil
end

-- The HUD line for the island step.
function NextUp.islandText(step: IslandStep?): string
	if not step then
		return "🏰 Your island is fully grown!"
	end
	local what = if step.building
		then string.format("%s %s", step.building.icon, step.building.name)
		else string.format("level %d", step.level)
	if step.ready then
		return string.format("🏝️ Ready to grow! Tap for %s", what)
	end
	return string.format("🏝️ Lv %d: %s · %s", step.level, what, step.need)
end

-- The HUD line for the world step.
function NextUp.worldText(step: WorldStep?): string
	if not step then
		return "🌈 Every island is open!"
	end
	if step.ready then
		return string.format("🌈 %s is opening! Follow the beam", step.name)
	end
	return string.format("🌈 Next island: %s · %d/%d goals", step.name, step.done, step.total)
end

return NextUp

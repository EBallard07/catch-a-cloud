--!strict
-- Island building rules that keep state in the save (D37): the Fluff Pond and
-- the Sky Palace's daily chest. Pure Luau (numbers only) so Lune can test it;
-- BuildingService does the Roblox work. Config: BuildingConfig.

local Buildings = {}

type PondConfig = { everySeconds: number, max: number }
type PalaceConfig = { chestPenMinutes: number, chestSunbeams: number, chestFluff: number }

-- Fluff waiting in the pond at `now` (0 if it never started).
function Buildings.pondStock(cfg: PondConfig, since: number, now: number): number
	if since <= 0 or now <= since then
		return 0
	end
	return math.min(cfg.max, math.floor((now - since) / cfg.everySeconds))
end

-- Collecting: returns the fluff taken and the pond's new clock. A part-made
-- fluff carries over, unless the pond was full (then the clock restarts now).
function Buildings.pondCollect(cfg: PondConfig, since: number, now: number): (number, number)
	local stock = Buildings.pondStock(cfg, since, now)
	if stock <= 0 then
		return 0, since
	end
	if stock >= cfg.max then
		return stock, now
	end
	return stock, since + stock * cfg.everySeconds
end

-- The Palace chest for today, or nil if today's was already given. Sunbeams
-- are `chestPenMinutes` of the island's pen income, never under the floor.
function Buildings.palaceChest(
	cfg: PalaceConfig,
	lastDay: number,
	today: number,
	penRate: number
): (number?, number?)
	if lastDay >= today then
		return nil, nil
	end
	local rate = if type(penRate) == "number" and penRate == penRate and penRate > 0 then penRate else 0
	local sunbeams = math.max(cfg.chestSunbeams, math.floor(rate * 60 * cfg.chestPenMinutes))
	return sunbeams, cfg.chestFluff
end

return Buildings

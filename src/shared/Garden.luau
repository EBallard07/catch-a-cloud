--!strict
-- Pure garden rules (D16): plant, assign a cloud, grow, harvest. Each action
-- checks everything first and only then changes the data, so a refused action
-- changes nothing. No Roblox globals, so Lune tests every rule. GardenService
-- is the only caller that applies these to a save.

local Economy = if script then require(script.Parent.Economy) else require("./Economy")
local DataSchema = if script then require(script.Parent.DataSchema) else require("./DataSchema")

local Garden = {}

type Plant = { weather: string, price: number, growSeconds: number, reward: number, starter: boolean }
type Plants = { [string]: Plant }

local function plotAt(data: any, index: any): any
	if type(index) ~= "number" or index ~= math.floor(index) then
		return nil
	end
	return data.plots[index]
end

local function anyPlanted(data: any): boolean
	for _, plot in data.plots do
		if plot.seed ~= nil then
			return true
		end
	end
	return false
end
Garden.anyPlanted = anyPlanted

-- Seed price. Starter seeds are free for a new player's first harvests, and
-- also whenever the player can't afford one and has nothing growing, so nobody
-- can get stuck. Other plants always cost their price.
function Garden.seedPrice(
	plant: Plant,
	harvests: number,
	currency: number,
	planted: boolean,
	freeHarvests: number
): number
	if plant.starter and (harvests < freeHarvests or (currency < plant.price and not planted)) then
		return 0
	end
	return plant.price
end

-- Does this owned cloud bring `weather`? Sky World clouds count as one of the
-- three weathers (D25: Cotton Candy grows Sun Melons).
local function brings(cloud: any, weather: string): boolean
	return cloud ~= nil and DataSchema.weatherOf(cloud.type) == weather
end

-- uid of an owned cloud of `weather` that sits on no plot, lowest uid first.
function Garden.freeCloud(data: any, weather: string): string?
	local used = {}
	for _, plot in data.plots do
		if plot.cloudUid then
			used[plot.cloudUid] = true
		end
	end
	local best: string?, bestN = nil, math.huge
	for uid, cloud in data.clouds do
		local n = tonumber(uid) or math.huge
		if brings(cloud, weather) and not used[uid] and n < bestN then
			best, bestN = uid, n
		end
	end
	return best
end

-- Free clouds by weather, for the client view.
function Garden.freeCloudCounts(data: any): { [string]: number }
	local used = {}
	for _, plot in data.plots do
		if plot.cloudUid then
			used[plot.cloudUid] = true
		end
	end
	local counts = { Sunny = 0, Rainy = 0, Windy = 0 }
	for uid, cloud in data.clouds do
		local weather = DataSchema.weatherOf(cloud.type)
		if not used[uid] and weather then
			counts[weather] = (counts[weather] or 0) + 1
		end
	end
	return counts
end

-- Plants a seed. A cloud of the wrong weather is taken off the plot and a free
-- matching cloud, if the player has one, is put on it.
function Garden.plant(
	data: any,
	index: any,
	plantId: any,
	plants: Plants,
	freeHarvests: number
): (boolean, string?)
	local plot = plotAt(data, index)
	if not plot then
		return false, "bad_plot"
	end
	if not plot.unlocked then
		return false, "locked"
	end
	if plot.seed ~= nil then
		return false, "plot_busy"
	end
	local plant = type(plantId) == "string" and plants[plantId] or nil
	if not plant then
		return false, "bad_plant"
	end
	local price = Garden.seedPrice(plant, data.stats.harvests, data.currency, anyPlanted(data), freeHarvests)
	local balance = Economy.addToBalance(data.currency, -price, math.huge)
	if balance == nil then
		return false, "cant_afford"
	end

	data.currency = balance
	plot.seed = plantId
	plot.growth = 0
	if plot.cloudUid and not brings(data.clouds[plot.cloudUid], plant.weather) then
		plot.cloudUid = nil
	end
	if not plot.cloudUid then
		plot.cloudUid = Garden.freeCloud(data, plant.weather)
	end
	return true, nil
end

-- Puts a free cloud of the plant's weather on the plot (assign = true), or
-- takes the plot's cloud off (assign = false).
function Garden.assign(data: any, index: any, assign: any, plants: Plants): (boolean, string?)
	local plot = plotAt(data, index)
	if not plot or not plot.unlocked then
		return false, "bad_plot"
	end
	if assign == false then
		if not plot.cloudUid then
			return false, "no_cloud"
		end
		plot.cloudUid = nil
		return true, nil
	end
	if assign ~= true then
		return false, "bad_input"
	end
	local plant = plot.seed and plants[plot.seed]
	if not plant then
		return false, "no_seed"
	end
	if plot.cloudUid and brings(data.clouds[plot.cloudUid], plant.weather) then
		return false, "has_cloud"
	end
	local uid = Garden.freeCloud(data, plant.weather)
	if not uid then
		return false, "no_free_cloud"
	end
	plot.cloudUid = uid
	return true, nil
end

-- Harvests a grown plant. Returns the Sunbeams paid, or nil and a reason. The
-- cloud stays on the plot for the next seed. A Giant plant (D27 S4b, rolled by
-- the server) pays `giantMultiplier` times the reward.
function Garden.harvest(
	data: any,
	index: any,
	plants: Plants,
	maxBalance: number,
	giant: boolean?,
	giantMultiplier: number?
): (number?, string?)
	local plot = plotAt(data, index)
	if not plot or not plot.seed then
		return nil, "no_seed"
	end
	local plant = plants[plot.seed]
	if not plant then
		return nil, "bad_plant"
	end
	if plot.growth < 1 then
		return nil, "not_ready"
	end
	local reward = if giant then plant.reward * (giantMultiplier or 3) else plant.reward
	local balance = Economy.addToBalance(data.currency, reward, maxBalance)
	if balance == nil then
		return nil, "bad_balance"
	end
	data.currency = balance
	data.stats.harvests += 1
	plot.seed = nil
	plot.growth = 0
	return reward, nil
end

-- Growth from playing (D27 S4b): every catch gives each planted, unripe plot
-- `amount` growth, or `matchAmount` when the caught cloud brings the plant's
-- weather. No cloud needs to sit on the plot. Returns the plot numbers that grew.
function Garden.boost(
	data: any,
	weather: string?,
	plants: Plants,
	amount: number,
	matchAmount: number
): { number }
	local grew = {}
	for i, plot in data.plots do
		local plant = plot.seed and plants[plot.seed]
		if plant and plot.unlocked and plot.growth < 1 then
			local add = if weather ~= nil and plant.weather == weather then matchAmount else amount
			plot.growth = math.min(1, plot.growth + add)
			table.insert(grew, i)
		end
	end
	return grew
end

-- Watering a growing plant by tapping it (D27 S4b). The once-every-few-seconds
-- limit per plant lives in GardenService. Returns true if the plant grew.
function Garden.water(data: any, index: any, plants: Plants, amount: number): (boolean, string?)
	local plot = plotAt(data, index)
	if not plot or not plot.seed or not plants[plot.seed] then
		return false, "no_seed"
	end
	if plot.growth >= 1 then
		return false, "ready"
	end
	plot.growth = math.min(1, plot.growth + amount)
	return true, nil
end

-- Grows every plot that has a seed and a cloud of the matching weather.
-- `speed` multiplies growth (1 = normal; growth upgrades raise it). Returns
-- true if any plot changed. Before a save's first harvest a starter plant grows
-- in `firstSeconds` with no cloud needed (D27 S4b), so the first harvest lands
-- inside the first two minutes.
function Garden.grow(
	data: any,
	seconds: number,
	plants: Plants,
	speed: number,
	firstSeconds: number?
): boolean
	if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 then
		return false
	end
	local changed = false
	for _, plot in data.plots do
		local plant = plot.seed and plants[plot.seed]
		local cloud = plot.cloudUid and data.clouds[plot.cloudUid]
		local first = firstSeconds ~= nil and plant and plant.starter and data.stats.harvests == 0
		if plant and plot.growth < 1 and first then
			plot.growth = math.min(1, plot.growth + seconds / (firstSeconds :: number))
			changed = true
		elseif plant and brings(cloud, plant.weather) and plot.growth < 1 then
			plot.growth = math.min(1, plot.growth + seconds / plant.growSeconds * speed)
			changed = true
		end
	end
	return changed
end

return Garden

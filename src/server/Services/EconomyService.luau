--!strict
-- The only code that changes currency and fluff (D4, D17). A catch reward is
-- applied in one DataService.update: the cloud joins the collection (or, when
-- the collection is full, turns into bonus fluff), the catch is counted, and
-- fluff is paid within the anti-farm limits in Economy.fluffForCatch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local Economy = require(Shared:WaitForChild("Economy"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local DataConfig = require(Shared.Config:WaitForChild("DataConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local Sizes = require(Shared:WaitForChild("Sizes"))
local SizeConfig = require(Shared.Config:WaitForChild("SizeConfig"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))
local Variants = require(Shared:WaitForChild("Variants"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local RarityConfig = require(Shared.Config:WaitForChild("RarityConfig"))
local Worlds = require(Shared:WaitForChild("Worlds"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local BoostService = require(script.Parent:WaitForChild("BoostService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local InventoryService = require(script.Parent:WaitForChild("InventoryService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local EconomyService = {}

export type CatchReward = {
	granted: boolean,
	fluff: number,
	addedToCollection: boolean,
	uid: string?, -- the new cloud's uid, for the tow home (D31 S4)
	bookBonus: number, -- Sunbeams from a new Cloud Book entry (D23)
	newEntry: boolean,
	bookComplete: boolean, -- this catch finished its world's page
	bookPage: string?, -- the world whose page the entry is on (D25)
}

-- one Cloud Book page per world (D25): each cloud type of that world in every column
local PAGES: { [string]: { string } } = {}
for _, worldId in WorldConfig.Order do
	PAGES[worldId] =
		Variants.bookEntries(VariantConfig :: any, Worlds.cloudTypesIn(CloudTypes :: any, worldId))
end

-- When each cloud last paid each player fluff (os.clock time), this session only.
local lastFluffAt: { [Player]: { [string]: number } } = {}

local function totalCatches(data: DataSchema.Data): number
	local n = 0
	for _, count in data.stats.catches do
		n += count
	end
	return n
end

-- Rewards one successful catch. `granted` is false if the save is not available.
function EconomyService.rewardCatch(
	player: Player,
	cloud: { id: string, cloudType: string, isStarter: boolean, size: string? },
	variant: string?,
	tier: string?,
	lucky: boolean?
): CatchReward
	local reward: CatchReward = {
		granted = false,
		fluff = 0,
		addedToCollection = false,
		bookBonus = 0,
		newEntry = false,
		bookComplete = false,
	}
	local def = CloudTypes[cloud.cloudType]
	if not def then
		return reward
	end
	local paid = lastFluffAt[player]
	if not paid then
		paid = {}
		lastFluffAt[player] = paid
	end
	local clock = os.clock()

	local ok = DataService.update(player, function(data)
		-- work out everything first, then write, so a failure changes nothing
		local full = DataSchema.cloudCount(data) >= DataConfig.CollectionCap
		local fluff = Economy.fluffForCatch({
			baseFluff = def.fluff
				* Variants.fluffMultiplier(VariantConfig :: any, variant)
				* Rarity.fluffMultiplier(RarityConfig :: any, tier),
			isStarter = cloud.isStarter,
			priorCatches = totalCatches(data),
			lastFluffAt = paid[cloud.id],
			now = clock,
			recatchSeconds = EconomyConfig.FluffRecatchSeconds,
			collectionFull = full,
			fullBonus = EconomyConfig.CollectionFullBonusFluff,
		})
		local balance = Economy.addToBalance(data.fluff, fluff, EconomyConfig.MaxBalance)
		if balance == nil then
			fluff = 0
		end

		if not full then
			local uid = DataSchema.addCloud(
				data,
				cloud.cloudType,
				os.time(),
				DataConfig.CollectionCap,
				variant,
				tier,
				lucky,
				cloud.size -- D52
			)
			reward.addedToCollection = uid ~= nil
			reward.uid = uid
		end
		-- Cloud Book (D23): count the catch; a new entry pays Sunbeams once
		local key = Variants.bookKey(cloud.cloudType, variant)
		local page = (CloudTypes :: any)[cloud.cloudType].world :: string
		local bonus, isNew, complete =
			Variants.bookReward(VariantConfig :: any, data.book, key, PAGES[page] or {}, data.bookPages[page])
		bonus = BoostService.sunbeams(player, bonus) -- D7: 2x Sunbeams pass
		data.book[key] = (data.book[key] or 0) + 1
		-- D52: the book remembers the biggest size caught of each type
		local sizes = SizeConfig :: any
		if Sizes.rank(sizes, cloud.size) > Sizes.rank(sizes, data.bookSizes[cloud.cloudType]) then
			data.bookSizes[cloud.cloudType] = Sizes.of(sizes, cloud.size)
		end
		if complete then
			data.bookPages[page] = true -- pays once, even if the bonus didn't fit the balance
		end
		reward.bookPage = page
		local currency = if bonus > 0
			then Economy.addToBalance(data.currency, bonus, EconomyConfig.MaxBalance)
			else nil
		if currency ~= nil then
			data.currency = currency
			reward.bookBonus = bonus
		end
		reward.newEntry = isNew
		reward.bookComplete = complete
		data.stats.catches[cloud.cloudType] = (data.stats.catches[cloud.cloudType] or 0) + 1
		if balance ~= nil and fluff > 0 then
			data.fluff = balance
			paid[cloud.id] = clock
		end
		reward.fluff = fluff
	end)
	reward.granted = ok
	if not ok then
		reward.fluff = 0
		reward.addedToCollection = false
		reward.uid = nil
		reward.bookBonus = 0
		reward.newEntry = false
		reward.bookComplete = false
	end
	InventoryService.refresh(player)
	local data = DataService.read(player)
	if data then
		Telemetry.economy(
			player,
			"Source",
			"Fluff",
			reward.fluff,
			data.fluff,
			"Gameplay",
			"Catch_" .. cloud.cloudType
		)
		if reward.bookBonus > 0 then
			Telemetry.economy(
				player,
				"Source",
				"Sunbeams",
				reward.bookBonus,
				data.currency,
				"Gameplay",
				"Book_" .. Variants.bookKey(cloud.cloudType, variant)
			)
		end
	end
	return reward
end

function EconomyService.start()
	Players.PlayerRemoving:Connect(function(player)
		lastFluffAt[player] = nil
	end)
end

return EconomyService

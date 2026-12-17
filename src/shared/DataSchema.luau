--!strict
-- Saved player data (D5): the template, migrations, repair and validation.
-- Pure Luau with no Roblox globals so Lune can test every path. Only
-- DataService should call `load`; other code changes data through DataService.
--
-- Loading never touches the stored table: it migrates a deep copy, fills in
-- missing fields, repairs small numeric problems, validates the result, and
-- only then hands it back. Any failure returns nil and a reason instead.

local Intro = if script then require(script.Parent.Intro) else require("./Intro")
local Social = if script then require(script.Parent.Social) else require("./Social")
local Codes = if script then require(script.Parent.Codes) else require("./Codes")
local Collectables = if script then require(script.Parent.Collectables) else require("./Collectables")
local Transfer = if script then require(script.Parent.Transfer) else require("./Transfer")
local Island = if script then require(script.Parent.Island) else require("./Island")
local IslandConfig = if script
	then require(script.Parent.Config.IslandConfig)
	else require("./Config/IslandConfig")
local DecorConfig = if script
	then require(script.Parent.Config.DecorConfig)
	else require("./Config/DecorConfig")
local CollectableConfig = if script
	then require(script.Parent.Config.CollectableConfig)
	else require("./Config/CollectableConfig")
local DataConfig = if script then require(script.Parent.Config.DataConfig) else require("./Config/DataConfig")
local RarityConfig = if script
	then require(script.Parent.Config.RarityConfig)
	else require("./Config/RarityConfig")
local PenConfig = if script then require(script.Parent.Config.PenConfig) else require("./Config/PenConfig")
local SizeConfig = if script then require(script.Parent.Config.SizeConfig) else require("./Config/SizeConfig")
local UpgradeConfig = if script
	then require(script.Parent.Config.UpgradeConfig)
	else require("./Config/UpgradeConfig")
local RobuxConfig = if script
	then require(script.Parent.Config.RobuxConfig)
	else require("./Config/RobuxConfig")
local EconomyConfig = if script
	then require(script.Parent.Config.EconomyConfig)
	else require("./Config/EconomyConfig")
local CloudTypes = if script then require(script.Parent.Config.CloudTypes) else require("./Config/CloudTypes")
local Pens = if script then require(script.Parent.Pens) else require("./Pens")
local Worlds = if script then require(script.Parent.Worlds) else require("./Worlds")
local PlazaPlay = if script then require(script.Parent.PlazaPlay) else require("./PlazaPlay")
local Companions = if script then require(script.Parent.Companions) else require("./Companions")
local CompanionConfig = if script
	then require(script.Parent.Config.CompanionConfig)
	else require("./Config/CompanionConfig")
local PlazaConfig = if script
	then require(script.Parent.Config.PlazaConfig)
	else require("./Config/PlazaConfig")
local WorldConfig = if script
	then require(script.Parent.Config.WorldConfig)
	else require("./Config/WorldConfig")
local Kingdom = if script then require(script.Parent.Kingdom) else require("./Kingdom")
local KingdomConfig = if script
	then require(script.Parent.Config.KingdomConfig)
	else require("./Config/KingdomConfig")

local DataSchema = {}

DataSchema.VERSION = 2 -- D50 (2026-12-14): version 2 adds the Cloud Kingdom record
DataSchema.PLOT_COUNT = 6
DataSchema.NEW_UPGRADES = { "steady", "tow", "polish", "sense" } -- D53: filled in at 0 on older saves
DataSchema.STARTING_PLOTS = 3
DataSchema.CLOUD_TYPES = {
	"Sunny",
	"Rainy",
	"Windy",
	"CottonCandy",
	"Bubblegum",
	"MoonCloud",
	"StarPuff",
	"MistCloud",
	"PrismCloud",
	"Snowflake",
	"CocoaPuff",
	"Seafoam",
	"CoralPuff",
	-- 2026-12-16: a third type for every Sky World
	"SherbetSwirl",
	"NebulaCloud",
	"SunbowCloud",
	"SleetCloud",
	"TideCloud",
}
-- the garden weather each cloud type brings (D25); must match CloudTypes, a test checks
DataSchema.WEATHER = {
	Sunny = "Sunny",
	Rainy = "Rainy",
	Windy = "Windy",
	CottonCandy = "Sunny",
	Bubblegum = "Rainy",
	MoonCloud = "Windy",
	StarPuff = "Sunny",
	MistCloud = "Rainy",
	PrismCloud = "Windy",
	Snowflake = "Windy",
	CocoaPuff = "Sunny",
	Seafoam = "Rainy",
	CoralPuff = "Sunny",
	SherbetSwirl = "Windy",
	NebulaCloud = "Rainy",
	SunbowCloud = "Sunny",
	SleetCloud = "Rainy",
	TideCloud = "Windy",
} :: { [string]: string }
-- the Sky World each cloud type lives in (D25); must match CloudTypes, a test checks
DataSchema.WORLD = {
	Sunny = "Meadow",
	Rainy = "Meadow",
	Windy = "Meadow",
	CottonCandy = "CandySky",
	Bubblegum = "CandySky",
	MoonCloud = "StarryNight",
	StarPuff = "StarryNight",
	MistCloud = "RainbowFalls",
	PrismCloud = "RainbowFalls",
	Snowflake = "SnowglobeHills",
	CocoaPuff = "SnowglobeHills",
	Seafoam = "BubbleBay",
	CoralPuff = "BubbleBay",
	SherbetSwirl = "CandySky",
	NebulaCloud = "StarryNight",
	SunbowCloud = "RainbowFalls",
	SleetCloud = "SnowglobeHills",
	TideCloud = "BubbleBay",
} :: { [string]: string }
DataSchema.VARIANTS = { "Golden", "Rainbow" } -- D23; a cloud with no variant is "Normal"

local CLOUD_TYPE_SET = {}
for _, id in DataSchema.CLOUD_TYPES do
	CLOUD_TYPE_SET[id] = true
end
local VARIANT_SET = {}
for _, id in DataSchema.VARIANTS do
	VARIANT_SET[id] = true
end

export type Plot = { unlocked: boolean, seed: string?, growth: number, cloudUid: string? }
export type CloudEntry = {
	type: string,
	caughtAt: number,
	variant: string?,
	tier: string?,
	lucky: boolean?,
	size: string?,
} -- tier: D31, nil = Common; lucky: caught with paid luck (D7)
export type Data = {
	version: number,
	currency: number,
	fluff: number,
	clouds: { [string]: CloudEntry },
	nextCloudUid: number,
	plots: { Plot },
	upgrades: { net: number, plots: number, growth: number, [string]: number }, -- D53 adds steady, tow, polish, sense
	lastSeen: number,
	stats: { catches: { [string]: number }, harvests: number },
	purchases: { [string]: number }, -- reserved for Phase 6 receipt records
	plaza: PlazaPlay.State, -- D42: the Plaza obby, Easter eggs and today's play fluff
	companions: Companions.State, -- D43: companion pets owned, the one following you, event counters
	buildings: { pondSince: number, palaceDay: number }, -- D37: Fluff Pond clock (0 = not started), last Palace chest UTC day
	kingdom: Kingdom.State, -- D50: castle styles per piece, Sunbeam styles bought, castle colours
	book: { [string]: number }, -- D23 Cloud Book: "Sunny:Golden" -> times caught
	quests: { { id: string, progress: number } }, -- D24 Sky Quests on screen now
	questsDone: number,
	worlds: { [string]: boolean }, -- D25 Sky Worlds opened (D40: by goals; the hub is never stored)
	bookPages: { [string]: boolean }, -- D25 Cloud Book pages already finished (their bonus is paid)
	bookSizes: { [string]: string }, -- D52 Cloud Book: the biggest size caught of each cloud type
	pet: string?, -- D25 the cloud kind following the player, "CottonCandy:Golden"; cosmetic only
	critters: { [string]: boolean }, -- D25 critters found (each paid once)
	settings: { sound: number, noSnatch: boolean? }, -- D27 S3: sound 0 all on, 1 effects only, 2 off; D31 S5: true = "Let others snatch" off
	tips: { [string]: boolean }, -- D27 S4: Nimbus tips already heard (each said once)
	intro: { step: number, progress: number }, -- D27 S4b guided opening; step past the last = done
	island: Island.State, -- D27 S5 the sky island: level, decor slots, owned decor, hearts
	social: Social.State, -- D27 S6 today's waters and Hearts given to other islands
	codes: { [string]: boolean }, -- D28b limited-time codes already redeemed (normalized)
	devAccess: number, -- D28a the developer code version this save unlocked; 0 = none
	shop: Collectables.Shop, -- D28c owned and worn collectables, granted Robux receipts
	outbox: { [string]: Transfer.Entry }, -- D28d gifts and trades on their way out (see Transfer.luau)
	received: { string }, -- D28d transfer ids already received, newest 200
	pens: { [string]: Pens.Pen }, -- D31 cloud pens: slot ("1".."6") -> cloud uid and what it held when
	gardenRetired: boolean, -- D31 S3 the garden refund has been paid (plots stay saved, unused)
	alpha: boolean?, -- W5 closed-alpha tester (set once on load by DataSchema.markAlpha, never sold)
}

export type Migration = (data: any) -> any

-- A fresh profile. `lastSeen = 0` means "never seen", so a new player gets no
-- offline growth.
function DataSchema.template(): Data
	local plots = {}
	for i = 1, DataSchema.PLOT_COUNT do
		plots[i] = { unlocked = i <= DataSchema.STARTING_PLOTS, growth = 0 }
	end
	return {
		version = DataSchema.VERSION,
		currency = 0,
		fluff = 0,
		clouds = {},
		nextCloudUid = 1,
		plots = plots,
		upgrades = { net = 0, plots = 0, growth = 0, steady = 0, tow = 0, polish = 0, sense = 0 },
		lastSeen = 0,
		stats = {
			catches = {
				Sunny = 0,
				Rainy = 0,
				Windy = 0,
				CottonCandy = 0,
				Bubblegum = 0,
				MoonCloud = 0,
				StarPuff = 0,
				MistCloud = 0,
				PrismCloud = 0,
				Snowflake = 0,
				CocoaPuff = 0,
				Seafoam = 0,
				CoralPuff = 0,
				SherbetSwirl = 0,
				NebulaCloud = 0,
				SunbowCloud = 0,
				SleetCloud = 0,
				TideCloud = 0,
			},
			harvests = 0,
		},
		purchases = {},
		buildings = { pondSince = 0, palaceDay = 0 },
		kingdom = Kingdom.template(),
		plaza = PlazaPlay.template(),
		companions = Companions.template(),
		book = {},
		quests = {},
		questsDone = 0,
		worlds = {},
		bookPages = {},
		bookSizes = {},
		critters = {},
		settings = { sound = 0 },
		tips = {},
		intro = { step = 1, progress = 0 },
		island = Island.template(),
		social = Social.template(),
		codes = {},
		devAccess = 0,
		shop = Collectables.template(),
		outbox = {},
		pens = {},
		gardenRetired = false,
		received = {},
	}
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[deepCopy(k)] = deepCopy(v)
	end
	return copy
end
DataSchema.deepCopy = deepCopy

-- Adds any field the template has and the data lacks (new fields in later
-- updates). Never overwrites a value that is already there.
-- What the retired garden cost (D31 S3): every bought plots and growth tier
-- and each planted seed, at prices frozen here so a later price change can't
-- change the refund. Pure; returns Sunbeams, fluff.
local FROZEN_PLOTS = { { 30, 10 }, { 90, 30 }, { 220, 70 } }
local FROZEN_GROWTH = { { 40, 10 }, { 120, 35 }, { 300, 80 } }
-- each plant still in the ground, at its old seed price (Codex review)
local FROZEN_SEED: { [string]: number } = { SunMelon = 5, RainLily = 15, BreezeBerry = 30 }
local FROZEN_SEED_OTHER = 25 -- a seed name this build no longer knows
function DataSchema.gardenRefund(data: any): (number, number)
	local sunbeams, fluff = 0, 0
	local function tiers(list: { { number } }, level: any)
		local n = if type(level) == "number" and level == level
			then math.clamp(math.floor(level), 0, #list)
			else 0
		for i = 1, n do
			sunbeams += list[i][1]
			fluff += list[i][2]
		end
	end
	tiers(FROZEN_PLOTS, data.upgrades.plots)
	tiers(FROZEN_GROWTH, data.upgrades.growth)
	for _, plot in data.plots do
		if type(plot) == "table" and type(plot.seed) == "string" then
			sunbeams += FROZEN_SEED[plot.seed] or FROZEN_SEED_OTHER
		end
	end
	return sunbeams, fluff
end

-- What Pens.luau needs from config (D31).
local penCtx: any = nil
function DataSchema.penCtx(): Pens.Ctx
	if not penCtx then
		penCtx = { cfg = PenConfig, cloudTypes = CloudTypes, rarity = RarityConfig, sizes = SizeConfig }
	end
	return penCtx
end

-- D53 Pen Polish: the pen income multiplier a save's polish level gives.
function DataSchema.polishOf(data: any): number
	local tiers = UpgradeConfig.polish.tiers
	local level = type(data.upgrades) == "table" and data.upgrades.polish
	if type(level) ~= "number" or level < 1 then
		return 1
	end
	return tiers[math.min(math.floor(level), #tiers)].effect
end

local function reconcile(target: { [any]: any }, template: { [any]: any })
	for key, value in template do
		if target[key] == nil then
			target[key] = deepCopy(value)
		elseif type(value) == "table" and type(target[key]) == "table" then
			reconcile(target[key], value)
		end
	end
end

-- Whole number, not negative, not NaN or infinite; anything else becomes 0.
local function cleanCount(value: any): any
	if type(value) ~= "number" then
		return value -- wrong types are left for validate() to reject
	end
	if value ~= value or math.abs(value) == math.huge then
		return 0
	end
	return math.max(0, math.floor(value))
end

-- Fixes small problems that are safe to fix without losing anything.
local function repair(data: any)
	data.currency = cleanCount(data.currency)
	data.fluff = cleanCount(data.fluff)
	if type(data.nextCloudUid) == "number" then
		data.nextCloudUid = math.max(1, cleanCount(data.nextCloudUid))
		-- the next uid must never collide with a cloud the player already owns
		if type(data.clouds) == "table" then
			for uid in data.clouds do
				local n = tonumber(uid)
				if n and n >= data.nextCloudUid then
					data.nextCloudUid = math.floor(n) + 1
				end
			end
		end
	end
	if type(data.upgrades) == "table" then
		for key, level in data.upgrades do
			data.upgrades[key] = cleanCount(level)
		end
		-- D53: saves from before the new upgrade tracks start them at level 0
		for _, key in DataSchema.NEW_UPGRADES do
			if data.upgrades[key] == nil then
				data.upgrades[key] = 0
			end
		end
	end
	-- D52: a biggest-size record that names an unknown cloud or size is dropped
	if type(data.bookSizes) == "table" then
		for key, size in data.bookSizes do
			if not CLOUD_TYPE_SET[key] or type(size) ~= "string" or not (SizeConfig :: any).Sizes[size] then
				data.bookSizes[key] = nil
			end
		end
	end
	if type(data.book) == "table" then
		for key, n in data.book do
			data.book[key] = cleanCount(n)
		end
		-- a page whose entries are all caught is finished, so its bonus can never pay
		-- again; this marks Meadow done for books filled before pages existed (D25)
		if type(data.bookPages) == "table" then
			for world, entries in DataSchema.bookPageEntries() do
				local full = true
				for _, key in entries do
					local n = data.book[key]
					if type(n) ~= "number" or n <= 0 then
						full = false
						break
					end
				end
				if full then
					data.bookPages[world] = true
				end
			end
		end
	end
	-- a pet must be a kind of cloud the player still owns (D25)
	if data.pet ~= nil then
		local owned = false
		if type(data.pet) == "string" and type(data.clouds) == "table" then
			for _, cloud in data.clouds do
				local ok = type(cloud) == "table"
					and type(cloud.type) == "string"
					and (cloud.variant == nil or type(cloud.variant) == "string")
				if ok and (cloud.type .. ":" .. (cloud.variant or "Normal")) == data.pet then
					owned = true
					break
				end
			end
		end
		if not owned then
			data.pet = nil
		end
	end
	-- settings are never worth losing a save over: anything odd becomes the default (D27 S3)
	if type(data.settings) ~= "table" then
		data.settings = { sound = 0 }
	end
	local sound = data.settings.sound
	if sound ~= 0 and sound ~= 1 and sound ~= 2 then
		data.settings.sound = 0
	end
	if data.settings.noSnatch ~= true then
		data.settings.noSnatch = nil -- D31 S5: only an opt-out is stored
	end
	-- tips heard are a nicety: junk entries are dropped, never fatal (D27 S4)
	if type(data.tips) ~= "table" then
		data.tips = {}
	end
	local keptTips = {}
	local tipCount = 0
	for key, heard in data.tips do
		if type(key) == "string" and #key <= 32 and heard == true and tipCount < 32 then
			keptTips[key] = true
			tipCount += 1
		end
	end
	data.tips = keptTips
	-- the guided opening (D27 S4b): a broken value ends it, and a player who
	-- already has catches before it started (an older save) skips it
	data.intro = Intro.clean(data.intro)
	if data.intro.step == 1 and data.intro.progress == 0 and type(data.stats) == "table" then
		local catches = data.stats.catches
		if type(catches) == "table" then
			for _, n in catches do
				if type(n) == "number" and n > 0 then
					data.intro = { step = #Intro.STEPS + 1, progress = 0 }
					break
				end
			end
		end
	end
	data.island = Island.clean(data.island, IslandConfig :: any, DecorConfig :: any, Transfer.REFUND_ROOM) -- D27 S5
	data.social = Social.clean(data.social) -- D27 S6
	data.codes = Codes.clean(data.codes) -- D28b
	local dev = data.devAccess
	data.devAccess = if type(dev) == "number" and dev >= 0 and dev == math.floor(dev) then dev else 0 -- D28a
	data.shop = Collectables.clean(data.shop, CollectableConfig, Transfer.REFUND_ROOM) -- D28c
	-- D28d: a broken outbox entry gives its items back, never drops them
	local outbox, orphans = Transfer.cleanOutbox(data.outbox, DataSchema.transferConfig())
	data.outbox = outbox
	data.received = Transfer.cleanReceived(data.received)
	for _, bundle in orphans do
		Transfer.add(
			data,
			bundle,
			DataSchema.transferConfig(),
			DataSchema.addCloud,
			os.time(),
			DataConfig.CollectionCap,
			true
		)
	end
	data.questsDone = cleanCount(data.questsDone)
	if type(data.quests) == "table" then
		for _, quest in data.quests do
			if type(quest) == "table" then
				quest.progress = cleanCount(quest.progress)
			end
		end
	end
	if type(data.stats) == "table" then
		data.stats.harvests = cleanCount(data.stats.harvests)
		if type(data.stats.catches) == "table" then
			for key, n in data.stats.catches do
				data.stats.catches[key] = cleanCount(n)
			end
		end
	end
	-- a plot may only point at a cloud the player owns, and each cloud may sit on one plot
	if type(data.plots) == "table" and type(data.clouds) == "table" then
		local used = {}
		for _, plot in data.plots do
			if type(plot) == "table" then
				local uid = plot.cloudUid
				if uid ~= nil and (data.clouds[uid] == nil or used[uid]) then
					plot.cloudUid = nil
				elseif uid ~= nil then
					used[uid] = true
				end
				if type(plot.growth) == "number" then
					plot.growth = if plot.growth ~= plot.growth then 0 else math.clamp(plot.growth, 0, 1)
				end
			end
		end
	end
	-- D31 S3: the garden is retired. Once per save, pay back what it cost and
	-- clear it; plots stay saved (an older build still loads this save)
	if
		data.gardenRetired == false
		and type(data.plots) == "table"
		and type(data.upgrades) == "table"
		and type(data.currency) == "number" -- wrong types are left for validate() to reject
		and type(data.fluff) == "number"
	then
		local sunbeams, fluff = DataSchema.gardenRefund(data)
		data.currency = math.min(data.currency + sunbeams, EconomyConfig.MaxBalance)
		data.fluff = math.min(data.fluff + fluff, EconomyConfig.MaxBalance)
		for _, plot in data.plots do
			if type(plot) == "table" then
				plot.seed = nil
				plot.growth = 0
				plot.cloudUid = nil
			end
		end
		data.upgrades.plots = 0
		data.upgrades.growth = 0
		data.gardenRetired = true
	end
	-- D42: the plaza table keeps known eggs and sane numbers
	data.plaza = PlazaPlay.clean(data.plaza, PlazaConfig)
	-- D50: known pieces and styles, Sunbeam styles only as bought, colours in range
	data.kingdom = Kingdom.clean(data.kingdom, KingdomConfig)
	-- D43: known companions only, and the one following you must be owned
	data.companions = Companions.clean(data.companions, CompanionConfig)
	-- D31: pens hold only open slots and clouds the player owns, one pen each
	if type(data.clouds) == "table" then
		-- D7: a pen from the Extra Pen pass is kept (ownership is checked later)
		data.pens = Pens.clean(data.pens, DataSchema.penCtx(), data, os.time(), RobuxConfig.MaxExtraPens)
	end
end

local function isCount(value: any): boolean
	return type(value) == "number" and value >= 0 and value == math.floor(value)
end

-- W5 (Emile approved 2026-12-17): decides the closed-alpha tester flag once,
-- the first time a save loads without it. A save that has been played before
-- (lastSeen > 0) was made before this field existed, so it is a tester's; a
-- brand-new save is a tester's only before `cutoff`. Once set it never changes.
function DataSchema.markAlpha(data: any, now: number, cutoff: number)
	if type(data.alpha) == "boolean" then
		return
	end
	local played = type(data.lastSeen) == "number" and data.lastSeen > 0
	data.alpha = played or now < cutoff
end

-- Returns true, or false and the first problem found.
function DataSchema.validate(data: any): (boolean, string?)
	if type(data) ~= "table" then
		return false, "not_a_table"
	end
	if data.version ~= DataSchema.VERSION then
		return false, "wrong_version"
	end
	if not isCount(data.currency) or not isCount(data.fluff) then
		return false, "bad_currency"
	end
	if not isCount(data.nextCloudUid) or type(data.lastSeen) ~= "number" then
		return false, "bad_counters"
	end
	if type(data.clouds) ~= "table" then
		return false, "bad_clouds"
	end
	for uid, cloud in data.clouds do
		if type(uid) ~= "string" or type(cloud) ~= "table" then
			return false, "bad_cloud_entry"
		end
		if not CLOUD_TYPE_SET[cloud.type] or type(cloud.caughtAt) ~= "number" then
			return false, "bad_cloud_entry"
		end
		if cloud.variant ~= nil and not VARIANT_SET[cloud.variant] then
			return false, "bad_cloud_entry"
		end
		if cloud.tier ~= nil and not (RarityConfig :: any).Tiers[cloud.tier] then
			return false, "bad_cloud_entry"
		end
		if cloud.lucky ~= nil and cloud.lucky ~= true then
			return false, "bad_cloud_entry"
		end
		-- D52: nil is Little; a saved size must be a real one bigger than Little
		if
			cloud.size ~= nil
			and (not (SizeConfig :: any).Sizes[cloud.size] or cloud.size == SizeConfig.PlainSize)
		then
			return false, "bad_cloud_entry"
		end
	end
	if type(data.plots) ~= "table" or #data.plots ~= DataSchema.PLOT_COUNT then
		return false, "bad_plots"
	end
	for _, plot in data.plots do
		if type(plot) ~= "table" or type(plot.unlocked) ~= "boolean" or type(plot.growth) ~= "number" then
			return false, "bad_plot"
		end
		if plot.seed ~= nil and type(plot.seed) ~= "string" then
			return false, "bad_plot"
		end
	end
	local up = data.upgrades
	if type(up) ~= "table" or not isCount(up.net) or not isCount(up.plots) or not isCount(up.growth) then
		return false, "bad_upgrades"
	end
	if
		type(data.stats) ~= "table"
		or type(data.stats.catches) ~= "table"
		or not isCount(data.stats.harvests)
	then
		return false, "bad_stats"
	end
	if type(data.purchases) ~= "table" then
		return false, "bad_purchases"
	end
	if
		type(data.buildings) ~= "table"
		or not isCount(data.buildings.pondSince)
		or not isCount(data.buildings.palaceDay)
	then
		return false, "bad_buildings"
	end
	if
		type(data.plaza) ~= "table"
		or type(data.plaza.obby) ~= "boolean"
		or type(data.plaza.eggs) ~= "table"
		or not isCount(data.plaza.obbyDay)
		or not isCount(data.plaza.playDay)
		or not isCount(data.plaza.playFluff)
	then
		return false, "bad_plaza"
	end
	if
		type(data.companions) ~= "table"
		or type(data.companions.owned) ~= "table"
		or type(data.companions.events) ~= "table"
		or (data.companions.equipped ~= nil and type(data.companions.equipped) ~= "string")
	then
		return false, "bad_companions"
	end
	if
		type(data.kingdom) ~= "table"
		or type(data.kingdom.styles) ~= "table"
		or type(data.kingdom.owned) ~= "table"
		or type(data.kingdom.colours) ~= "table"
	then
		return false, "bad_kingdom"
	end
	if type(data.book) ~= "table" then
		return false, "bad_book"
	end
	for key, n in data.book do
		if type(key) ~= "string" or #key > 32 or not isCount(n) then
			return false, "bad_book"
		end
	end
	if type(data.quests) ~= "table" or #data.quests > 8 or not isCount(data.questsDone) then
		return false, "bad_quests"
	end
	for key, quest in data.quests do
		if type(key) ~= "number" or type(quest) ~= "table" then
			return false, "bad_quests"
		end
		if type(quest.id) ~= "string" or #quest.id > 32 or not isCount(quest.progress) then
			return false, "bad_quests"
		end
	end
	if type(data.worlds) ~= "table" then
		return false, "bad_worlds"
	end
	for key, open in data.worlds do
		if type(key) ~= "string" or #key > 32 or open ~= true then
			return false, "bad_worlds"
		end
	end
	if data.pet ~= nil and (type(data.pet) ~= "string" or #data.pet > 32) then
		return false, "bad_pet"
	end
	if type(data.critters) ~= "table" then
		return false, "bad_critters"
	end
	for key, found in data.critters do
		if type(key) ~= "string" or #key > 32 or found ~= true then
			return false, "bad_critters"
		end
	end
	if type(data.bookSizes) ~= "table" then
		return false, "bad_book_sizes"
	end
	if type(data.bookPages) ~= "table" then
		return false, "bad_book_pages"
	end
	local settings = data.settings
	if
		type(settings) ~= "table"
		or (settings.sound ~= 0 and settings.sound ~= 1 and settings.sound ~= 2)
		or (settings.noSnatch ~= nil and type(settings.noSnatch) ~= "boolean")
	then
		return false, "bad_settings"
	end
	if type(data.tips) ~= "table" then
		return false, "bad_tips"
	end
	local intro = data.intro
	if type(intro) ~= "table" or not isCount(intro.step) or not isCount(intro.progress) or intro.step < 1 then
		return false, "bad_intro"
	end
	local island = data.island
	if
		type(island) ~= "table"
		or not isCount(island.level)
		or island.level < 1
		or not isCount(island.hearts)
		or type(island.decor) ~= "table"
		or type(island.items) ~= "table"
	then
		return false, "bad_island"
	end
	local social = data.social
	if
		type(social) ~= "table"
		or not isCount(social.day)
		or not isCount(social.waters)
		or type(social.watered) ~= "table"
		or type(social.hearts) ~= "table"
	then
		return false, "bad_social"
	end
	if type(data.codes) ~= "table" then
		return false, "bad_codes"
	end
	if not isCount(data.devAccess) then
		return false, "bad_dev"
	end
	if
		type(data.shop) ~= "table"
		or type(data.shop.owned) ~= "table"
		or type(data.shop.equipped) ~= "table"
	then
		return false, "bad_shop"
	end
	if type(data.outbox) ~= "table" or type(data.received) ~= "table" then
		return false, "bad_transfer"
	end
	if type(data.pens) ~= "table" or type(data.gardenRetired) ~= "boolean" then
		return false, "bad_pens"
	end
	for slot, pen in data.pens do
		if
			type(slot) ~= "string"
			or type(pen) ~= "table"
			or type(pen.uid) ~= "string"
			or data.clouds[pen.uid] == nil
			or type(pen.pending) ~= "number"
			or type(pen.since) ~= "number"
		then
			return false, "bad_pens"
		end
	end
	for key, heard in data.tips do
		if type(key) ~= "string" or #key > 32 or heard ~= true then
			return false, "bad_tips"
		end
	end
	for key, done in data.bookPages do
		if type(key) ~= "string" or #key > 32 or done ~= true then
			return false, "bad_book_pages"
		end
	end
	return true, nil
end

-- Every Cloud Book page: world id -> its entries ("Sunny:Golden", ...), each
-- cloud type of that world in Normal and every variant. Pure, for repair and tests;
-- the server and BookUI build the same pages from CloudTypes and VariantConfig.
function DataSchema.bookPageEntries(): { [string]: { string } }
	local pages: { [string]: { string } } = {}
	for _, cloudType in DataSchema.CLOUD_TYPES do
		local world = DataSchema.WORLD[cloudType]
		if world then
			pages[world] = pages[world] or {}
			table.insert(pages[world], cloudType .. ":Normal")
			for _, variant in DataSchema.VARIANTS do
				table.insert(pages[world], cloudType .. ":" .. variant)
			end
		end
	end
	return pages
end

-- The garden weather of a cloud type, or nil for an unknown type.
-- D43: what the Inventory's Pets tab needs: owned, followed, and progress.
local function companionView(data: any): any
	local progress = {}
	for _, id in CompanionConfig.Order do
		local have, need = Companions.progress(CompanionConfig, data, id, CloudTypes :: any)
		progress[id] = { have = have, need = need, counting = data.companions.events[id] ~= nil }
	end
	return {
		owned = table.clone(data.companions.owned),
		equipped = data.companions.equipped,
		progress = progress,
	}
end

function DataSchema.weatherOf(cloudType: any): string?
	return if type(cloudType) == "string" then DataSchema.WEATHER[cloudType] else nil
end

-- Upgrades from version n to n + 1 live at index n. Each must return the new
-- table with `version` set to n + 1.
DataSchema.MIGRATIONS = {
	-- D50 (Emile approved 2026-12-14): the Cloud Kingdom record. Every castle
	-- piece starts in the default style with the style's own colours; nothing
	-- else changes, so decor keeps its slot numbers.
	[1] = function(data: any): any
		data.kingdom = Kingdom.template()
		data.version = 2
		return data
	end,
} :: { [number]: Migration }

-- Loads stored data with explicit migrations and target version (for tests).
function DataSchema.loadWith(raw: any, migrations: { [number]: Migration }, target: number): (any, string?)
	if type(raw) ~= "table" then
		return nil, "not_a_table"
	end
	local version = raw.version
	if type(version) ~= "number" or version ~= math.floor(version) or version < 1 then
		return nil, "bad_version"
	end
	if version > target then
		return nil, "future_version" -- saved by a newer build: never downgrade
	end
	local data = deepCopy(raw)
	while data.version < target do
		local from = data.version
		local step = migrations[from]
		if not step then
			return nil, "missing_migration_" .. from
		end
		local ok, result = pcall(step, data)
		if not ok or type(result) ~= "table" or result.version ~= from + 1 then
			return nil, "migration_failed_" .. from
		end
		data = result
	end
	return data, nil
end

-- Full load used by DataService: migrate a copy, fill gaps, repair, validate.
function DataSchema.load(raw: any): (Data?, string?)
	local data, err = DataSchema.loadWith(raw, DataSchema.MIGRATIONS, DataSchema.VERSION)
	if not data then
		return nil, err
	end
	reconcile(data, DataSchema.template())
	repair(data)
	DataSchema.markAlpha(data, os.time(), DataConfig.AlphaCutoffUtc)
	local ok, problem = DataSchema.validate(data)
	if not ok then
		return nil, problem
	end
	return data :: Data, nil
end

-- Seconds of offline time to credit: 0 for a missing, broken or future
-- timestamp, otherwise the gap clamped to `cap`.
function DataSchema.offlineSeconds(lastSeen: any, now: number, cap: number): number
	if type(lastSeen) ~= "number" or lastSeen ~= lastSeen or lastSeen <= 0 then
		return 0
	end
	local gap = now - lastSeen
	if gap ~= gap or gap <= 0 then
		return 0
	end
	return math.min(gap, cap)
end

function DataSchema.cloudCount(data: Data): number
	local n = 0
	for _ in data.clouds do
		n += 1
	end
	return n
end

-- Adds a caught cloud. Returns its uid, or nil if the collection is full or
-- the type is unknown. Owned clouds are never removed to make room.
-- `variant` is "Golden" or "Rainbow" (D23), or nil for a normal cloud.
-- `tier` is a rarity tier (D31); nil or the lowest tier is stored as nil.
-- `lucky` marks a cloud caught with paid luck (D7); it keeps the mark for life.
function DataSchema.addCloud(
	data: Data,
	cloudType: string,
	now: number,
	cap: number,
	variant: string?,
	tier: string?,
	lucky: boolean?,
	size: string?
): string?
	if not CLOUD_TYPE_SET[cloudType] or DataSchema.cloudCount(data) >= cap then
		return nil
	end
	if variant ~= nil and not VARIANT_SET[variant] then
		return nil
	end
	if tier ~= nil and not (RarityConfig :: any).Tiers[tier] then
		return nil
	end
	if tier == (RarityConfig :: any).Order[1] then
		tier = nil -- Common is the default; saves stay small
	end
	-- D52: an unknown size is refused like an unknown tier; Little is saved as nil
	if size ~= nil and not (SizeConfig :: any).Sizes[size] then
		return nil
	end
	if size == SizeConfig.PlainSize then
		size = nil
	end
	local uid = tostring(data.nextCloudUid)
	data.nextCloudUid += 1
	data.clouds[uid] = {
		type = cloudType,
		caughtAt = now,
		variant = variant,
		tier = tier,
		lucky = if lucky == true then true else nil,
		size = size,
	}
	return uid
end

-- What Transfer.luau needs from config (D28d).
local transferCfg: any = nil
function DataSchema.transferConfig(): Transfer.Config
	if not transferCfg then
		transferCfg = {
			decorItems = DecorConfig.Items,
			decorMax = DecorConfig.MaxOwned,
			items = (CollectableConfig :: any).Items,
			itemMax = CollectableConfig.MaxOwned,
			cloudTypes = CLOUD_TYPE_SET,
			variants = VARIANT_SET,
			tiers = (RarityConfig :: any).Tiers,
			sizes = (SizeConfig :: any).Sizes,
			plainSize = SizeConfig.PlainSize,
		}
	end
	return transferCfg
end

-- D48: Island Score points from the castle styles a save has.
function DataSchema.kingdomPoints(data: any): number
	return Kingdom.points(KingdomConfig, data, CloudTypes :: any)
end

-- The trimmed copy sent to the client for display. Never read back.
-- `away` is the set of uids out on loan (server only, see Loaned.luau): they
-- are left out of cloudStacks, so the picker and trade screen don't offer them.
function DataSchema.view(data: Data, away: { [string]: boolean }?): { [string]: any }
	local byType = {}
	for _, id in DataSchema.CLOUD_TYPES do
		byType[id] = 0
	end
	local kinds = {}
	local stacks = {}
	local penned = Pens.penned(data)
	-- D40: how far this save is on each shut Sky World's goals
	local goals = {}
	for _, id in (WorldConfig :: any).Order do
		if not Worlds.isOpen(WorldConfig :: any, data, id) then
			goals[id] = Worlds.progress(WorldConfig :: any, data, id, CloudTypes :: any)
		end
	end
	-- D31: each pen's cloud, rate and what it held when, so the client can count up
	local pens = {}
	local penCtx = DataSchema.penCtx()
	local polish = DataSchema.polishOf(data)
	if polish ~= 1 then
		penCtx = table.clone(penCtx :: any)
		penCtx.polish = polish -- D53 Pen Polish
	end
	for slot, pen in data.pens do
		local cloud = data.clouds[pen.uid]
		pens[slot] = {
			stack = Transfer.stackKey(cloud),
			rate = Pens.penRate(penCtx, cloud, slot, data.island.level),
			pending = pen.pending,
			since = pen.since,
		}
	end
	for uid, cloud in data.clouds do
		byType[cloud.type] = (byType[cloud.type] or 0) + 1
		local kind = cloud.type .. ":" .. (cloud.variant or "Normal")
		kinds[kind] = (kinds[kind] or 0) + 1
		if not penned[uid] and not (away and away[uid]) then
			local stack = Transfer.stackKey(cloud)
			stacks[stack] = (stacks[stack] or 0) + 1
		end
	end
	return {
		currency = data.currency,
		fluff = data.fluff,
		clouds = byType,
		cloudTotal = DataSchema.cloudCount(data),
		upgrades = deepCopy(data.upgrades),
		book = deepCopy(data.book),
		quests = deepCopy(data.quests),
		worlds = deepCopy(data.worlds),
		worldGoals = goals, -- D40: progress on each shut world's goals
		plaza = { obby = data.plaza.obby, eggs = table.clone(data.plaza.eggs) }, -- D42
		companions = companionView(data), -- D43
		bookPages = deepCopy(data.bookPages),
		bookSizes = deepCopy(data.bookSizes), -- D52
		cloudKinds = kinds, -- D25 pet choices: "CottonCandy:Golden" -> how many owned
		cloudStacks = stacks, -- D31 trade and pen choices: "CottonCandy:Golden:Epic" -> how many free (not in a pen)
		pens = pens, -- D31 slot -> { stack, rate, pending, since }
		penCount = Pens.count(PenConfig, data.island.level),
		penRate = Pens.totalRate(DataSchema.penCtx(), data),
		pet = data.pet,
		critters = deepCopy(data.critters),
		settings = deepCopy(data.settings),
		tips = deepCopy(data.tips),
		intro = deepCopy(data.intro),
		island = deepCopy(data.island),
		islandScore = Island.score(
			data,
			IslandConfig :: any,
			DecorConfig :: any,
			DataSchema.kingdomPoints(data)
		),
		kingdom = Kingdom.view(KingdomConfig, data, CloudTypes :: any), -- D47
		catchTotal = Island.totalCatches(data),
		owned = deepCopy(data.shop.owned), -- D28c collectables (receipts stay on the server)
		equipped = deepCopy(data.shop.equipped),
	}
end

return DataSchema

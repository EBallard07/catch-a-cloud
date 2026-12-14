--!strict
-- Server bootstrap. Each service exposes init() (set up state) and start()
-- (connect events). Order matters: saving first, then world, clouds, catching, pens.

local Services = script:WaitForChild("Services")

-- the template shelf leaves Workspace before anything else runs (D18)
local Assets = require(script:WaitForChild("Assets")) :: any
Assets.init()

local order = {
	"Telemetry",
	"DataService",
	"BoostService", -- D7: passes, Roblox policy and Server Luck (all off until Emile creates them)
	"WorldService",
	"InventoryService",
	"EconomyService",
	"CloudService",
	"QuestService",
	"IntroService",
	"StormService",
	"DropService",
	"CatchService",
	"PenService", -- D31: pens replace the garden
	"TowService", -- D31 S4: caught clouds float home and dock in a pen
	"SnatchService", -- D31 S5: soft stealing and the pen lock
	"FuseService", -- D31 S6: three of a cloud fuse into the next tier
	"UpgradeService",
	"PetService",
	"CritterService",
	"SettingsService",
	"IslandService",
	"BuildingService", -- D37: island buildings with live effects
	"KingdomService", -- D46 to D51: the Cloud Kingdom castle, styles and colours
	"SocialService",
	"DevService",
	"CodeService",
	"ShopService",
	"TradeService",
	"PlayService",
	"PlazaService", -- D42: the Plaza obby, minigames and Easter eggs
	"BoutiqueService", -- D54: the Sky Boutique (Roblox Marketplace wearables, try-on)
	"CompanionService", -- D43: companion pets earned from goals and events
}

local loaded = {}
for _, name in order do
	local service = require(Services:WaitForChild(name)) :: any
	loaded[name] = service
	if service.init then
		service.init()
	end
end
for _, name in order do
	local service = loaded[name]
	if service.start then
		task.spawn(service.start)
	end
end

print("[CatchTheCloud] server started")

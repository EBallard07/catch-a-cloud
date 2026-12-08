--!strict
-- Server bootstrap. Each service exposes init() (set up state) and start()
-- (connect events). Order matters: saving first, then world, clouds, catching, garden.

local Services = script:WaitForChild("Services")

-- the template shelf leaves Workspace before anything else runs (D18)
local Assets = require(script:WaitForChild("Assets")) :: any
Assets.init()

local order = {
	"Telemetry",
	"DataService",
	"WorldService",
	"InventoryService",
	"EconomyService",
	"CloudService",
	"QuestService",
	"IntroService",
	"StormService",
	"DropService",
	"CatchService",
	"PenService", -- D31: pens replace the garden (GardenService is no longer started)
	"UpgradeService",
	"PetService",
	"CritterService",
	"SettingsService",
	"IslandService",
	"SocialService",
	"DevService",
	"CodeService",
	"ShopService",
	"TradeService",
	"PlayService",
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

print("[CatchTheCloud] server started (Phase 2 in progress)")

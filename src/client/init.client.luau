--!strict
-- Client bootstrap. Controllers draw and collect input; the server decides outcomes.

local Controllers = script:WaitForChild("Controllers")

local order = {
	"AmbienceController",
	"HudController",
	"SoundController",
	"CloudVisualController",
	"CloudSizeController", -- D52 size tags, D53 Cloud Sense
	"EffectsController",
	"MinigameUI",
	"RevealUI",
	"CatchController",
	"SpawnController",
	"GuideController",
	"PenController", -- D31: pens replace the garden
	"TowController", -- D31 S4: tow it home
	"SnatchController", -- D31 S5: soft stealing and the pen lock
	"UpgradeUI",
	"BookUI",
	"QuestUI",
	"StormController",
	"DropController",
	"PortalController",
	"NextUpController", -- 2026-12-16: the next island level and next Sky World, with a beam to its gate
	"TutorialController", -- W1: louder guided start and How to play cards
	"WorldLookController",
	"WorldAmbienceController",
	"BounceController",
	"StarTrailController",
	"BubbleRideController",
	"PetController",
	"NimbusController",
	"PetUI",
	"CritterController",
	"StickerUI",
	"IslandUI",
	"IslandLifeController",
	"VisitUI",
	"DevUI",
	"CodesUI",
	"ChatTagController", -- D7: VIP and Supporter chat names
	"BuildingsController", -- D37: island building news
	"ShopUI",
	"BoutiqueUI", -- D54: the Sky Boutique shelf (drawn inside the Inventory)
	"InventoryUI", -- D44: everything you own in one window
	"CompanionController", -- D43: companion pets
	"TradeUI",
	"GlideController",
	"HomeFadeController", -- D36: home islands come and go with their owners
	"PlazaController", -- D36: the grown plaza's stage, showcase and Gift Post
	"PlazaPlayController", -- D42: Sunbeam Dash, Fluff Toss and the plaza play news
}
local loaded = {}
for _, name in order do
	local controller = require(Controllers:WaitForChild(name)) :: any
	loaded[name] = controller
	if controller.init then
		controller.init()
	end
end
for _, name in order do
	local controller = loaded[name]
	if controller.start then
		task.spawn(controller.start)
	end
end

--!strict
-- Island themes (D7): each theme repaints a home island from a Sky World's
-- Codex palette, looks only, never sold for Sunbeams.
local IslandTheme = require("../src/shared/IslandTheme")
local CollectableConfig = require("../src/shared/Config/CollectableConfig")
local Collectables = require("../src/shared/Collectables")
local WorldConfig = require("../src/shared/Config/WorldConfig")

local tests = {}

local function themes(): { any }
	local list = {}
	for _, item in (CollectableConfig :: any).Items do
		if item.slot == "theme" then
			table.insert(list, item)
		end
	end
	return list
end

tests["IslandTheme: every theme is a Robux look with a real palette"] = function()
	local list = themes()
	assert(#list >= 4, "the island themes are in the shop")
	assert(table.find((CollectableConfig :: any).Slots, "theme"), "theme is a slot")
	for _, item in list do
		assert(item.robuxProduct ~= nil, item.id .. " is a Robux look")
		assert(item.sunbeams == nil and item.fluff == nil, item.id .. " is not sold for Sunbeams or fluff")
		assert(item.effect == nil, item.id .. " is looks only")
		assert((WorldConfig :: any).Worlds[item.theme] ~= nil, item.id .. " names a Sky World")
		for _, role in { "surface", "edge", "underside", "trail" } do
			assert(IslandTheme.paint(item.theme, role) ~= nil, item.id .. " paints " .. role)
		end
	end
end

tests["IslandTheme: roles come from names or the ThemeRole attribute"] = function()
	assert(IslandTheme.roleOf("Top", nil) == "surface")
	assert(IslandTheme.roleOf("Land", "edge") == "edge", "grown land uses its attribute")
	assert(IslandTheme.roleOf("Land", "bogus") == nil, "an unknown attribute is ignored")
	assert(IslandTheme.roleOf("Plot_1", nil) == nil, "plots keep their colour")
	assert(IslandTheme.paint(nil, "surface") == nil, "no theme paints nothing")
	assert(IslandTheme.paint("Nowhere", "surface") == nil, "an unknown world paints nothing")
end

tests["IslandTheme: a theme is used, not worn, and can be taken off"] = function()
	local data: any = { shop = { owned = { ThemeCandy = 1 }, equipped = {} } }
	local ok = Collectables.equip(data, "ThemeCandy", CollectableConfig)
	assert(ok and data.shop.equipped.theme == "ThemeCandy", "an owned theme is used")
	assert(Collectables.unequip(data, "theme", CollectableConfig), "and can be taken off")
	assert(data.shop.equipped.theme == nil)
	local fx = Collectables.effects({ shop = { equipped = { theme = "ThemeCandy" } } }, CollectableConfig)
	assert(fx.jumpBoost == 0 and fx.walkSpeed == (CollectableConfig :: any).BaseWalkSpeed, "no play effect")
end

return tests

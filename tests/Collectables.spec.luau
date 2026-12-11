--!strict
-- Gate tests for D28c (PLAN.md section 23): the shop and collectables.
local Collectables = require("../src/shared/Collectables")
local DataSchema = require("../src/shared/DataSchema")
local CollectableConfig = require("../src/shared/Config/CollectableConfig")
local DataConfig = require("../src/shared/Config/DataConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local VariantConfig = require("../src/shared/Config/VariantConfig")

local cfg = CollectableConfig :: any
local tests = {}
local NOW = 1_800_000_000
local CAP = DataConfig.CollectionCap

local function rich()
	local d = DataSchema.template()
	d.currency = 100_000
	d.fluff = 10_000
	return d
end

local function buy(d, id)
	local item = cfg.Items[id]
	local ok, why = Collectables.canBuy(d, item, cfg, DataSchema.cloudCount(d), CAP)
	if ok then
		assert(Collectables.buy(d, item, cfg, DataSchema.addCloud, NOW, CAP), "buy failed after canBuy")
	end
	return ok, why
end

tests["Shop: item pictures are Roblox asset thumbnails with an emoji fallback"] = function()
	local count = 0
	for id, item in cfg.Items do
		if item.image ~= nil then
			count += 1
			assert(type(item.image) == "string", id .. " image must be a string")
			assert(
				string.match(item.image, "^rbxthumb://type=Asset&id=%d+&w=150&h=150$"),
				id .. " image must be a 150 px asset thumbnail"
			)
			assert(type(item.icon) == "string" and item.icon ~= "", id .. " needs an emoji fallback")
		end
	end
	assert(cfg.Items.JumpCoil.image ~= cfg.Items.SuperCoil.image, "the two coils need different pictures")
	assert(count >= 2, "both coils have pictures")
end

tests["Shop: every item is well formed and its effects stay a small edge"] = function()
	for id, item in cfg.Items do
		assert(item.id == id, id .. " id mismatch")
		assert(table.find(cfg.Kinds, item.kind), id .. " bad kind")
		assert(
			item.sunbeams or item.robuxProduct or item.stormOnly or item.supporterOnly or item.prize,
			id .. " has no price"
		)
		if item.supporterOnly then
			assert(
				not item.sunbeams and not item.robuxProduct and not item.effect,
				id .. ": Supporter Pack looks are free looks with the pass"
			)
		end
		if item.stormOnly then
			assert(
				not item.sunbeams and not item.robuxProduct and not item.effect,
				id .. ": storm prizes are free looks"
			)
		end
		assert(not (item.sunbeams and item.robuxProduct), id .. " sold both ways")
		if item.robuxProduct then
			assert(item.kind == "Cosmetic" and not item.effect, id .. ": Robux items are looks only")
		end
		if item.kind == "Pet" then
			assert(item.slot == nil and item.cloud, id .. " pet shape")
			assert(CloudTypes[item.cloud.type], id .. " unknown cloud " .. item.cloud.type)
			assert(table.find(VariantConfig.Order, item.cloud.variant or "Normal"), id .. " bad variant")
		else
			assert(table.find(cfg.Slots, item.slot), id .. " bad slot")
		end
		local e = item.effect
		if e then
			assert((e.walkSpeed or 0) <= cfg.MaxWalkSpeed, id .. " too fast")
			assert((e.jump or 0) <= cfg.MaxJumpBoost, id .. " jumps too high")
		end
	end
end

tests["Shop: buying pays the price once and refuses when short"] = function()
	local d = rich()
	assert(buy(d, "SuperCoil"))
	local super = (cfg :: any).Items.SuperCoil
	assert(d.currency == 100_000 - super.sunbeams and d.fluff == 10_000 - super.fluff, "wrong price taken")
	assert(d.shop.owned.SuperCoil == 1)
	local poor = DataSchema.template()
	poor.currency = (cfg :: any).Items.JumpCoil.sunbeams - 1
	local ok, why = buy(poor, "JumpCoil")
	assert(not ok and why == "sunbeams")
	poor.currency = super.sunbeams + 1000
	ok, why = buy(poor, "SuperCoil")
	assert(not ok and why == "fluff")
	ok, why = buy(rich(), "SunCrown")
	assert(not ok and why == "robux", "a Robux item was sold for Sunbeams")
	ok, why = buy(rich(), "StormAura")
	assert(not ok and why == "not_sold", "a storm prize was sold")
	ok, why = Collectables.canBuy(rich(), { id = "JumpCoil" }, cfg, 0, CAP)
	assert(not ok and why == "unknown", "a fake item table was accepted")
end

tests["Shop: a pet becomes a cloud in the collection"] = function()
	local d = rich()
	assert(buy(d, "PetGoldenSunny"))
	local found = false
	for _, c in d.clouds do
		if c.type == "Sunny" and c.variant == "Golden" then
			found = true
		end
	end
	assert(found, "no Golden Sunny cloud")
	assert(d.shop.owned.PetGoldenSunny == nil, "pets are clouds, not counted items")
	local ok, why = Collectables.canBuy(d, cfg.Items.PetGoldenSunny, cfg, CAP, CAP)
	assert(not ok and why == "full")
end

tests["Shop: wear one item per slot, only if owned"] = function()
	local d = rich()
	local ok, why = Collectables.equip(d, "JumpCoil", cfg)
	assert(not ok and why == "not_owned")
	buy(d, "JumpCoil")
	buy(d, "SuperCoil")
	assert(Collectables.equip(d, "JumpCoil", cfg))
	assert(Collectables.equip(d, "SuperCoil", cfg))
	assert(d.shop.equipped.coil == "SuperCoil", "slot not replaced")
	ok, why = Collectables.equip(d, "PetGoldenSunny", cfg)
	assert(not ok and why == "no_slot")
	assert(Collectables.unequip(d, "coil", cfg) and d.shop.equipped.coil == nil)
	assert(not Collectables.unequip(d, "cape", cfg))
end

tests["Shop: effects add up to the capped small edge"] = function()
	local d = rich()
	local fx = Collectables.effects(d, cfg)
	assert(fx.walkSpeed == cfg.BaseWalkSpeed and fx.jumpBoost == 0 and fx.glideFall == nil)
	for _, id in { "SuperCoil", "SpeedShoes", "RainbowTrail", "CloudHat" } do
		buy(d, id)
		Collectables.equip(d, id, cfg)
	end
	fx = Collectables.effects(d, cfg)
	assert(fx.walkSpeed == 19 and math.abs(fx.jumpBoost - 0.3) < 1e-9)
	assert(fx.trail == "RainbowTrail" and fx.hat == "CloudHat")
	-- a broken config can't go past the caps
	local wild = table.clone(cfg)
	wild.Items = table.clone(cfg.Items)
	wild.Items.SpeedShoes = table.clone(cfg.Items.SpeedShoes)
	wild.Items.SpeedShoes.effect = { walkSpeed = 99, jump = 5, glideFall = -1 }
	fx = Collectables.effects(d, wild)
	assert(fx.walkSpeed == cfg.MaxWalkSpeed and fx.jumpBoost == cfg.MaxJumpBoost)
	assert(fx.glideFall == cfg.MinGlideFall, "glide floated too slowly")
end

tests["Shop: a Robux receipt is granted only once"] = function()
	local d = rich()
	assert(Collectables.recordReceipt(d, "abc"))
	assert(not Collectables.recordReceipt(d, "abc"))
	for i = 1, 60 do
		Collectables.recordReceipt(d, "r" .. i)
	end
	assert(#d.shop.receipts == 50, "receipts not capped")
	assert(Collectables.recordReceipt(d, "abc"), "oldest receipts should roll off")
end

tests["Shop: counts are capped and a broken shop save is repaired"] = function()
	local d = rich()
	local given = Collectables.grant(d, cfg.Items.CloudHat, 500, cfg, DataSchema.addCloud, NOW, CAP)
	assert(given == cfg.MaxOwned and d.shop.owned.CloudHat == cfg.MaxOwned)
	local fixed = Collectables.clean({
		owned = { CloudHat = 2.7, Fake = 3, JumpCoil = -1, PetGoldenSunny = 1, SpeedShoes = 1000 },
		equipped = { hat = "CloudHat", coil = "JumpCoil", movement = "CloudHat", trail = 7 },
		receipts = { "a", 5, string.rep("x", 80) },
	}, cfg)
	assert(fixed.owned.CloudHat == 2 and fixed.owned.SpeedShoes == cfg.MaxOwned)
	assert(fixed.owned.Fake == nil and fixed.owned.JumpCoil == nil and fixed.owned.PetGoldenSunny == nil)
	assert(fixed.equipped.hat == "CloudHat", "kept hat lost")
	assert(fixed.equipped.coil == nil and fixed.equipped.movement == nil and fixed.equipped.trail == nil)
	assert(#fixed.receipts == 1)
	local s = DataSchema.template()
	s.shop = nil :: any
	local loaded = DataSchema.load(s)
	assert(loaded and loaded.shop and loaded.shop.owned, "missing shop not repaired")
end

tests["Shop: the client view shows owned and worn items, never receipts"] = function()
	local d = rich()
	buy(d, "CloudHat")
	Collectables.equip(d, "CloudHat", cfg)
	Collectables.recordReceipt(d, "secret")
	local v = DataSchema.view(d)
	assert(v.owned.CloudHat == 1 and v.equipped.hat == "CloudHat")
	assert(v.receipts == nil and v.shop == nil)
end

tests["Shop: D7 Robux looks and skins are off, looks only and never traded"] = function()
	local Transfer = require("../src/shared/Transfer")
	local DataSchema = require("../src/shared/DataSchema")
	local tcfg = DataSchema.transferConfig()
	for id, item in cfg.Items do
		if item.robuxProduct then
			assert(item.robuxProduct == 0, id .. " is switched on in config")
			assert(item.kind == "Cosmetic" and not item.effect, id .. " is more than a look")
		end
	end
	assert(table.find(cfg.Slots, "skin"), "no skin slot")
	local d: any = DataSchema.template()
	d.shop.owned.SupporterTrail = 1
	d.shop.owned.SkinCandy = 1
	for _, id in { "SupporterTrail", "SkinCandy" } do
		local ok, why = Transfer.checkOffer(d, { clouds = {}, decor = {}, items = { [id] = 1 } }, tcfg)
		assert(not ok and why == "robux", id .. " could be traded: " .. tostring(why))
	end
	local ok, why = Collectables.canBuy(d, cfg.Items.SupporterTrail, cfg, 0, 100)
	assert(not ok and why == "not_sold", "a Supporter look could be bought alone: " .. tostring(why))
	assert(Collectables.equip(d, "SkinCandy", cfg), "a skin couldn't be worn")
	assert(d.shop.equipped.skin == "SkinCandy", "the skin isn't in the skin slot")
	assert(Collectables.unequip(d, "skin", cfg) and d.shop.equipped.skin == nil, "the skin couldn't come off")
end

tests["D45: coils, shoes and the glider each have their own Movement slot"] = function()
	local d = rich()
	for _, id in { "SuperCoil", "SpeedShoes", "Glider" } do
		assert(cfg.Items[id].kind == "Movement", id .. " is not a Movement item")
		buy(d, id)
		assert(Collectables.equip(d, id, cfg), id .. " couldn't be worn")
	end
	assert(d.shop.equipped.coil == "SuperCoil" and d.shop.equipped.speed == "SpeedShoes")
	assert(d.shop.equipped.glide == "Glider", "the glider took the shoes' slot")
	local fx = Collectables.effects(d, cfg)
	assert(fx.walkSpeed == 19 and fx.glideFall == cfg.MinGlideFall and math.abs(fx.jumpBoost - 0.3) < 1e-9)
	assert(not table.find(cfg.Kinds, "Coil"), "Coils is still its own shop tab")
end

tests["D45: an item worn in the old movement slot moves to its own slot"] = function()
	local shop = Collectables.clean(
		{ owned = { Glider = 1, JumpCoil = 1 }, equipped = { movement = "Glider", coil = "JumpCoil" } },
		cfg
	)
	assert(
		shop.equipped.glide == "Glider" and shop.equipped.movement == nil,
		"the glider stayed in the old slot"
	)
	assert(shop.equipped.coil == "JumpCoil")
end

tests["D44: twenty wearables for Sunbeams, looks only, in four avatar slots"] = function()
	local count, slots = 0, {}
	for id, item in cfg.Items do
		if table.find(cfg.SlotGroups.Wearables, item.slot or "") and item.sunbeams then
			count += 1
			slots[item.slot] = true
			assert(not item.effect, id .. " is more than a look")
			assert(not item.robuxProduct, id .. " sold for Robux")
		end
	end
	assert(count >= 20, "only " .. count .. " wearables for Sunbeams")
	for _, slot in cfg.SlotGroups.Wearables do
		assert(slots[slot], "nothing sold for the " .. slot .. " slot")
		assert(table.find(cfg.Slots, slot), slot .. " is not a slot")
		assert(cfg.SlotNames[slot], slot .. " has no name")
	end
	-- every slot sits in exactly one Inventory tab
	for _, slot in cfg.Slots do
		local n = 0
		for _, group in cfg.SlotGroups do
			if table.find(group, slot) then
				n += 1
			end
		end
		assert(n == 1, slot .. " is in " .. n .. " Inventory tabs")
	end
end

tests["D44: wear a hat, glasses, wings and a scarf at once"] = function()
	local d: any = rich()
	for _, id in { "PuffBeanie", "StarShades", "CloudWings", "CozyScarf" } do
		assert(Collectables.canBuy(d, cfg.Items[id], cfg, 0, CAP), id .. " can't be bought")
		assert(Collectables.buy(d, cfg.Items[id], cfg, DataSchema.addCloud, NOW, CAP), id .. " not bought")
		assert(Collectables.equip(d, id, cfg), id .. " not worn")
	end
	local fx: any = Collectables.effects(d, cfg)
	assert(fx.hat == "PuffBeanie" and fx.face == "StarShades", "head looks missing")
	assert(fx.back == "CloudWings" and fx.neck == "CozyScarf", "body looks missing")
	assert(fx.walkSpeed == cfg.BaseWalkSpeed and fx.jumpBoost == 0, "a wearable changed movement")
	local shop = Collectables.clean(d.shop, cfg)
	assert(
		shop.equipped.face == "StarShades" and shop.equipped.back == "CloudWings",
		"clean dropped a worn look"
	)
	local list = Collectables.ownedIn(cfg, d.shop.owned, cfg.SlotGroups.Wearables)
	assert(#list == 4, "Inventory shows " .. #list)
	assert(list[1].slot == "hat" and list[4].slot == "neck", "Inventory order is off")
	assert(#Collectables.ownedIn(cfg, d.shop.owned, cfg.SlotGroups.Movement) == 0, "wearables in Movement")
end

return tests

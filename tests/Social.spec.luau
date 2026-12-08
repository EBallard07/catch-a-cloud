-- Gate tests for D27 S6 (PLAN.md section 22): watering friends' plots and Hearts.
local Social = require("../src/shared/Social")
local SocialConfig = require("../src/shared/Config/SocialConfig")
local DataSchema = require("../src/shared/DataSchema")

local tests = {}
local ME, SAM = 100, 200

tests["Social: water each friend's plot once a day, never your own"] = function()
	local s = Social.template()
	local day = 20000
	assert(not Social.canWater(s, day, ME, ME, 1, SocialConfig), "watered own island")
	assert(Social.canWater(s, day, ME, SAM, 1, SocialConfig))
	Social.recordWater(s, day, SAM, 1)
	local ok, why = Social.canWater(s, day, ME, SAM, 1, SocialConfig)
	assert(not ok and why == "watered")
	assert(Social.canWater(s, day, ME, SAM, 2, SocialConfig), "another plot")
	assert(Social.canWater(s, day + 1, ME, SAM, 1, SocialConfig), "a new day")
	Social.recordWater(s, day + 1, SAM, 1)
	assert(s.waters == 1 and s.day == day + 1, "the day did not roll over")
end

tests["Social: daily waters are capped across all islands"] = function()
	local s = Social.template()
	local day = 20000
	for i = 1, SocialConfig.MaxWatersPerDay do
		assert(Social.canWater(s, day, ME, 1000 + i, 1, SocialConfig), "water " .. i)
		Social.recordWater(s, day, 1000 + i, 1)
	end
	local ok, why = Social.canWater(s, day, ME, 9999, 1, SocialConfig)
	assert(not ok and why == "tired")
end

tests["Social: one Heart per island per day; checks never change the record"] = function()
	local s = Social.template()
	s.day = 5
	s.hearts["200"] = true
	local before = s.day
	assert(Social.canHeart(s, 6, ME, SAM, SocialConfig), "a new day")
	assert(s.day == before and s.hearts["200"], "a check changed the save")
	local ok, why = Social.canHeart(s, 5, ME, SAM, SocialConfig)
	assert(not ok and why == "given")
	assert(not Social.canHeart(s, 5, ME, ME, SocialConfig), "hearted own island")
	Social.recordHeart(s, 6, SAM)
	assert(s.day == 6 and s.hearts["200"] and s.waters == 0)
end

tests["Social save: new saves get a record; broken ones are repaired, never fatal"] = function()
	local fresh = DataSchema.template()
	assert(fresh.social and fresh.social.waters == 0)
	assert(DataSchema.validate(fresh))
	local broken = DataSchema.template()
	local watered = { ["1:2"] = true, bad = true, ["3:4"] = "yes" }
	for i = 1, 200 do
		watered[i .. ":1"] = true
	end
	broken.social =
		{ day = -3.5, waters = "lots", watered = watered, hearts = { ["7"] = true, x = true } } :: any
	local b, err = DataSchema.load(broken)
	assert(b, "rejected: " .. tostring(err))
	assert(b.social.day == 0 and b.social.waters == 0)
	assert(b.social.watered.bad == nil and b.social.watered["3:4"] == nil)
	local n = 0
	for _ in b.social.watered do
		n += 1
	end
	assert(n <= 64, "kept " .. n .. " keys")
	assert(b.social.hearts["7"] and b.social.hearts.x == nil)
	local old = DataSchema.template()
	old.social = nil :: any
	local o = DataSchema.load(old)
	assert(o and o.social.day == 0, "missing social not added")
end

return tests

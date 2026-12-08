-- Gate tests for D27 S3 (PLAN.md section 22): the sound setting and its save field.
local SoundConfig = require("../src/shared/Config/SoundConfig")
local DataSchema = require("../src/shared/DataSchema")

local tests = {}

tests["Sound: the button cycles all on, effects only, off, and back"] = function()
	assert(SoundConfig.nextMode(0) == 1)
	assert(SoundConfig.nextMode(1) == 2)
	assert(SoundConfig.nextMode(2) == 0)
	assert(SoundConfig.nextMode("junk") == 1, "junk counts as all on")
end

tests["Sound: music only plays when all is on; effects stop only when off"] = function()
	assert(SoundConfig.musicOn(0) and not SoundConfig.musicOn(1) and not SoundConfig.musicOn(2))
	assert(SoundConfig.effectsOn(0) and SoundConfig.effectsOn(1) and not SoundConfig.effectsOn(2))
	assert(SoundConfig.clean(1.5) == 0 and SoundConfig.clean(-1) == 0 and SoundConfig.clean(0 / 0) == 0)
end

tests["Sound: every world has a track and every id is a positive whole number"] = function()
	for _, world in { "Meadow", "CandySky", "StarryNight", "RainbowFalls", "SnowglobeHills", "BubbleBay" } do
		assert(SoundConfig.Music[world], "no music for " .. world)
	end
	assert(SoundConfig.musicFor("Nowhere") == SoundConfig.Music.hub)
	assert(SoundConfig.musicFor(nil) == SoundConfig.Music.hub)
	for name, s in SoundConfig.Effects do
		assert(s.id > 0 and s.id == math.floor(s.id), "bad id " .. name)
		assert(s.volume > 0 and s.volume <= 1, "bad volume " .. name)
	end
	for name, s in SoundConfig.Music do
		assert(s.volume > 0 and s.volume <= 0.5, "music too loud " .. name)
	end
end

tests["Sound: every mode has an icon and words"] = function()
	for _, m in SoundConfig.MODES do
		local icon, words = SoundConfig.label(m)
		assert(#icon > 0 and #words > 0)
	end
end

tests["Settings: a new save has sound on"] = function()
	local data = DataSchema.template()
	assert(data.settings.sound == 0)
	local ok = DataSchema.validate(data)
	assert(ok, "template invalid")
	assert(DataSchema.view(data).settings.sound == 0, "view lacks settings")
end

tests["Settings: an old save without settings gets them; a broken value is repaired"] = function()
	local old = DataSchema.template()
	old.settings = nil :: any
	local loaded = DataSchema.load(old)
	assert(loaded and loaded.settings.sound == 0, "missing settings not added")

	for _, bad in { 7, -1, 1.5, "loud", true } do
		local data = DataSchema.template()
		data.settings.sound = bad :: any
		local fixed, err = DataSchema.load(data)
		assert(fixed, "rejected instead of repaired: " .. tostring(err))
		assert(fixed.settings.sound == 0, "not repaired: " .. tostring(bad))
	end

	local wrong = DataSchema.template()
	wrong.settings = "nope" :: any
	local fixed = DataSchema.load(wrong)
	assert(fixed and fixed.settings.sound == 0, "non-table settings not repaired")

	local kept = DataSchema.template()
	kept.settings.sound = 2
	local k = DataSchema.load(kept)
	assert(k and k.settings.sound == 2, "a good value was changed")
end

return tests

--!strict
-- Gate tests for D28b (PLAN.md section 23): limited-time codes.
local Codes = require("../src/shared/Codes")
local DataSchema = require("../src/shared/DataSchema")
local DecorConfig = require("../src/shared/Config/DecorConfig")
local EconomyConfig = require("../src/shared/Config/EconomyConfig")

local tests = {}
local NOW = 1_800_000_000
local LIST = {
	{ code = "Welcome", starts = 0, ends = 0, maxLevel = 3, reward = { sunbeams = 100 } },
	{
		code = "SKYLAUNCH",
		starts = NOW - 100,
		ends = NOW + 100,
		reward = { fluff = 50, decor = { Lamp = 2 } },
	},
	{ code = "SOON", starts = NOW + 50, ends = 0, reward = { sunbeams = 5 } },
}

local function fresh()
	return DataSchema.template()
end

local function redeem(data, typed)
	local c, why = Codes.check(data, LIST, typed, NOW)
	if c then
		Codes.redeem(data, c, EconomyConfig.MaxBalance, DecorConfig.Items, DecorConfig.MaxOwned)
	end
	return c, why
end

tests["Codes: typed codes ignore case, spaces and symbols"] = function()
	assert(Codes.normalize(" welcome! ") == "WELCOME")
	assert(Codes.normalize("sky-launch") == "SKYLAUNCH")
	assert(Codes.normalize("") == nil and Codes.normalize("!!!") == nil)
	assert(Codes.normalize(string.rep("A", 25)) == nil, "too long")
	assert(Codes.normalize(42) == nil and Codes.normalize(nil) == nil)
	assert(Codes.find(LIST, "welcome") == LIST[1])
end

tests["Codes: a code pays once and is remembered"] = function()
	local d = fresh()
	local before = d.currency
	assert(redeem(d, "welcome"))
	assert(d.currency == before + 100, "sunbeams not paid")
	assert(d.codes.WELCOME == true)
	local c, why = redeem(d, "WELCOME")
	assert(c == nil and why == "used")
	assert(d.currency == before + 100, "paid twice")
end

tests["Codes: start and end times are respected"] = function()
	local d = fresh()
	local _, why = Codes.check(d, LIST, "soon", NOW)
	assert(why == "not_yet")
	_, why = Codes.check(d, LIST, "skylaunch", NOW + 100)
	assert(why == "expired", "the end time is exclusive")
	assert(Codes.check(d, LIST, "skylaunch", NOW + 99))
	_, why = Codes.check(d, LIST, "nope", NOW)
	assert(why == "unknown")
end

tests["Codes: starter codes stop once the island has grown"] = function()
	local d = fresh()
	d.island.level = 4
	local _, why = Codes.check(d, LIST, "welcome", NOW)
	assert(why == "too_high")
	d.island.level = 3
	assert(Codes.check(d, LIST, "welcome", NOW))
end

tests["Codes: rewards stop at the caps and skip unknown decor"] = function()
	local d = fresh()
	d.fluff = EconomyConfig.MaxBalance - 10
	d.island.items.Lamp = DecorConfig.MaxOwned - 1
	assert(redeem(d, "skylaunch"))
	assert(d.fluff == EconomyConfig.MaxBalance, "fluff over the cap")
	assert(d.island.items.Lamp == DecorConfig.MaxOwned, "decor over the cap")
	local c = { code = "ODD", starts = 0, ends = 0, reward = { decor = { NotAThing = 3 } } }
	Codes.redeem(d, c, EconomyConfig.MaxBalance, DecorConfig.Items, DecorConfig.MaxOwned)
	assert(d.island.items.NotAThing == nil)
end

tests["Codes: a save holds at most 200 codes and bad keys are dropped"] = function()
	local raw = { GOOD = true, ["bad key"] = true, LOWER = false, lower = true }
	local clean = Codes.clean(raw)
	assert(clean.GOOD and not clean["bad key"] and not clean.LOWER and not clean.lower)
	local many = {}
	for i = 1, 250 do
		many["C" .. i] = true
	end
	local n = 0
	for _ in Codes.clean(many) do
		n += 1
	end
	assert(n == 200)
	local d = fresh()
	d.codes = Codes.clean(many)
	local _, why = Codes.check(d, LIST, "welcome", NOW)
	assert(why == "full")
end

tests["Codes: a save without codes is repaired and validates"] = function()
	local d = fresh()
	d.codes = nil :: any
	local fixed = DataSchema.load(d)
	assert(fixed and type(fixed.codes) == "table", "codes not repaired")
	assert(DataSchema.validate(fixed))
end

tests["Codes: the audit catches developer mistakes"] = function()
	local bad = {
		{ code = "TWICE", starts = 0, ends = 0, reward = { sunbeams = 1 } },
		{ code = "twice", starts = 0, ends = 0, reward = { sunbeams = 1 } },
		{ code = "BACKWARDS", starts = 10, ends = 5, reward = { sunbeams = 1 } },
		{ code = "EMPTY", starts = 0, ends = 0, reward = {} },
		{ code = "TYPO", starts = 0, ends = 0, reward = { decor = { Lmap = 1 } } },
	}
	local problems = Codes.audit(bad, DecorConfig.Items)
	assert(#problems == 5, "found " .. #problems .. ": " .. table.concat(problems, "; "))
	assert(#Codes.audit(LIST, DecorConfig.Items) == 0, "good list flagged")
end

tests["Codes: collectable rewards go through the shop grant, Robux ones are flagged"] = function()
	local CollectableConfig = require("../src/shared/Config/CollectableConfig")
	local d = fresh()
	local got = {}
	local c = { code = "GEAR", starts = 0, ends = 0, reward = { items = { JumpCoil = 1 } } }
	Codes.redeem(d, c, EconomyConfig.MaxBalance, DecorConfig.Items, DecorConfig.MaxOwned, function(_, id, n)
		got[id] = n
	end)
	assert(got.JumpCoil == 1 and d.codes.GEAR)
	local list = {
		c,
		{ code = "CROWN", starts = 0, ends = 0, reward = { items = { SunCrown = 1 } } },
		{ code = "NOPE", starts = 0, ends = 0, reward = { items = { Jetpack = 1 } } },
	}
	local problems = Codes.audit(list, DecorConfig.Items, CollectableConfig.Items)
	-- CROWN: Robux item + gives nothing; NOPE: unknown + gives nothing
	assert(#problems == 4, table.concat(problems, "; "))
end

return tests

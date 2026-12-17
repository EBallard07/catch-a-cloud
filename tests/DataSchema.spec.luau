local DataSchema = require("../src/shared/DataSchema")

local tests = {}
local CAP = 2 * 60 * 60

-- a save as version 1 stored it (before D50's Cloud Kingdom record)
local function v1(): any
	local raw: any = DataSchema.template()
	raw.version = 1
	raw.kingdom = nil
	return raw
end

tests["DataSchema: template is valid"] = function()
	local ok, err = DataSchema.validate(DataSchema.template())
	assert(ok, "template invalid: " .. tostring(err))
end

tests["DataSchema: template starts with 3 of 6 plots unlocked"] = function()
	local t = DataSchema.template()
	local unlocked = 0
	for _, plot in t.plots do
		if plot.unlocked then
			unlocked += 1
		end
	end
	assert(#t.plots == 6 and unlocked == 3, "unexpected plots")
end

tests["DataSchema: load returns a copy and never changes the stored table"] = function()
	local raw = DataSchema.template()
	raw.currency = 5
	local data = assert(DataSchema.load(raw))
	data.currency = 999
	assert(raw.currency == 5, "stored table was changed")
end

tests["DataSchema: rejects a save from a newer version"] = function()
	local raw = DataSchema.template()
	raw.version = DataSchema.VERSION + 1
	local data, err = DataSchema.load(raw)
	assert(data == nil and err == "future_version", "expected future_version, got " .. tostring(err))
end

tests["DataSchema: rejects missing or broken versions"] = function()
	for _, v in { nil, 0, -1, 1.5, "1" } do
		local raw: any = DataSchema.template()
		raw.version = v
		local data, err = DataSchema.load(raw)
		assert(data == nil and err == "bad_version", "accepted version " .. tostring(v))
	end
end

tests["DataSchema: runs migrations in order on a copy"] = function()
	local migrations = {
		[1] = function(d)
			d.version = 2
			d.addedIn2 = true
			return d
		end,
		[2] = function(d)
			d.version = 3
			d.addedIn3 = d.addedIn2
			return d
		end,
	}
	local raw = v1()
	local data = assert(DataSchema.loadWith(raw, migrations, 3))
	assert(data.version == 3 and data.addedIn3 == true, "migrations did not chain")
	assert(raw.version == 1 and raw.addedIn2 == nil, "stored table was changed by migration")
end

tests["DataSchema: a failing migration returns an error and leaves the save alone"] = function()
	local raw = v1()
	local migrations = {
		[1] = function(d)
			d.currency = 12345 -- half-done change before failing
			error("boom")
		end,
	}
	local data, err = DataSchema.loadWith(raw, migrations, 2)
	assert(data == nil and err == "migration_failed_1", "expected migration_failed_1, got " .. tostring(err))
	assert(raw.currency == 0, "half-migrated change leaked into the stored table")
end

tests["DataSchema: a migration that forgets to bump the version fails"] = function()
	local data, err = DataSchema.loadWith(v1(), {
		[1] = function(d)
			return d
		end,
	}, 2)
	assert(data == nil and err == "migration_failed_1", "accepted a migration without a version bump")
end

tests["DataSchema: a missing migration step fails"] = function()
	local data, err = DataSchema.loadWith(v1(), {}, 2)
	assert(data == nil and err == "missing_migration_1", "expected missing_migration_1")
end

tests["DataSchema: a version 1 save gains the Cloud Kingdom record (D50)"] = function()
	local raw = v1()
	raw.currency = 77
	raw.island.decor["1"] = "Lamp"
	raw.island.items.Lamp = 1
	local data = assert(DataSchema.load(raw))
	assert(data.version == DataSchema.VERSION and DataSchema.VERSION == 2, "not upgraded")
	assert(type(data.kingdom) == "table" and next(data.kingdom.styles) == nil, "no default kingdom")
	assert(data.kingdom.colours.wall == 0 and data.kingdom.colours.roof == 0, "colours not default")
	assert(data.currency == 77 and data.island.decor["1"] == "Lamp", "other data changed")
	assert(raw.version == 1 and raw.kingdom == nil, "stored table was changed")
end

tests["DataSchema: a broken kingdom record is cleaned, not rejected"] = function()
	local raw: any = DataSchema.template()
	raw.kingdom = {
		styles = { Keep = "Nope", Walls = "Candy", Bogus = "Candy" },
		owned = { Candy = true, SunnyGold = true },
		colours = { wall = 99, roof = 3 },
	}
	local data = assert(DataSchema.load(raw))
	assert(data.kingdom.styles.Keep == nil and data.kingdom.styles.Bogus == nil, "unknown kept")
	assert(data.kingdom.styles.Walls == "Candy", "known style dropped")
	assert(
		data.kingdom.owned.SunnyGold == true and data.kingdom.owned.Candy == nil,
		"only Sunbeam styles can be bought"
	)
	assert(data.kingdom.colours.wall == 0 and data.kingdom.colours.roof == 3, "colours not clamped")
end

tests["DataSchema: fills in fields added to the template later"] = function()
	local raw: any = DataSchema.template()
	raw.stats = nil
	raw.upgrades.growth = nil
	local data = assert(DataSchema.load(raw))
	assert(data.stats.harvests == 0 and data.upgrades.growth == 0, "missing fields not filled")
end

tests["DataSchema: repairs negative, fractional and NaN numbers"] = function()
	local raw = DataSchema.template()
	raw.currency = -50
	raw.fluff = 7.9
	raw.upgrades.net = 0 / 0
	local data = assert(DataSchema.load(raw))
	assert(data.currency == 0 and data.fluff == 7 and data.upgrades.net == 0, "numbers not repaired")
end

tests["DataSchema: rejects wrong types instead of guessing"] = function()
	local raw: any = DataSchema.template()
	raw.currency = "lots"
	local data, err = DataSchema.load(raw)
	assert(data == nil and err == "bad_currency", "accepted a string currency")
end

tests["DataSchema: clears plot links to missing or doubled clouds"] = function()
	local raw = DataSchema.template()
	raw.clouds["1"] = { type = "Sunny", caughtAt = 1 }
	raw.nextCloudUid = 2
	raw.plots[1].cloudUid = "1"
	raw.plots[2].cloudUid = "1" -- same cloud on two plots
	raw.plots[3].cloudUid = "99" -- cloud that does not exist
	raw.gardenRetired = true -- already refunded, so the plots are only repaired (D31)
	local data = assert(DataSchema.load(raw))
	assert(data.plots[1].cloudUid == "1", "kept link was cleared")
	assert(data.plots[2].cloudUid == nil and data.plots[3].cloudUid == nil, "bad links kept")
end

tests["DataSchema: next cloud uid never collides with owned clouds"] = function()
	local raw = DataSchema.template()
	raw.clouds["7"] = { type = "Rainy", caughtAt = 1 }
	raw.nextCloudUid = 3
	local data = assert(DataSchema.load(raw))
	assert(data.nextCloudUid == 8, "expected 8, got " .. tostring(data.nextCloudUid))
end

tests["DataSchema: offline time is capped and safe"] = function()
	local now = 1_000_000
	assert(DataSchema.offlineSeconds(now - 600, now, CAP) == 600, "normal gap wrong")
	assert(DataSchema.offlineSeconds(now - 10 * CAP, now, CAP) == CAP, "gap not capped")
	assert(DataSchema.offlineSeconds(now + 500, now, CAP) == 0, "future timestamp credited")
	assert(DataSchema.offlineSeconds(0, now, CAP) == 0, "never-seen credited")
	assert(DataSchema.offlineSeconds(nil, now, CAP) == 0, "missing timestamp credited")
	assert(DataSchema.offlineSeconds(0 / 0, now, CAP) == 0, "NaN timestamp credited")
	assert(DataSchema.offlineSeconds("x", now, CAP) == 0, "string timestamp credited")
end

tests["DataSchema: addCloud stops at the cap without removing anything"] = function()
	local data = DataSchema.template()
	assert(DataSchema.addCloud(data, "Sunny", 1, 2) == "1", "first add failed")
	assert(DataSchema.addCloud(data, "Windy", 1, 2) == "2", "second add failed")
	assert(DataSchema.addCloud(data, "Rainy", 1, 2) == nil, "added past the cap")
	assert(DataSchema.cloudCount(data) == 2 and data.clouds["1"].type == "Sunny", "owned clouds changed")
end

tests["DataSchema: addCloud rejects unknown types"] = function()
	assert(DataSchema.addCloud(DataSchema.template(), "Stormy", 1, 10) == nil, "unknown type added")
end

tests["DataSchema: view counts clouds by type and is a copy"] = function()
	local data = DataSchema.template()
	DataSchema.addCloud(data, "Sunny", 1, 10)
	DataSchema.addCloud(data, "Sunny", 1, 10)
	DataSchema.addCloud(data, "Windy", 1, 10)
	local view = DataSchema.view(data)
	assert(view.clouds.Sunny == 2 and view.clouds.Windy == 1 and view.cloudTotal == 3, "bad counts")
	view.upgrades.net = 99
	assert(data.upgrades.net == 0, "view shares tables with the save")
end

tests["DataSchema: the garden refund pays once at frozen prices and keeps plots saved (D31)"] = function()
	local raw = DataSchema.template()
	raw.currency = 100
	raw.fluff = 5
	raw.upgrades.plots = 2 -- 30 + 90 Sunbeams, 10 + 30 fluff
	raw.upgrades.growth = 1 -- 40 Sunbeams, 10 fluff
	raw.plots[1].seed = "SunMelon" -- 5 Sunbeams, its old price
	raw.plots[1].growth = 0.5
	raw.plots[2].seed = "BreezeBerry" -- 30
	raw.plots[3].seed = "Moonbloom" -- unknown: 25
	raw.gardenRetired = nil :: any -- an old save without the flag
	local data = assert(DataSchema.load(raw))
	assert(data.currency == 100 + 30 + 90 + 40 + 5 + 30 + 25, "refund Sunbeams " .. data.currency)
	assert(data.fluff == 5 + 10 + 30 + 10, "refund fluff " .. data.fluff)
	assert(data.gardenRetired == true and data.plots[1].seed == nil, "garden cleared")
	assert(#data.plots == DataSchema.PLOT_COUNT, "plots stay saved for older builds")
	assert(data.upgrades.plots == 0 and data.upgrades.growth == 0, "refunded upgrades reset")
	local again = assert(DataSchema.load(data))
	assert(again.currency == data.currency and again.fluff == data.fluff, "refund paid twice")
	local fresh = assert(DataSchema.load(DataSchema.template()))
	assert(fresh.currency == 0 and fresh.gardenRetired == true, "a new player gets nothing")
end

tests["DataSchema: clouds keep a rarity tier and refuse a fake one (D31)"] = function()
	local d = DataSchema.template()
	local epic = assert(DataSchema.addCloud(d, "Sunny", 1, 200, nil, "Epic"))
	local common = assert(DataSchema.addCloud(d, "Sunny", 1, 200, nil, "Common"))
	assert(d.clouds[epic].tier == "Epic", "tier saved")
	assert(d.clouds[common].tier == nil, "Common is stored as no tier")
	assert(DataSchema.addCloud(d, "Sunny", 1, 200, nil, "Shiny") == nil, "fake tier refused")
	local loaded = assert(DataSchema.load(d))
	assert(loaded.clouds[epic].tier == "Epic", "tier survives a load")
	d.clouds[epic].tier = "Shiny"
	assert(DataSchema.validate(d) == false, "a fake tier fails validation")
end

tests["DataSchema: markAlpha flags saves played before the field existed"] = function()
	local data: any = DataSchema.template()
	data.lastSeen = 1000
	DataSchema.markAlpha(data, 2000, 1500) -- after the cutoff, but an old save
	assert(data.alpha == true, "old save should be a tester")
end

tests["DataSchema: markAlpha flags new saves only before the cutoff"] = function()
	local early: any = DataSchema.template()
	DataSchema.markAlpha(early, 1000, 1500)
	assert(early.alpha == true, "new save before cutoff should be a tester")
	local late: any = DataSchema.template()
	DataSchema.markAlpha(late, 2000, 1500)
	assert(late.alpha == false, "new save after cutoff should not be a tester")
end

tests["DataSchema: markAlpha never changes a decided flag"] = function()
	local data: any = DataSchema.template()
	data.alpha = false
	data.lastSeen = 1000
	DataSchema.markAlpha(data, 0, 1500)
	assert(data.alpha == false, "flag changed")
	data.alpha = true
	DataSchema.markAlpha(data, 9999, 1500)
	assert(data.alpha == true, "flag changed")
end

tests["DataSchema: load keeps the alpha flag valid"] = function()
	local raw: any = DataSchema.template()
	raw.lastSeen = 1000
	local data: any = assert(DataSchema.load(raw))
	assert(data.alpha == true, "an old save loads as a tester")
end

return tests

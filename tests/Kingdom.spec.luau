-- The Cloud Kingdom (D46 to D51, approved 2026-12-14): castle pieces per
-- level, styles from play and Sunbeams, colours, and the saved record.
local Kingdom = require("../src/shared/Kingdom")
local KingdomConfig = require("../src/shared/Config/KingdomConfig")
local IslandConfig = require("../src/shared/Config/IslandConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local DataSchema = require("../src/shared/DataSchema")
local DecorConfig = require("../src/shared/Config/DecorConfig")
local Island = require("../src/shared/Island")

local tests = {}
local cfg: any = KingdomConfig
local types: any = CloudTypes

local function save(level: number?): any
	local d: any = DataSchema.template()
	d.island.level = level or 1
	return d
end

tests["Kingdom: every level adds a piece and each D37 building has its piece at its level"] = function()
	for level = 1, IslandConfig.MaxLevel do
		local now = #Kingdom.pieces(cfg, level)
		local before = if level > 1 then #Kingdom.pieces(cfg, level - 1) else 0
		assert(now > before, "level " .. level .. " adds no castle piece")
	end
	assert(#Kingdom.pieces(cfg, IslandConfig.MaxLevel) == #cfg.Pieces, "a piece never opens")
	for _, b in IslandConfig.Buildings do
		local found = nil
		for _, p in cfg.Pieces do
			if p.building == b.id then
				found = p
			end
		end
		assert(found, "no castle piece holds " .. b.id)
		assert(found.level == b.level, b.id .. " opens at a different level from its piece")
	end
end

tests["Kingdom: free-standing pieces sit between the gate walks, arches on them"] = function()
	local walks = { 0, 60, -60, 120, -120, 180 }
	local onWalk =
		{ Keep = true, Gatehouse = true, Drawbridge = true, Spire = true, Crown = true, Walls = true }
	for _, p in cfg.Pieces do
		if not onWalk[p.id] then
			for _, w in walks do
				local diff = math.abs(((p.angle - w + 540) % 360) - 180)
				assert(diff >= 20, p.id .. " stands on the walk at " .. w)
			end
		end
	end
end

tests["Kingdom: a new save has only the default style, every piece in it"] = function()
	local d = save()
	local had = Kingdom.had(cfg, d, types)
	local n = 0
	for _ in had do
		n += 1
	end
	assert(n == 1 and had[cfg.DefaultStyle], "new save has extra styles")
	assert(Kingdom.styleOf(cfg, d, "Keep", types) == cfg.DefaultStyle)
	assert(Kingdom.points(cfg, d, types) == 0, "default style scores points")
end

tests["Kingdom: styles are earned by play"] = function()
	local d = save()
	d.stats.catches.CottonCandy = 20
	d.stats.catches.Bubblegum = 9
	assert(not Kingdom.has(cfg, d, "Candy", types), "Candy too early")
	d.stats.catches.Bubblegum = 10
	assert(Kingdom.has(cfg, d, "Candy", types), "30 Candy Sky catches don't earn Candy")
	for i = 1, 10 do
		d.book["Kind" .. i .. ":Normal"] = 1
	end
	assert(Kingdom.has(cfg, d, "CloudPuff", types))
	d.plaza.obby = true
	assert(Kingdom.has(cfg, d, "Royal", types))
	d.island.level = 10
	assert(Kingdom.has(cfg, d, "Skyfire", types))
	local have, need = Kingdom.progress(cfg, d, "Explorer", types)
	assert(have == 0 and need == 10)
	assert(Kingdom.points(cfg, d, types) == 4 * cfg.StylePoints)
end

tests["Kingdom: Sunbeam styles are bought once and refused without the Sunbeams"] = function()
	local d = save()
	local price = Kingdom.style(cfg, "SunnyGold").unlock.price
	d.currency = price - 1
	local ok, why = Kingdom.buy(cfg, d, "SunnyGold")
	assert(not ok and why == "sunbeams" and d.currency == price - 1)
	d.currency = price + 500
	assert(Kingdom.buy(cfg, d, "SunnyGold"))
	assert(d.currency == 500 and Kingdom.has(cfg, d, "SunnyGold", types))
	local again, why2 = Kingdom.buy(cfg, d, "SunnyGold")
	assert(not again and why2 == "owned" and d.currency == 500)
	local earn, why3 = Kingdom.buy(cfg, d, "Candy")
	assert(not earn and why3 == "bad_style", "an earned style was sold")
end

tests["Kingdom: a style goes only on a built piece, and only if the save has it"] = function()
	local d = save(2)
	local ok, why = Kingdom.setStyle(cfg, d, "Crown", "Classic", types)
	assert(not ok and why == "locked")
	ok, why = Kingdom.setStyle(cfg, d, "Keep", "Candy", types)
	assert(not ok and why == "not_owned")
	ok, why = Kingdom.setStyle(cfg, d, "Nope", "Classic", types)
	assert(not ok and why == "bad_piece")
	d.currency = Kingdom.style(cfg, "SunnyGold").unlock.price
	Kingdom.buy(cfg, d, "SunnyGold")
	assert(Kingdom.setStyle(cfg, d, "Keep", "SunnyGold", types))
	assert(Kingdom.styleOf(cfg, d, "Keep", types) == "SunnyGold")
	assert(Kingdom.setAll(cfg, d, "SunnyGold", types))
	assert(
		d.kingdom.styles.Gatehouse == "SunnyGold" and d.kingdom.styles.Walls == nil,
		"set all touched an unbuilt piece"
	)
	assert(Kingdom.setStyle(cfg, d, "Keep", "Classic", types))
	assert(d.kingdom.styles.Keep == nil, "the default is stored")
end

tests["Kingdom: colours pick from the palette, 0 is the style's own"] = function()
	local d = save()
	assert(Kingdom.setColour(cfg, d, "roof", 4))
	assert(Kingdom.colourOf(cfg, d, "Keep", "roof", types) == cfg.Colours[4].rgb)
	local classic = Kingdom.style(cfg, "Classic")
	assert(Kingdom.colourOf(cfg, d, "Keep", "wall", types) == classic.wall)
	local ok, why = Kingdom.setColour(cfg, d, "roof", #cfg.Colours + 1)
	assert(not ok and why == "bad_colour")
	ok, why = Kingdom.setColour(cfg, d, "door", 1)
	assert(not ok and why == "bad_part")
	assert(Kingdom.setColour(cfg, d, "roof", 0) and d.kingdom.colours.roof == 0)
end

tests["Kingdom: styles count toward the Island Score"] = function()
	local d = save()
	local base = Island.score(d, IslandConfig, DecorConfig, DataSchema.kingdomPoints(d))
	d.currency = Kingdom.style(cfg, "SunnyGold").unlock.price
	Kingdom.buy(cfg, d, "SunnyGold")
	local after = Island.score(d, IslandConfig, DecorConfig, DataSchema.kingdomPoints(d))
	assert(after == base + cfg.StylePoints)
	assert(DataSchema.view(d).islandScore == after, "the view's score misses the castle")
end

tests["Kingdom: the view lists every piece's style, styles had and progress"] = function()
	local d = save(3)
	local v = DataSchema.view(d).kingdom
	assert(v and v.styles.Keep == "Classic" and v.styles.Crown == "Classic")
	assert(v.had.Classic and not v.had.SunnyGold)
	assert(v.progress.Candy.need == 30 and v.progress.Candy.have == 0)
	assert(v.colours.wall == 0)
end

tests["Kingdom: every style is complete and has a known roof"] = function()
	local roofs = { Cone = true, Dome = true, Puff = true, Flat = true }
	local seen = {}
	for _, s in cfg.Styles do
		assert(not seen[s.id], "duplicate style " .. s.id)
		seen[s.id] = true
		assert(roofs[s.roofShape], s.id .. " roof")
		assert(#s.wall == 3 and #s.roof == 3 and #s.trim == 3, s.id .. " colours")
		assert(s.unlock.kind ~= "robux", "no Robux styles (D48)")
		if s.unlock.kind == "worldCatches" then
			local any = false
			for _, def in types do
				if def.world == s.unlock.world then
					any = true
				end
			end
			assert(any, s.id .. " asks for a world with no clouds")
		end
	end
	assert(seen[cfg.DefaultStyle], "default style missing")
end

return tests

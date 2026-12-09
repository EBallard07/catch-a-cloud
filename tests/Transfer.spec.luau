--!strict
-- Gate tests for D28d (PLAN.md sections 22 and 23): gifts and trades never
-- lose or copy anything, whichever step a server stops at.
local Transfer = require("../src/shared/Transfer")
local DataSchema = require("../src/shared/DataSchema")
local DataConfig = require("../src/shared/Config/DataConfig")

local tests = {}
local NOW = 1_800_000_000
local CAP = DataConfig.CollectionCap
local cfg = DataSchema.transferConfig()

local function save()
	local d = DataSchema.template()
	DataSchema.addCloud(d, "Sunny", NOW, CAP, nil)
	DataSchema.addCloud(d, "Sunny", NOW, CAP, "Golden")
	DataSchema.addCloud(d, "Rainy", NOW, CAP, nil)
	d.island.items.Lamp = 2
	d.shop.owned.CloudHat = 1
	d.shop.equipped.hat = "CloudHat"
	return d
end

local function uidOf(d, cloudType, variant)
	for uid, c in d.clouds do
		if c.type == cloudType and c.variant == variant then
			return uid
		end
	end
	error("no " .. cloudType)
end

-- everything a save holds that can move, as one comparable string
local function worth(d): string
	local kinds = {}
	for _, c in d.clouds do
		table.insert(kinds, c.type .. ":" .. (c.variant or "Normal"))
	end
	for _, e in d.outbox do
		for _, c in e.bundle.clouds do
			table.insert(kinds, c.type .. ":" .. (c.variant or "Normal"))
		end
	end
	table.sort(kinds)
	local lamp = (d.island.items.Lamp or 0)
	local hat = (d.shop.owned.CloudHat or 0)
	for _, e in d.outbox do
		lamp += e.bundle.decor.Lamp or 0
		hat += e.bundle.items.CloudHat or 0
	end
	return table.concat(kinds, ",") .. "|Lamp" .. lamp .. "|Hat" .. hat
end

local function offer(d)
	return { clouds = { uidOf(d, "Sunny", "Golden") }, decor = { Lamp = 1 }, items = { CloudHat = 1 } }
end

tests["Transfer: offers are checked against what the save really has"] = function()
	local d = save()
	assert(Transfer.checkOffer(d, offer(d), cfg))
	local function why(o)
		local ok, reason = Transfer.checkOffer(d, o, cfg)
		assert(not ok, "accepted a bad offer")
		return reason
	end
	assert(why({ clouds = { "nope" }, decor = {}, items = {} }) == "no_cloud")
	local u = uidOf(d, "Rainy", nil)
	assert(why({ clouds = { u, u }, decor = {}, items = {} }) == "bad_offer", "same cloud twice")
	assert(why({ clouds = {}, decor = { Lamp = 3 }, items = {} }) == "no_decor")
	assert(why({ clouds = {}, decor = { Lamp = 0.5 }, items = {} }) == "bad_offer")
	assert(why({ clouds = {}, decor = {}, items = { SunCrown = 1 } }) == "robux")
	assert(why({ clouds = {}, decor = {}, items = { JumpCoil = 1 } }) == "no_item")
	assert(why("give me everything") == "bad_offer")
	d.plots[1].cloudUid = u
	assert(why({ clouds = { u }, decor = {}, items = {} }) == "on_plot")
	d.plots[1].cloudUid = nil
	d.pet = "Rainy:Normal"
	assert(why({ clouds = { u }, decor = {}, items = {} }) == "pet", "gave away the only pet cloud")
	d.island.decor["1"] = "Lamp"
	d.island.decor["2"] = "Lamp"
	assert(why({ clouds = {}, decor = { Lamp = 1 }, items = {} }) == "no_decor", "gave a placed lamp")
end

tests["Transfer: prepare moves items into the outbox and nothing else"] = function()
	local d = save()
	local before = worth(d)
	local o = offer(d)
	Transfer.take(d, o, "t1", 200, "trade", NOW)
	assert(worth(d) == before, "prepare lost or made something")
	assert(d.clouds[o.clouds[1]] == nil and d.island.items.Lamp == 1 and d.shop.owned.CloudHat == nil)
	assert(d.shop.equipped.hat == nil, "gave away a worn hat but still wearing it")
	assert(d.outbox.t1.to == 200 and #d.outbox.t1.bundle.clouds == 1)
end

tests["Transfer: a full trade moves each side once, even if messages repeat"] = function()
	local a, b = save(), save()
	local total = worth(a) .. "/" .. worth(b)
	local ea = Transfer.take(a, offer(a), "t2", 2, "trade", NOW)
	local eb = Transfer.take(
		b,
		{ clouds = { uidOf(b, "Rainy", nil) }, decor = {}, items = {} },
		"t2",
		1,
		"trade",
		NOW
	)
	-- both sides commit, messages arrive, outboxes are cleared
	assert(Transfer.recovery(ea, Transfer.commitState(nil)) == "send")
	assert(Transfer.receive(b, "t2", ea.bundle, cfg, DataSchema.addCloud, NOW, CAP))
	assert(Transfer.receive(a, "t2", eb.bundle, cfg, DataSchema.addCloud, NOW, CAP))
	a.outbox.t2, b.outbox.t2 = nil, nil
	-- a repeated message (server stopped before clearing) pays nothing
	assert(not Transfer.receive(b, "t2", ea.bundle, cfg, DataSchema.addCloud, NOW, CAP))
	assert(b.island.items.Lamp == 3 and b.shop.owned.CloudHat == 2)
	assert(a.island.items.Lamp == 1 and a.shop.owned.CloudHat == nil)
	assert(DataSchema.cloudCount(a) == 3 and DataSchema.cloudCount(b) == 3)
	assert(total ~= worth(a) .. "/" .. worth(b), "nothing moved")
end

tests["Transfer: a stop before commit gives both sides their items back"] = function()
	local a = save()
	local before = worth(a)
	local e = Transfer.take(a, offer(a), "t3", 2, "trade", NOW)
	-- next load: no record yet -> write aborted (unless committed) -> refund
	assert(Transfer.recovery(e, nil) == "abort")
	local written = Transfer.abortState(nil)
	assert(Transfer.recovery(e, written) == "refund")
	assert(Transfer.refund(a, "t3", cfg, DataSchema.addCloud, NOW, CAP))
	assert(worth(a) == before and next(a.outbox) == nil, "refund lost something")
	assert(not Transfer.refund(a, "t3", cfg, DataSchema.addCloud, NOW, CAP), "refunded twice")
end

tests["Transfer: commit and abort can't both win"] = function()
	assert(Transfer.commitState(nil) == "committed")
	assert(Transfer.commitState("aborted") == "aborted", "committed an aborted trade")
	assert(Transfer.abortState("committed") == "committed", "aborted a committed trade")
	assert(Transfer.abortState(nil) == "aborted")
	local e: any = { kind = "trade" }
	assert(Transfer.recovery(e, "committed") == "send")
	assert(Transfer.recovery({ kind = "gift" } :: any, nil) == "send", "gifts always resend")
end

tests["Transfer: a broken outbox entry hands its items back, never drops them"] = function()
	local d = save()
	d.outbox = {
		good = {
			to = 5,
			kind = "gift",
			at = NOW,
			bundle = { clouds = { { type = "Windy" } }, decor = {}, items = {} },
		},
		broken = { to = "who", kind = "trade", bundle = { clouds = {}, decor = { Lamp = 4 }, items = {} } },
		junk = 42,
	} :: any
	local loaded = DataSchema.load(d)
	assert(loaded, "save with a broken outbox failed to load")
	assert(loaded.outbox.good and loaded.outbox.broken == nil and loaded.outbox.junk == nil)
	assert(loaded.island.items.Lamp == 6, "broken entry's lamps were dropped")
end

tests["Transfer: received ids are capped and bundles from messages are cleaned"] = function()
	local d = save()
	for i = 1, 250 do
		Transfer.receive(
			d,
			"id" .. i,
			{ clouds = {}, decor = {}, items = {} },
			cfg,
			DataSchema.addCloud,
			NOW,
			CAP
		)
	end
	assert(#d.received == Transfer.MAX_RECEIVED)
	local b = Transfer.cleanBundle({
		clouds = {
			{ type = "Sunny", variant = "Golden" },
			{ type = "Dragon" },
			{ type = "Rainy", variant = "Shiny" },
		},
		decor = { Lamp = 2.9, Nope = 1 },
		items = { CloudHat = 1, PetGoldenSunny = 1 },
	}, cfg)
	assert(b and #b.clouds == 1 and b.decor.Lamp == 2 and b.decor.Nope == nil)
	assert(b.items.CloudHat == 1 and b.items.PetGoldenSunny == nil)
	assert(Transfer.cleanBundle({ clouds = { { type = "Dragon" } } }, cfg) == nil)
end

tests["Transfer: receiving never loses a cloud to a full collection"] = function()
	local d = DataSchema.template()
	for _ = 1, CAP do
		DataSchema.addCloud(d, "Sunny", NOW, CAP, nil)
	end
	Transfer.receive(
		d,
		"x",
		{ clouds = { { type = "Rainy" } }, decor = {}, items = {} },
		cfg,
		DataSchema.addCloud,
		NOW,
		CAP
	)
	assert(DataSchema.cloudCount(d) == CAP + 1, "received cloud was dropped")
end

tests["Transfer: a cloud out on loan can't be picked, offered or gifted (Codex review)"] = function()
	local d = save()
	local golden = uidOf(d, "Sunny", "Golden")
	local away = { [golden] = true }
	local ok, why = Transfer.checkOffer(d, offer(d), cfg, away)
	assert(not ok and why == "borrowed", "offered a loaned cloud: " .. tostring(why))
	assert(Transfer.checkOffer(d, offer(d), cfg, {}), "an empty set changes nothing")
	local none, pickWhy = Transfer.pickClouds(d, { "Sunny:Golden" }, away)
	assert(none == nil and pickWhy == "no_cloud", "picked a loaned cloud")
	assert(Transfer.pickClouds(d, { "Sunny:Golden" }), "home again, it can be picked")
end

tests["Transfer: clouds offered by kind skip planted ones"] = function()
	local d = save()
	DataSchema.addCloud(d, "Sunny", NOW, CAP, nil)
	local first = uidOf(d, "Sunny", nil)
	d.plots[1].cloudUid = first
	local uids = Transfer.pickClouds(d, { "Sunny:Normal" })
	assert(uids and uids[1] ~= first, "picked the planted cloud")
	local none, why = Transfer.pickClouds(d, { "Sunny:Normal", "Sunny:Normal" })
	assert(none == nil and why == "no_cloud")
	_, why = Transfer.pickClouds(d, { "a", "b", "c", "d", "e" })
	assert(why == "too_many")
end

tests["Transfer: a bundle that would pass a cap is refused before anything moves"] = function()
	local d = save()
	d.island.items.Lamp = cfg.decorMax - 1
	local ok, why = Transfer.fits(d, { clouds = {}, decor = { Lamp = 3 }, items = {} }, nil, cfg)
	assert(not ok and why == "decor_full", "overflow would have been lost")
	assert(Transfer.fits(d, { clouds = {}, decor = { Lamp = 1 }, items = {} }, nil, cfg))
	-- in a trade, what you give away makes room first
	assert(
		Transfer.fits(
			d,
			{ clouds = {}, decor = { Lamp = 3 }, items = {} },
			{ clouds = {}, decor = { Lamp = 2 }, items = {} },
			cfg
		)
	)
	d.shop.owned.CloudHat = cfg.itemMax
	ok, why = Transfer.fits(d, { clouds = {}, decor = {}, items = { CloudHat = 1 } }, nil, cfg)
	assert(not ok and why == "items_full")
end

tests["Refund: an aborted trade gives everything back even if the space was filled"] = function()
	local d = save()
	d.shop.owned.CloudHat = 99
	d.island.items.Lamp = 99
	local e = Transfer.take(
		d,
		{ clouds = { uidOf(d, "Rainy", nil) }, decor = { Lamp = 5 }, items = { CloudHat = 3 } },
		"t9",
		2,
		"trade",
		NOW
	)
	assert(e and d.shop.owned.CloudHat == 96 and d.island.items.Lamp == 94)
	-- the sender fills the freed space before the trade aborts
	d.shop.owned.CloudHat = 99
	d.island.items.Lamp = 99
	while DataSchema.addCloud(d, "Sunny", NOW, CAP, nil) do
	end
	local clouds = DataSchema.cloudCount(d)
	assert(Transfer.refund(d, "t9", cfg, DataSchema.addCloud, NOW, CAP))
	assert(d.shop.owned.CloudHat == 102, "refunded items were trimmed at the cap")
	assert(d.island.items.Lamp == 104, "refunded decor was trimmed at the cap")
	assert(DataSchema.cloudCount(d) == clouds + 1, "the refunded cloud was lost")
	-- the next load keeps the counts over the cap
	local loaded = assert(DataSchema.load(d))
	assert(
		loaded.shop.owned.CloudHat == 102 and loaded.island.items.Lamp == 104,
		"a reload trimmed the refund"
	)
	-- clouds have a finite ceiling that still fits every pending refund
	assert(Transfer.REFUND_CLOUDS == Transfer.ROOM + Transfer.MAX_OUTBOX * Transfer.MAX_CLOUDS)
	local full = save()
	while DataSchema.addCloud(full, "Sunny", NOW, CAP + Transfer.ROOM, nil) do
	end
	assert(DataSchema.cloudCount(full) == CAP + Transfer.ROOM, "receiving went past cap + ROOM")
	local back = { clouds = {}, decor = {}, items = {} }
	for _ = 1, Transfer.MAX_OUTBOX * Transfer.MAX_CLOUDS do
		table.insert(back.clouds, { type = "Rainy" })
	end
	Transfer.add(full, back :: any, cfg, DataSchema.addCloud, NOW, CAP, true)
	assert(
		DataSchema.cloudCount(full) == CAP + Transfer.REFUND_CLOUDS,
		"the largest possible refund was trimmed"
	)
	-- and getting more never takes any away
	assert(Transfer.capAdd(102, 1, 99) == 102, "capAdd took items away")
	assert(Transfer.capAdd(50, 70, 99) == 99)
end

tests["Transfer: tiers survive a trade and an aborted-trade refund (D31)"] = function()
	local a, b = DataSchema.template(), DataSchema.template()
	DataSchema.addCloud(a, "Sunny", NOW, CAP, nil, nil)
	DataSchema.addCloud(a, "Sunny", NOW, CAP, nil, "Legendary")
	-- an old-style kind means the Common one, never the Legendary
	local picked = assert(Transfer.pickClouds(a, { "Sunny:Normal" }))
	assert(a.clouds[picked[1]].tier == nil, "two-part kind picked a rare cloud")
	local rare = assert(Transfer.pickClouds(a, { "Sunny:Normal:Legendary" }))
	assert(a.clouds[rare[1]].tier == "Legendary", "three-part kind picks the tier")
	assert(Transfer.pickClouds(a, { "Sunny:Normal:Epic" }) == nil, "a tier you don't have")
	-- trade the Legendary
	local e = Transfer.take(a, { clouds = rare, decor = {}, items = {} }, "r1", 2, "trade", NOW)
	assert(e.bundle.clouds[1].tier == "Legendary", "bundle keeps the tier")
	assert(Transfer.receive(b, "r1", e.bundle, cfg, DataSchema.addCloud, NOW, CAP))
	local got = nil
	for _, c in b.clouds do
		got = c
	end
	assert(got and got.tier == "Legendary", "receiver got a Common")
	-- an aborted trade refunds the tier too
	local c = DataSchema.template()
	DataSchema.addCloud(c, "Rainy", NOW, CAP, "Golden", "Mythic")
	local uid = next(c.clouds)
	Transfer.take(c, { clouds = { uid :: string }, decor = {}, items = {} }, "r2", 2, "trade", NOW)
	assert(Transfer.refund(c, "r2", cfg, DataSchema.addCloud, NOW, CAP))
	local back = nil
	for _, cl in c.clouds do
		back = cl
	end
	assert(back and back.tier == "Mythic" and back.variant == "Golden", "refund lost the tier")
	-- cleaned bundles from messages keep valid tiers and drop junk ones
	local clean = Transfer.cleanBundle(
		{ clouds = { { type = "Sunny", tier = "Epic" }, { type = "Sunny", tier = "Fake" } } },
		cfg
	)
	assert(clean and #clean.clouds == 1 and clean.clouds[1].tier == "Epic", "clean kept a junk tier")
end

return tests

-- Gate tests for D21 slice 1 (PLAN.md section 16): who sees dev tools, the
-- style by join order, the starter-cloud pick and the fall check.
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

local DevAccess = require("../src/shared/DevAccess")
local Guide = require("../src/shared/Guide")
local FallCheck = require("../src/shared/FallCheck")
local RateLimiter = require("../src/shared/RateLimiter")

local OWNER = 1274695523
local STYLES = { "Ring", "Track" }

local tests = {}

tests["DevAccess: only the owning user sees dev tools"] = function()
	assert(DevAccess.canUseDevTools(OWNER, true, OWNER), "owner refused")
	assert(not DevAccess.canUseDevTools(42, true, OWNER), "a player saw dev tools")
	assert(not DevAccess.canUseDevTools(-1, true, OWNER), "a Studio test player saw dev tools")
	assert(not DevAccess.canUseDevTools(0, true, 0), "an unknown user id matched")
end

tests["DevAccess: a group place shows them to no one"] = function()
	assert(not DevAccess.canUseDevTools(999, false, 999), "group id matched a user id")
end

tests["DevAccess: styles alternate by join order"] = function()
	local got = {}
	for n = 1, 4 do
		got[n] = DevAccess.styleForJoin(n, STYLES)
	end
	assert(
		got[1] == "Ring" and got[2] == "Track" and got[3] == "Ring" and got[4] == "Track",
		table.concat(got, ",")
	)
	assert(DevAccess.styleForJoin(0, STYLES) == "Ring", "join 0 not clamped to the first style")
end

tests["Guide: picks the nearest starter and skips other clouds"] = function()
	local from = Vector3.new(0, 0, 0)
	local pick = Guide.pickStarter(from, {
		{ id = "far", position = Vector3.new(50, 0, 0), isStarter = true },
		{ id = "roamer", position = Vector3.new(2, 0, 0), isStarter = false },
		{ id = "near", position = Vector3.new(0, 7, -16), isStarter = true },
	})
	assert(pick and pick.id == "near", "picked " .. tostring(pick and pick.id))
end

tests["Guide: no starter means no beam"] = function()
	local pick = Guide.pickStarter(Vector3.new(0, 0, 0), {
		{ id = "roamer", position = Vector3.new(2, 0, 0), isStarter = false },
	})
	assert(pick == nil, "picked a non-starter")
	assert(Guide.pickStarter(Vector3.new(0, 0, 0), {}) == nil, "picked from nothing")
end

tests["FallCheck: below the plane plus the margin counts as fallen"] = function()
	local plane = -40
	assert(FallCheck.isBelow(plane, plane), "on the plane not fallen")
	assert(FallCheck.isBelow(plane + FallCheck.Margin - 0.1, plane), "just inside the margin not fallen")
	assert(not FallCheck.isBelow(plane + FallCheck.Margin, plane), "at the margin counted as fallen")
	assert(not FallCheck.isBelow(52, plane), "standing on an island counted as fallen")
end

tests["FallCheck: one return home per second per player"] = function()
	-- WorldService uses RateLimiter.new(1, 1) for this
	local limiter = RateLimiter.new(1, 1)
	assert(limiter:allow("p", 10), "first return refused")
	assert(not limiter:allow("p", 10.3), "second touch in the same fall sent home again")
	assert(limiter:allow("p", 11.1), "a new fall a second later refused")
end

return tests

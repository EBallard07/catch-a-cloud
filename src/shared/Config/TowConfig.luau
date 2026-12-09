--!strict
-- Tow it home (D31 S4, PLAN.md section 26): a caught cloud joins the
-- collection at once and floats behind you on a rope until you reach your
-- home island, where it docks in the first empty pen. Placeholders, tuned
-- from telemetry.

local TowConfig = {
	Max = 3, -- clouds towed at once; later catches wait at home, unpenned
	SlowFrom = "Epic", -- this tier and up tow a little slower
	SlowFactor = 0.85, -- walk speed while towing one of them
	DockRange = 34, -- studs (flat) from the home island's centre that count as home
	DockHeight = 30, -- and at most this far above or below its top
	CheckEvery = 0.4, -- seconds between arrival checks

	-- the floating cloud: its size, and where each tow floats from the root
	-- (x right, y up, z behind). Up and beside you like a pet, so it never
	-- hides you from the camera; the left one sits above the pet (-2.8, 1.6).
	Size = 2.6,
	Spots = {
		{ 3, 3, 0.5 },
		{ -3, 4.4, 1.2 },
		{ 0, 5, 2 },
		{ 0, 7.8, 2.8 }, -- a borrowed cloud (D31 S5) floats highest, on a pink rope
	} :: { { number } },
}

return TowConfig

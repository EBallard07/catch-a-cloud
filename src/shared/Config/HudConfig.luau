--!strict
-- On-screen clutter switches (2026-12-11 polish pass). Each trim is one line
-- here, so any of them can be turned back on without touching the screens.

local HudConfig = {
	-- Opening a window (Shop, Cloud Book, Pets...) closes the one already open.
	-- TradePanel is never closed by this: a live trade stays on screen.
	OnePanelAtATime = true,
	KeepOpen = { TradePanel = true },

	-- The "You caught X! +5 fluff" toast. The rarity card already names the
	-- cloud and the fluff counter counts up, so it is off.
	CatchToast = false,
	-- "Take your X home! (2/3)" for every cloud on the rope. Off: only the
	-- first cloud of each trip gets the line.
	TowToastEveryCloud = false,
	-- Nimbus says a cheer word on some catches; off keeps the happy hop.
	NimbusCatchWords = false,

	-- How far away (studs) the floating signs show. Shorter means fewer labels
	-- stacked on screen at once.
	PortalSignDistance = 120, -- was 240
	PenBoardDistance = 45, -- was 90
	LockBoardDistance = 45, -- was 90 (the pen lock and snatch signs)
}

return HudConfig

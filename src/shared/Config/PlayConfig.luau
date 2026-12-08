--!strict
-- Island play (D30, PLAN.md section 25). Every offset is in studs from the
-- island's pivot (World/Worlds/<id>, its top-surface centre), so an island
-- that moves or is rebuilt keeps its activities. Spots were chosen in Studio on
-- 2026-12-08: flat ground at least 22 studs from the Spawn, PortalHome, bounce
-- pads and critters. Free, repeatable play: nothing here pays or saves.
--
-- Codex may supply art at Templates/Play/<Piece> (pivot at the bottom centre);
-- the stand-in shapes below are used until then.

export type Cube = { at: { number }, size: { number }, note: number, color: { number } }

local PlayConfig = {
	Pieces = { "JellyCube", "Wafer", "StarPad", "Bubble", "LilyPad" },

	-- Candy Sky: three jelly cubes climb toward a floating wafer. Each cube aims
	-- the bounce at the next one (the last at the wafer) and plays its note.
	CandySky = {
		cubes = {
			{ at = { -20, 0, 10 }, size = { 7, 5, 7 }, note = 1.0, color = { 255, 140, 196 } }, -- C
			{ at = { -20, 0, 0 }, size = { 7, 8, 7 }, note = 1.26, color = { 150, 230, 190 } }, -- E
			{ at = { -20, 0, -10 }, size = { 7, 11, 7 }, note = 1.5, color = { 190, 160, 255 } }, -- G
		} :: { Cube },
		wafer = { at = { -20, 25, -34 }, size = { 16, 2, 12 }, color = { 240, 205, 150 } },
		apex = 5, -- studs a cube's jump rises above the higher of its two tops
		finaleNote = 2.0, -- the high C on landing on the wafer
	},

	-- Starry Night: step on the stars in order.
	StarryNight = {
		pads = { { -30, 0, 0 }, { 0, 0, -25 }, { 30, 0, 0 } },
		padSize = 9, -- diameter
		bunnySeconds = 4, -- the cloud bunny's hop across the moon
		resetSeconds = 1.5, -- after the hop, the trail clears for another go
	},

	-- Bubble Bay: board the bubble, float one loop over the lily pads, pop.
	BubbleBay = {
		centre = { -65, 0, -45 },
		radius = 22,
		height = 12,
		seconds = 16,
		rise = 1.5,
		startAngle = math.pi, -- the dock sits on the loop's -X side
		bubbleSize = 9,
		lilyAngles = { 0.25, 0.5, 0.75 }, -- turns of the loop after the dock
		lilySize = 8,
		boardReach = 14, -- studs from the dock to board (server check)
	},
}

return PlayConfig

--!strict
-- Soft stealing (D31 S5, PLAN.md section 26): another player can borrow a
-- cloud you are towing or one in an unlocked pen. They tow it to their
-- island's visitor pen, where it earns for them for a few minutes, then it
-- floats back to you. Nothing is ever lost. Placeholders, tuned from telemetry.

local SnatchConfig = {
	TowHold = 1.5, -- seconds to hold the Snatch prompt on a towed cloud
	PenHold = 3, -- and on a cloud in a pen
	HoldGrace = 0.3, -- seconds of network jitter the server forgives on a hold (Codex review)
	TakeBackHold = 0.5, -- the owner taking a borrowed cloud back while it is towed
	Range = 16, -- studs from the cloud (or its pad) a snatch or take back is accepted

	-- D41 (Emile approved 2026-12-11): a teleport can't carry off a cloud
	-- borrowed this recently; it stays behind and floats back to its owner
	TeleportKeepSeconds = 10,
	TowSeconds = 60, -- a borrower who doesn't reach home by then loses the cloud back
	VisitSeconds = 180, -- how long it earns in the borrower's visitor pen
	ImmuneSeconds = 600, -- a cloud that just came home can't be borrowed again

	LockSeconds = 90, -- the pen lock button keeps your pens safe this long
	LockCooldown = 120, -- then it needs this long before it can be pressed again
	SafeLevel = 2, -- islands at this level or lower are always safe (new players)
}

return SnatchConfig

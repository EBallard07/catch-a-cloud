--!strict
-- Nimbus, the little cloud spirit who floats beside the player (D27 S4). Each
-- tip is said once, the first time its moment happens, and saved in `tips` so
-- Nimbus never repeats itself or nags. Tapping Nimbus replays tips the player
-- has already heard, one at a time. Pure Luau.

local Nimbus = {}

export type Tip = { id: string, text: string }

-- Short words for young readers. Order is the order taps replay them in.
Nimbus.TIPS = {
	{ id = "hello", text = "Hi, I'm Nimbus! Let's catch clouds and grow your island!" },
	{ id = "firstCatch", text = "Yay! Every cloud you catch helps your plants grow!" },
	{ id = "firstPlant", text = "A seed! Catch more clouds and watch it sprout!" },
	{ id = "firstHarvest", text = "Sunbeams! Use them to make your island bigger!" },
	{ id = "book", text = "A new cloud for your Cloud Book! Can you find them all?" },
	{ id = "levelUp", text = "Your island grew! Add some decor to make it pretty!" },
	{ id = "trade", text = "Someone wants to trade! Swap clouds with friends!" },
	{ id = "giant", text = "A Giant Cloud! Catch it together with everyone!" },
	{ id = "visit", text = "Visit a friend's island and water their plants!" },
} :: { Tip }

local BY_ID: { [string]: Tip } = {}
for _, tip in Nimbus.TIPS do
	BY_ID[tip.id] = tip
end

-- Little happy words for cheers; never saved, never a tip.
Nimbus.CHEERS = { "Yay!", "Woo!", "So fluffy!", "You did it!", "Hooray!" }

function Nimbus.isTip(id: any): boolean
	return type(id) == "string" and BY_ID[id] ~= nil
end

function Nimbus.text(id: string): string?
	local tip = BY_ID[id]
	return if tip then tip.text else nil
end

-- The tip to say for this moment, or nil if it was already heard (or unknown).
function Nimbus.tipFor(seen: { [string]: boolean }, id: string): string?
	if not BY_ID[id] or seen[id] then
		return nil
	end
	return id
end

-- Tapping Nimbus: the next heard tip after `lastIndex` (wrapping round), and
-- its index. Returns nil when nothing has been heard yet.
function Nimbus.replay(seen: { [string]: boolean }, lastIndex: number): (string?, number)
	local n = #Nimbus.TIPS
	for step = 1, n do
		local i = ((lastIndex + step - 1) % n) + 1
		local tip = Nimbus.TIPS[i]
		if seen[tip.id] then
			return tip.id, i
		end
	end
	return nil, lastIndex
end

-- A cheer word picked from a roll in [0, 1).
function Nimbus.cheer(roll: number): string
	local n = #Nimbus.CHEERS
	local i = math.clamp(math.floor(roll * n) + 1, 1, n)
	return Nimbus.CHEERS[i]
end

return Nimbus

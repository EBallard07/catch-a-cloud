--!strict
-- Paid boosts (D7, Robux war room 2026-12-10). Pure Luau: the config, the
-- passes a player owns and Roblox's policy answers are passed in, so Lune can
-- test every rule. The server decides; the client only shows the result.

local Boosts = {}

export type Config = {
	Passes: { [string]: any },
	Products: { [string]: any },
	MaxPaidLuck: number,
	MaxSunbeams: number,
	MaxPenRate: number,
	MaxExtraPens: number,
	MaxServerLuckMinutes: number,
}

-- What Roblox's PolicyService says about one player. Unknown (the call
-- failed) is read as the strictest answer.
export type Policy = { randomRestricted: boolean, paidTradingAllowed: boolean }
Boosts.STRICT_POLICY = table.freeze({ randomRestricted = true, paidTradingAllowed = false }) :: Policy

-- Is this pass or product switched on (has a real Roblox id)?
function Boosts.isOn(def: any): boolean
	return type(def) == "table" and type(def.id) == "number" and def.id > 0
end

local function num(x: any, default: number): number
	return if type(x) == "number" and x == x then x else default
end

-- All paid luck for a player: Lucky Catch times Server Luck (while it runs),
-- capped. 1 means none. A player Roblox restricts from paid random items
-- always gets 1, so paid luck never touches their odds.
function Boosts.paidLuck(
	cfg: Config,
	owned: { [string]: boolean },
	serverLuckUntil: number?,
	now: number,
	policy: Policy
): number
	if policy.randomRestricted then
		return 1
	end
	local luck = 1
	local pass = cfg.Passes.LuckyCatch
	if pass and owned.LuckyCatch and Boosts.isOn(pass) then
		luck *= math.max(1, num(pass.luck, 1))
	end
	local product = cfg.Products.ServerLuck
	if product and Boosts.isOn(product) and serverLuckUntil and now < serverLuckUntil then
		luck *= math.max(1, num(product.luck, 1))
	end
	return math.clamp(luck, 1, math.max(1, cfg.MaxPaidLuck))
end

-- One multiplier from an owned pass field, capped; 1 when not owned or off.
local function passMultiplier(cfg: Config, owned: { [string]: boolean }, field: string, cap: number): number
	local best = 1
	for id, pass in cfg.Passes do
		if owned[id] and Boosts.isOn(pass) and type(pass[field]) == "number" then
			best = math.max(best, pass[field])
		end
	end
	return math.clamp(best, 1, math.max(1, cap))
end

function Boosts.sunbeamMultiplier(cfg: Config, owned: { [string]: boolean }): number
	return passMultiplier(cfg, owned, "sunbeams", cfg.MaxSunbeams)
end

function Boosts.penRate(cfg: Config, owned: { [string]: boolean }): number
	return passMultiplier(cfg, owned, "penRate", cfg.MaxPenRate)
end

-- What a pen's rate is multiplied by: Fast Pens times 2x Sunbeams, each
-- capped (pens pay Sunbeams, so 2x Sunbeams counts there too).
function Boosts.penBoost(cfg: Config, owned: { [string]: boolean }): number
	return Boosts.penRate(cfg, owned) * Boosts.sunbeamMultiplier(cfg, owned)
end

-- Sunbeams after the 2x Sunbeams pass, whole Sunbeams.
function Boosts.sunbeams(cfg: Config, owned: { [string]: boolean }, amount: number): number
	return math.floor(math.max(0, amount) * Boosts.sunbeamMultiplier(cfg, owned))
end

function Boosts.extraPens(cfg: Config, owned: { [string]: boolean }): number
	local n = 0
	for id, pass in cfg.Passes do
		if owned[id] and Boosts.isOn(pass) and type(pass.pens) == "number" then
			n += math.floor(pass.pens)
		end
	end
	return math.clamp(n, 0, math.max(0, cfg.MaxExtraPens))
end

-- When Server Luck ends after one more buy at `now`: time stacks, capped.
function Boosts.extendServerLuck(cfg: Config, until_: number?, now: number): number
	local product = cfg.Products.ServerLuck
	local minutes = if product then num(product.minutes, 0) else 0
	local start = math.max(now, until_ or now)
	return math.min(start + minutes * 60, now + cfg.MaxServerLuckMinutes * 60)
end

-- The VIP daily chest (one a UTC day, never clouds): Sunbeams and fluff if it
-- is due today, else nil. `lastDay` is the day it was last given (any junk
-- reads as never); `penRate` is the player's pen income per second.
function Boosts.vipChest(
	cfg: Config,
	owned: { [string]: boolean },
	lastDay: any,
	today: number,
	penRate: number
): (number?, number?)
	local vip = cfg.Passes.VIP
	if not (vip and owned.VIP and Boosts.isOn(vip)) then
		return nil, nil
	end
	if type(lastDay) == "number" and lastDay >= today then
		return nil, nil
	end
	local fromPens = num(vip.chestPenMinutes, 0) * 60 * math.max(0, num(penRate, 0))
	local sunbeams = math.floor(math.max(num(vip.chestSunbeams, 0), fromPens))
	return sunbeams, math.floor(math.max(0, num(vip.chestFluff, 0)))
end

-- The tags a player shows (VIP, Supporter), joined; nil when none.
function Boosts.tagFor(cfg: Config, owned: { [string]: boolean }): string?
	local list = {}
	local ids = {}
	for id in cfg.Passes do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return cfg.Passes[a].order < cfg.Passes[b].order
	end)
	for _, id in ids do
		local pass = cfg.Passes[id]
		if owned[id] and Boosts.isOn(pass) and type(pass.tag) == "string" then
			table.insert(list, pass.tag)
		end
	end
	return if #list > 0 then table.concat(list, "  ") else nil
end

-- Can a cloud caught with paid luck move between these two players? Both must
-- be allowed to trade paid items.
function Boosts.luckyMayMove(a: Policy, b: Policy): boolean
	return a.paidTradingAllowed and b.paidTradingAllowed
end

-- The uids of a save's lucky clouds, as a set.
function Boosts.luckyUids(data: any): { [string]: boolean }
	local out = {}
	for uid, cloud in data.clouds do
		if type(cloud) == "table" and cloud.lucky == true then
			out[uid] = true
		end
	end
	return out
end

-- A new set with every uid of `a` and `b` (either may be nil).
function Boosts.union(a: { [string]: boolean }?, b: { [string]: boolean }?): { [string]: boolean }
	local out = {}
	for uid in a or {} do
		out[uid] = true
	end
	for uid in b or {} do
		out[uid] = true
	end
	return out
end

-- Odds (Roblox paid random items policy: a boost's effect is shown as numbers
-- before purchase, and the odds update while it runs). Every tier's chance as
-- a percentage, lowest tier first. `rarity` is RarityConfig, `luck` the total
-- (net times paid).
function Boosts.odds(rarity: any, luck: number): { { id: string, percent: number } }
	local l = math.max(1, num(luck, 1))
	local total = 0
	for i, id in rarity.Order do
		local w = rarity.Tiers[id].weight
		total += if i == 1 then w else w * l
	end
	local out = {}
	for i, id in rarity.Order do
		local w = rarity.Tiers[id].weight
		table.insert(out, { id = id, percent = (if i == 1 then w else w * l) / total * 100 })
	end
	return out
end

-- "60%", "4.5%", "0.09%", "0.009%": two significant digits, never "1e+02".
function Boosts.formatPercent(p: number): string
	if p >= 99.95 then
		return "100%"
	elseif p >= 10 then
		return string.format("%d%%", math.floor(p + 0.5))
	elseif p >= 1 then
		return (string.gsub(string.format("%.1f", p), "%.0$", "")) .. "%"
	elseif p <= 0 then
		return "0%"
	end
	local digits = math.max(2, 1 - math.floor(math.log10(p)))
	local text = string.format("%." .. digits .. "f", p)
	text = string.gsub(text, "0+$", "")
	return text .. "%"
end

-- One line for the Cloud Book and the shop: "Common 60% · Uncommon 25% · ...".
function Boosts.oddsLine(rarity: any, luck: number): string
	local parts = {}
	for _, row in Boosts.odds(rarity, luck) do
		local name = rarity.Tiers[row.id].displayName or row.id
		table.insert(parts, name .. " " .. Boosts.formatPercent(row.percent))
	end
	return table.concat(parts, " · ")
end

return Boosts

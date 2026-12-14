--!strict
-- Cloud Kingdom rules (D46 to D51, approved 2026-12-14): which castle pieces
-- an island level has, which styles a save has (bought, or earned by play),
-- picking a style per piece and the castle's three colours, and the save's
-- `kingdom` record (D50). Each action checks everything first and only then
-- changes the data, so a refused action changes nothing. Pure Luau: configs
-- are passed in, so Lune can test every path.

local Kingdom = {}

export type State = {
	styles: { [string]: string }, -- piece id -> style id (missing = the default)
	owned: { [string]: boolean }, -- styles bought with Sunbeams (earned ones are worked out from play)
	colours: { [string]: number }, -- "wall" | "roof" | "trim" -> KingdomConfig.Colours index, 0 = the style's own
}

type Cfg = any
type CloudTypes = { [string]: { world: string } }

function Kingdom.template(): State
	return { styles = {}, owned = {}, colours = { wall = 0, roof = 0, trim = 0 } }
end

local function styleDef(cfg: Cfg, id: any): any
	if type(id) ~= "string" then
		return nil
	end
	for _, s in cfg.Styles do
		if s.id == id then
			return s
		end
	end
	return nil
end
Kingdom.style = styleDef

function Kingdom.piece(cfg: Cfg, id: any): any
	if type(id) ~= "string" then
		return nil
	end
	for _, p in cfg.Pieces do
		if p.id == id then
			return p
		end
	end
	return nil
end

-- The pieces an island of `level` has, in build order.
function Kingdom.pieces(cfg: Cfg, level: number): { any }
	local out = {}
	for _, p in cfg.Pieces do
		if p.level <= level then
			table.insert(out, p)
		end
	end
	return out
end

local function bookEntries(data: any): number
	local n = 0
	for _, v in (if type(data.book) == "table" then data.book else {}) do
		if type(v) == "number" and v > 0 then
			n += 1
		end
	end
	return n
end

local function worldCatches(data: any, world: string, cloudTypes: CloudTypes): number
	local n = 0
	local catches = type(data.stats) == "table" and data.stats.catches or {}
	for id, def in cloudTypes do
		if def.world == world and type(catches[id]) == "number" then
			n += catches[id]
		end
	end
	return n
end

local function eggCount(data: any): number
	local n = 0
	local eggs = type(data.plaza) == "table" and data.plaza.eggs or {}
	for _, v in eggs do
		if v == true then
			n += 1
		end
	end
	return n
end

-- How far a save is toward earning `styleId`: have, need. A default style is
-- 1 of 1; a Sunbeam style is 1 of 1 once bought, else 0 of 1.
function Kingdom.progress(cfg: Cfg, data: any, styleId: string, cloudTypes: CloudTypes): (number, number)
	local s = styleDef(cfg, styleId)
	if not s then
		return 0, 1
	end
	local u = s.unlock
	local owned = type(data.kingdom) == "table" and data.kingdom.owned or {}
	if u.kind == "default" then
		return 1, 1
	elseif u.kind == "sunbeams" then
		return if owned[s.id] == true then 1 else 0, 1
	elseif u.kind == "book" then
		return math.min(bookEntries(data), u.n), u.n
	elseif u.kind == "worldCatches" then
		return math.min(worldCatches(data, u.world, cloudTypes), u.n), u.n
	elseif u.kind == "obby" then
		return if type(data.plaza) == "table" and data.plaza.obby == true then 1 else 0, 1
	elseif u.kind == "eggs" then
		return math.min(eggCount(data), u.n), u.n
	elseif u.kind == "level" then
		local level = type(data.island) == "table" and data.island.level or 1
		return math.min(level, u.n), u.n
	end
	return 0, 1
end

-- Does the save have this style (default, bought, or earned by play)?
function Kingdom.has(cfg: Cfg, data: any, styleId: any, cloudTypes: CloudTypes): boolean
	if not styleDef(cfg, styleId) then
		return false
	end
	local have, need = Kingdom.progress(cfg, data, styleId, cloudTypes)
	return have >= need
end

-- Every style the save has, as a set.
function Kingdom.had(cfg: Cfg, data: any, cloudTypes: CloudTypes): { [string]: boolean }
	local out = {}
	for _, s in cfg.Styles do
		if Kingdom.has(cfg, data, s.id, cloudTypes) then
			out[s.id] = true
		end
	end
	return out
end

-- The style a piece wears: the chosen one while the save still has it, else the default.
function Kingdom.styleOf(cfg: Cfg, data: any, pieceId: string, cloudTypes: CloudTypes): string
	local chosen = type(data.kingdom) == "table" and data.kingdom.styles[pieceId] or nil
	if chosen and Kingdom.has(cfg, data, chosen, cloudTypes) then
		return chosen
	end
	return cfg.DefaultStyle
end

-- The [r, g, b] a piece's `part` ("wall" | "roof" | "trim") is drawn in:
-- the castle colour when one is picked, else its style's own.
function Kingdom.colourOf(
	cfg: Cfg,
	data: any,
	pieceId: string,
	part: string,
	cloudTypes: CloudTypes
): { number }
	local pick = type(data.kingdom) == "table" and data.kingdom.colours[part] or 0
	local c = cfg.Colours[pick]
	if c then
		return c.rgb
	end
	local s = styleDef(cfg, Kingdom.styleOf(cfg, data, pieceId, cloudTypes))
	return s[part]
end

-- Puts `styleId` on `pieceId`. The piece must be built and the style had.
function Kingdom.setStyle(
	cfg: Cfg,
	data: any,
	pieceId: any,
	styleId: any,
	cloudTypes: CloudTypes
): (boolean, string?)
	local piece = Kingdom.piece(cfg, pieceId)
	if not piece then
		return false, "bad_piece"
	end
	if piece.level > data.island.level then
		return false, "locked"
	end
	if not styleDef(cfg, styleId) then
		return false, "bad_style"
	end
	if not Kingdom.has(cfg, data, styleId, cloudTypes) then
		return false, "not_owned"
	end
	data.kingdom.styles[piece.id] = if styleId == cfg.DefaultStyle then nil else styleId
	return true, nil
end

-- Puts `styleId` on every built piece at once.
function Kingdom.setAll(cfg: Cfg, data: any, styleId: any, cloudTypes: CloudTypes): (boolean, string?)
	if not styleDef(cfg, styleId) then
		return false, "bad_style"
	end
	if not Kingdom.has(cfg, data, styleId, cloudTypes) then
		return false, "not_owned"
	end
	for _, p in Kingdom.pieces(cfg, data.island.level) do
		data.kingdom.styles[p.id] = if styleId == cfg.DefaultStyle then nil else styleId
	end
	return true, nil
end

-- Buys a Sunbeam style.
function Kingdom.buy(cfg: Cfg, data: any, styleId: any): (boolean, string?)
	local s = styleDef(cfg, styleId)
	if not s or s.unlock.kind ~= "sunbeams" then
		return false, "bad_style"
	end
	if data.kingdom.owned[s.id] then
		return false, "owned"
	end
	local price = s.unlock.price :: number
	if data.currency < price then
		return false, "sunbeams"
	end
	data.currency -= price
	data.kingdom.owned[s.id] = true
	return true, nil
end

-- Picks a castle colour for `part`; 0 goes back to the style's own.
function Kingdom.setColour(cfg: Cfg, data: any, part: any, index: any): (boolean, string?)
	if not table.find(cfg.ColourParts, part) then
		return false, "bad_part"
	end
	if type(index) ~= "number" or index ~= math.floor(index) or index < 0 or index > #cfg.Colours then
		return false, "bad_colour"
	end
	data.kingdom.colours[part] = index
	return true, nil
end

-- Island Score points from styles had past the default.
function Kingdom.points(cfg: Cfg, data: any, cloudTypes: CloudTypes): number
	local n = 0
	for id in Kingdom.had(cfg, data, cloudTypes) do
		if id ~= cfg.DefaultStyle then
			n += 1
		end
	end
	return n * cfg.StylePoints
end

-- A clean `kingdom` record from whatever was stored: known pieces and styles
-- only, bought styles only if they are Sunbeam styles, colours in range.
function Kingdom.clean(raw: any, cfg: Cfg): State
	local out = Kingdom.template()
	if type(raw) ~= "table" then
		return out
	end
	if type(raw.styles) == "table" then
		for pieceId, styleId in raw.styles do
			if Kingdom.piece(cfg, pieceId) and styleDef(cfg, styleId) and styleId ~= cfg.DefaultStyle then
				out.styles[pieceId] = styleId
			end
		end
	end
	if type(raw.owned) == "table" then
		for styleId, v in raw.owned do
			local s = styleDef(cfg, styleId)
			if v == true and s and s.unlock.kind == "sunbeams" then
				out.owned[s.id] = true
			end
		end
	end
	if type(raw.colours) == "table" then
		for _, part in cfg.ColourParts do
			local i = raw.colours[part]
			if type(i) == "number" and i == math.floor(i) and i >= 0 and i <= #cfg.Colours then
				out.colours[part] = i
			end
		end
	end
	return out
end

-- What the Kingdom screen needs: chosen styles and colours, styles had, and
-- progress toward every style.
function Kingdom.view(cfg: Cfg, data: any, cloudTypes: CloudTypes): { [string]: any }
	local progress = {}
	for _, s in cfg.Styles do
		local have, need = Kingdom.progress(cfg, data, s.id, cloudTypes)
		progress[s.id] = { have = have, need = need }
	end
	local styles = {}
	for _, p in cfg.Pieces do
		styles[p.id] = Kingdom.styleOf(cfg, data, p.id, cloudTypes)
	end
	return {
		styles = styles,
		colours = table.clone(data.kingdom.colours),
		had = Kingdom.had(cfg, data, cloudTypes),
		progress = progress,
	}
end

return Kingdom

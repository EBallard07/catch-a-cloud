--!strict
-- The Castle tab of My Island (D46 to D51): pick a style for each castle piece,
-- buy Sunbeam styles, and pick the wall, roof and trim colours.
-- Display only: it sends intent to KingdomAct and redraws from the next view;
-- the server decides everything. IslandUI owns the panel and calls build/draw.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))
local KingdomConfig = require(Shared.Config:WaitForChild("KingdomConfig"))

local KingdomUI = {}

local C = UiKit.Colors
local cfg = KingdomConfig :: any
local GREY = Color3.fromRGB(190, 188, 200)
local MUTED = Color3.fromRGB(120, 110, 150)

export type Ctx = {
	ask: (string, ...any) -> any,
	label: (Instance, string, number, number) -> TextLabel,
	commas: (number) -> string,
	toast: (string, Color3?, number?) -> (),
}

local ctx: Ctx
local view: any = nil
local selected: string = cfg.Pieces[1].id
local pieceButtons: { [string]: TextButton } = {}
local scroll: ScrollingFrame
local content: Frame

KingdomUI.REASON_TEXT = {
	locked = "Build that piece by growing your island!",
	not_owned = "You don't have that style yet.",
	owned = "You already own that style!",
	bad_style = "That style isn't available.",
	bad_piece = "That piece isn't on your castle.",
	bad_part = "That part can't be coloured.",
	bad_colour = "That colour isn't available.",
}

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function styleById(id: string): any
	for _, s in cfg.Styles do
		if s.id == id then
			return s
		end
	end
	return nil
end

local function swatch(parent: Instance, color: Color3, size: UDim2, order: number): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = color
	f.Size = size
	f.LayoutOrder = order
	f.BorderSizePixel = 0
	f.Parent = parent
	UiKit.corner(f, UDim.new(0, 6))
	return f
end

local function textLabel(parent: Instance, text: string, pos: UDim2, size: UDim2, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = parent
	UiKit.styleText(l, color)
	return l
end

local function rowFrame(order: number, height: number): Frame
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -12, 0, height)
	row.BackgroundColor3 = C.White
	row.BackgroundTransparency = 0.2
	row.Parent = content
	UiKit.corner(row, UDim.new(0, 14))
	return row
end

local function actionButton(row: Frame, text: string, width: number, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, -6, 0.5, 0)
	b.Size = UDim2.fromOffset(width, 44)
	b.TextSize = 18
	b.Text = text
	b.Parent = row
	UiKit.skinButton(b, color)
	return b
end

local function builtPiece(piece: any): boolean
	return view.island.level >= piece.level
end

local function drawStyleRow(style: any, order: number, current: string?)
	local row = rowFrame(order, 60)
	local sw = Instance.new("Frame")
	sw.BackgroundTransparency = 1
	sw.Position = UDim2.fromOffset(6, 12)
	sw.Size = UDim2.fromOffset(60, 36)
	sw.Parent = row
	local h = Instance.new("UIListLayout")
	h.FillDirection = Enum.FillDirection.Horizontal
	h.Padding = UDim.new(0, 3)
	h.SortOrder = Enum.SortOrder.LayoutOrder
	h.Parent = sw
	swatch(sw, rgb(style.wall), UDim2.fromOffset(18, 36), 1)
	swatch(sw, rgb(style.roof), UDim2.fromOffset(18, 36), 2)
	swatch(sw, rgb(style.trim), UDim2.fromOffset(18, 36), 3)

	local kingdom = view.kingdom
	local had = kingdom.had[style.id] == true
	local sub = style.text
	if not had and style.unlock.kind ~= "sunbeams" then
		local p = kingdom.progress[style.id]
		if p then
			sub = string.format("%s (%s/%s)", style.text, ctx.commas(p.have), ctx.commas(p.need))
		end
	end
	textLabel(row, style.name, UDim2.fromOffset(74, 6), UDim2.new(1, -230, 0, 26), C.Ink)
	textLabel(
		row,
		if had then style.text else sub,
		UDim2.fromOffset(74, 34),
		UDim2.new(1, -230, 0, 18),
		MUTED
	)

	if current == style.id then
		local b = actionButton(row, "Using", 130, C.Mint)
		b.Active = false
	elseif had then
		local b = actionButton(row, "Use", 130, C.Sky)
		b.Activated:Connect(function()
			if ctx.ask("KingdomAct", "style", selected, style.id) then
				ctx.toast(string.format("%s now uses %s!", KingdomUI.pieceName(selected), style.name), C.Mint)
			end
		end)
	elseif style.unlock.kind == "sunbeams" then
		local price = style.unlock.price or 0
		local b =
			actionButton(row, string.format("Buy %s %s", ctx.commas(price), UiKit.Icons.Sunbeams), 130, C.Sun)
		UiKit.tintButton(b, if (view.currency or 0) >= price then C.Sun else GREY)
		b.Activated:Connect(function()
			if ctx.ask("KingdomAct", "buy", style.id) then
				ctx.toast(string.format("You bought %s! Now tap Use.", style.name), C.Sun)
			end
		end)
	else
		local b = actionButton(row, "Earn it", 130, GREY)
		b.Active = false
	end
end

function KingdomUI.pieceName(id: string): string
	for _, p in cfg.Pieces do
		if p.id == id then
			return p.name
		end
	end
	return id
end

local function drawColours(order: number)
	local colours = view.kingdom.colours
	for i, part in cfg.ColourParts do
		local index = colours[part] or 0
		local row = rowFrame(order + i, 52)
		local entry = cfg.Colours[index]
		local shown = if entry
			then rgb(entry.rgb)
			else rgb(styleById(view.kingdom.styles[selected] or cfg.DefaultStyle)[part])
		swatch(row, shown, UDim2.fromOffset(36, 36), 1).Position = UDim2.fromOffset(8, 8)
		local title = part:sub(1, 1):upper() .. part:sub(2)
		textLabel(row, title, UDim2.fromOffset(52, 6), UDim2.new(1, -230, 0, 22), C.Ink)
		textLabel(
			row,
			if entry then entry.name else "Style colour",
			UDim2.fromOffset(52, 28),
			UDim2.new(1, -230, 0, 18),
			MUTED
		)
		local b = actionButton(row, "Change", 130, C.Lilac)
		b.Activated:Connect(function()
			local nextIndex = (index + 1) % (#cfg.Colours + 1)
			ctx.ask("KingdomAct", "colour", part, nextIndex)
		end)
	end
end

local function drawPieces()
	for _, piece in cfg.Pieces do
		local b = pieceButtons[piece.id]
		local built = builtPiece(piece)
		b.Text = if built then piece.name else string.format("%s\nLv %d", piece.name, piece.level)
		UiKit.tintButton(b, if not built then GREY elseif piece.id == selected then C.Sun else C.Sky)
	end
end

function KingdomUI.draw(newView: any)
	view = newView
	if not scroll or type(view.kingdom) ~= "table" or type(view.island) ~= "table" then
		return
	end
	drawPieces()
	for _, child in content:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local kingdom = view.kingdom
	local styles = {}
	for _, s in cfg.Styles do
		table.insert(styles, s)
	end
	table.sort(styles, function(a, b)
		return a.order < b.order
	end)
	local current = kingdom.styles[selected]
	for i, style in styles do
		drawStyleRow(style, i, current)
	end
	local order = #styles + 1
	local currentStyle = current and styleById(current)
	local whole = rowFrame(order, 52)
	local wb = Instance.new("TextButton")
	wb.AnchorPoint = Vector2.new(0.5, 0.5)
	wb.Position = UDim2.fromScale(0.5, 0.5)
	wb.Size = UDim2.new(1, -8, 0, 44)
	wb.TextSize = 18
	wb.Text = if currentStyle
		then string.format("Use %s on whole castle", currentStyle.name)
		else "Use on whole castle"
	wb.Parent = whole
	UiKit.skinButton(wb, if currentStyle and kingdom.had[currentStyle.id] then C.Mint else GREY)
	wb.Activated:Connect(function()
		if currentStyle and ctx.ask("KingdomAct", "all", currentStyle.id) then
			ctx.toast(string.format("Your whole castle is now %s!", currentStyle.name), C.Mint)
		end
	end)
	drawColours(order)
end

function KingdomUI.build(parent: Instance, context: Ctx, layoutOrder: number): Frame
	ctx = context
	local page = Instance.new("Frame")
	page.Name = "CastlePage"
	page.BackgroundTransparency = 1
	page.Size = UDim2.new(1, 0, 0, 200)
	page.LayoutOrder = layoutOrder
	page.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = page

	-- the piece row: one button for every piece, greyed until built
	local pieces = Instance.new("ScrollingFrame")
	pieces.Name = "Pieces"
	pieces.LayoutOrder = 1
	pieces.Size = UDim2.new(1, 0, 0, 50)
	pieces.BackgroundTransparency = 1
	pieces.BorderSizePixel = 0
	pieces.ScrollBarThickness = 4
	pieces.ScrollBarImageColor3 = C.Lilac
	pieces.ScrollingDirection = Enum.ScrollingDirection.X
	pieces.AutomaticCanvasSize = Enum.AutomaticSize.X
	pieces.CanvasSize = UDim2.new()
	pieces.Parent = page
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.Padding = UDim.new(0, 6)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Parent = pieces
	for i, piece in cfg.Pieces do
		local b = Instance.new("TextButton")
		b.Name = piece.id
		b.LayoutOrder = i
		b.Size = UDim2.fromOffset(150, 44)
		b.TextSize = 15
		b.Text = piece.name
		b.Parent = pieces
		UiKit.skinButton(b, C.Sky)
		b.Activated:Connect(function()
			if not view then
				return
			end
			if not builtPiece(piece) then
				ctx.toast(KingdomUI.REASON_TEXT.locked)
				return
			end
			selected = piece.id
			KingdomUI.draw(view)
		end)
		pieceButtons[piece.id] = b
	end

	scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Styles"
	scroll.LayoutOrder = 2
	scroll.Size = UDim2.new(1, 0, 1, -56)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = C.Lilac
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.Parent = page
	content = Instance.new("Frame")
	content.BackgroundTransparency = 1
	content.Size = UDim2.fromScale(1, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.Parent = scroll
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = content
	return page
end

-- IslandFeed "style": a style was earned by play.
function KingdomUI.onFeed(styleId: any)
	local style = styleById(tostring(styleId))
	if style and ctx then
		ctx.toast(string.format("New castle style: %s!", style.name), C.Sun, 4)
	end
end

return KingdomUI

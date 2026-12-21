--!strict
-- The game's goal (D27 S5, PLAN.md section 22): grow the best sky island.
-- Growing a level costs Sunbeams and fluff and needs catches (Island.luau);
-- each level builds more land outward from the home island (IslandBuilder)
-- and opens more decor slots (S5c: bought in the shop, placed in glowing
-- slots). Caught clouds float round the island. The island sign and the
-- leaderboard show the Island Score.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Island = require(Shared:WaitForChild("Island"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local BuildingConfig = require(Shared.Config:WaitForChild("BuildingConfig"))
local DecorConfig = require(Shared.Config:WaitForChild("DecorConfig"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))
local KingdomConfig = require(Shared.Config:WaitForChild("KingdomConfig"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local Kingdom = require(Shared:WaitForChild("Kingdom"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local IntroService = require(script.Parent:WaitForChild("IntroService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local IslandBuilder = require(script.Parent.Parent:WaitForChild("IslandBuilder"))
local IslandPaint = require(script.Parent.Parent:WaitForChild("IslandPaint"))
local KingdomBuilder = require(script.Parent.Parent:WaitForChild("KingdomBuilder"))

local IslandService = {}

local limiter = RateLimiter.new(2, 4)
local cfg = IslandConfig :: any
local decor = DecorConfig :: any

type Result = { ok: boolean, reason: string?, level: number? }

-- the floating clouds last built per player, so they only rebuild when the list changes
local cloudKeys: { [Player]: string } = {}

-- Redraws the player's island sign: their name, level and Island Score.
function IslandService.refreshSign(player: Player)
	local home = WorldService.getHome(player)
	local data = DataService.read(player)
	if home and home.sign and data then
		-- D37: a Sky Palace island wears its title on the sign
		local title = if Island.has(cfg, data.island.level, "SkyPalace")
			then (BuildingConfig :: any).SkyPalace.title .. " "
			else ""
		-- W5: a closed-alpha tester's sign says so
		if data.alpha == true then
			title = "⭐ Alpha " .. title
		end
		home.sign.Text = string.format(
			"%s%s's island\nLevel %d · %d points",
			title,
			player.DisplayName,
			data.island.level,
			Island.score(data, cfg, decor, DataSchema.kingdomPoints(data))
		)
	end
	if data then
		local score = Island.score(data, cfg, decor, DataSchema.kingdomPoints(data))
		player:SetAttribute("IslandLevel", data.island.level)
		player:SetAttribute("IslandScore", score)
		-- the leaderboard's first column is the Island Score (D27 S5c)
		local stats = player:FindFirstChild("leaderstats")
		local value = stats and stats:FindFirstChild("Island")
		if value and value:IsA("IntValue") then
			value.Value = score
		end
	end
end

-- Rebuilds the decor slots on the player's island from their save.
function IslandService.buildDecor(player: Player)
	local home = WorldService.getHome(player)
	local data = DataService.read(player)
	if home and data then
		IslandBuilder.buildDecor(home.model, home.center, home.front, data.island, player.UserId)
	end
end

-- Rebuilds the clouds floating round the island when the player's most caught
-- clouds change (or always, with `force`).
function IslandService.buildClouds(player: Player, force: boolean?)
	local home = WorldService.getHome(player)
	local data = DataService.read(player)
	if not home or not data then
		return
	end
	local clouds = Island.floatingClouds(data, cfg.FloatingClouds)
	local parts = {}
	for _, c in clouds do
		table.insert(parts, c.cloudType .. ":" .. c.variant)
	end
	local key = data.island.level .. "|" .. table.concat(parts, ",")
	if not force and cloudKeys[player] == key then
		return
	end
	cloudKeys[player] = key
	IslandBuilder.buildClouds(home.model, home.center, home.front, clouds, data.island.level, home.index)
end

-- Rebuilds the grown land on the player's home island from their save.
-- D7 island theme: the owner's home island in their theme's colours (or its own)
function IslandService.paint(player: Player)
	local home = WorldService.getHome(player)
	if home then
		local theme = player:GetAttribute("IslandTheme")
		IslandPaint.apply(home.model, if type(theme) == "string" then theme else nil)
	end
end

-- D46 to D51: rebuilds the Cloud Kingdom on the player's island, each piece
-- in its chosen style and the castle colours.
function IslandService.buildKingdom(player: Player)
	local home = WorldService.getHome(player)
	local data = DataService.read(player)
	if not home or not data then
		return
	end
	local kc = KingdomConfig :: any
	local types = CloudTypes :: any
	KingdomBuilder.build(home.model, home.center, home.front, data.island.level, function(pieceId: string)
		local style = Kingdom.style(kc, Kingdom.styleOf(kc, data, pieceId, types))
		return {
			wall = Kingdom.colourOf(kc, data, pieceId, "wall", types),
			roof = Kingdom.colourOf(kc, data, pieceId, "roof", types),
			trim = Kingdom.colourOf(kc, data, pieceId, "trim", types),
			roofShape = style.roofShape,
		}
	end)
end

function IslandService.build(player: Player)
	local home = WorldService.getHome(player)
	local data = DataService.read(player)
	if not home or not data then
		return
	end
	IslandBuilder.build(home.model, home.center, home.front, data.island.level, home.index)
	IslandService.paint(player)
	IslandService.buildKingdom(player)
	IslandService.buildDecor(player)
	IslandService.buildClouds(player, true)
	IslandService.refreshSign(player)
end

-- The Island Score board on the shared island, beside the spawn (D27 S5c):
-- the best islands in this server, so a player sees where they stand and
-- whose island to visit.
local BOARD_AT = Vector3.new(16, 52, 26) -- on the hub top, clear of its decor
local BOARD_FACES = Vector3.new(0, 52, 30) -- the spawn
local BOARD_ROWS = 8
local boardRows: { TextLabel } = {}

local function makeBoard()
	local world = Workspace:FindFirstChild("World")
	local shared = world and world:FindFirstChild("Shared")
	if not shared or shared:FindFirstChild("IslandBoard") then
		return
	end
	local model = Instance.new("Model")
	model.Name = "IslandBoard"
	local look = CFrame.lookAt(BOARD_AT, Vector3.new(BOARD_FACES.X, BOARD_AT.Y, BOARD_FACES.Z))
	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.CFrame = look * offset
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	piece("PostL", Vector3.new(0.6, 6, 0.6), CFrame.new(-4.6, 3, 0.3), Color3.fromRGB(196, 150, 104))
	piece("PostR", Vector3.new(0.6, 6, 0.6), CFrame.new(4.6, 3, 0.3), Color3.fromRGB(196, 150, 104))
	local face =
		piece("Board", Vector3.new(10, 7.5, 0.4), CFrame.new(0, 7.2, 0), Color3.fromRGB(255, 248, 232))
	piece("Roof", Vector3.new(11, 0.6, 1.2), CFrame.new(0, 11.2, 0), Color3.fromRGB(255, 150, 200))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = face
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Padding = UDim.new(0, 4)
	list.Parent = gui
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 12)
	pad.Parent = gui
	local function row(order: number, height: number, color: Color3): TextLabel
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.new(0.92, 0, 0, height)
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.TextColor3 = color
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.LayoutOrder = order
		l.Text = ""
		l.Parent = gui
		return l
	end
	local title = row(0, 46, Color3.fromRGB(255, 140, 60))
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.Text = "Best Sky Islands"
	for i = 1, BOARD_ROWS do
		boardRows[i] = row(i, 28, Color3.fromRGB(70, 60, 100))
	end
	model.PrimaryPart = face
	model.Parent = shared
end

local function updateBoard()
	if #boardRows == 0 then
		return
	end
	local ranked = {}
	for _, player in Players:GetPlayers() do
		local score = player:GetAttribute("IslandScore")
		if type(score) == "number" then
			table.insert(
				ranked,
				{ player = player, score = score, level = player:GetAttribute("IslandLevel") or 1 }
			)
		end
	end
	table.sort(ranked, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.player.UserId < b.player.UserId
	end)
	for i, label in boardRows do
		local r = ranked[i]
		label.Text = if r
			then string.format("%d. %s  ·  Lv %d  ·  %d", i, r.player.DisplayName, r.level, r.score)
			else ""
	end
end

local function onGrowIsland(player: Player): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local grown, why = false, nil
	local written = DataService.update(player, function(data)
		grown, why = Island.levelUp(data, cfg)
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if not grown then
		return { ok = false, reason = why }
	end
	local data = DataService.read(player)
	local level = if data then data.island.level else nil
	local paid = level and cfg.Levels[level]
	if data and paid then
		local sku = "IslandLevel_" .. tostring(level)
		Telemetry.economy(player, "Sink", "Sunbeams", paid.sunbeams, data.currency, "Gameplay", sku)
		Telemetry.economy(player, "Sink", "Fluff", paid.fluff, data.fluff, "Gameplay", sku)
	end
	IslandService.build(player)
	IntroService.record(player, "island", 1) -- the guided opening ends here (D27 S5)
	Telemetry.event(player, "IslandLevel_" .. tostring(level))
	return { ok = true, level = level }
end

local function onBuyDecor(player: Player, itemId: any): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local bought, why = false, nil
	local written = DataService.update(player, function(data)
		bought, why = Island.buy(data, itemId, decor)
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if not bought then
		return { ok = false, reason = why }
	end
	local data = DataService.read(player)
	local item = decor.Items[itemId]
	if data and item then
		Telemetry.economy(player, "Sink", "Sunbeams", item.price, data.currency, "Shop", "Decor_" .. item.id)
	end
	return { ok = true }
end

-- Puts an owned item in a slot (or clears the slot when `itemId` is nil).
local function onPlaceDecor(player: Player, slot: any, itemId: any): Result
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local placed, why = false, nil
	local written = DataService.update(player, function(data)
		placed, why = Island.place(data, slot, itemId, cfg, decor)
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if not placed then
		return { ok = false, reason = why }
	end
	IslandService.buildDecor(player)
	IslandService.refreshSign(player)
	return { ok = true }
end

function IslandService.start()
	local grow = Remotes.get("GrowIsland") :: RemoteFunction
	grow.OnServerInvoke = onGrowIsland
	local buy = Remotes.get("BuyDecor") :: RemoteFunction
	buy.OnServerInvoke = onBuyDecor
	local place = Remotes.get("PlaceDecor") :: RemoteFunction
	place.OnServerInvoke = onPlaceDecor
	DataService.onLoaded(function(player)
		IslandService.build(player)
	end)
	WorldService.onHomeAssigned(function(player)
		IslandService.build(player)
	end)
	-- the theme is set by ShopService (on load and on Use); repaint when it changes
	local function watchTheme(player: Player)
		player:GetAttributeChangedSignal("IslandTheme"):Connect(function()
			IslandService.paint(player)
		end)
	end
	Players.PlayerAdded:Connect(watchTheme)
	for _, player in Players:GetPlayers() do
		watchTheme(player)
		IslandService.build(player)
	end
	makeBoard()
	updateBoard()
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
		cloudKeys[player] = nil
	end)
	-- the score also moves with Cloud Book entries and hearts, so the signs refresh now and then
	while true do
		task.wait(10)
		for _, player in Players:GetPlayers() do
			IslandService.refreshSign(player)
			IslandService.buildClouds(player) -- new catches join the floating clouds
		end
		updateBoard()
	end
end

return IslandService

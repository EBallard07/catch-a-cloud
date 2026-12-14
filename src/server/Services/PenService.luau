--!strict
-- Cloud pens (D31 S2, PLAN.md section 26): the island's income. A cloud in a
-- pen earns Sunbeams every second (Pens.luau works it out from the time, so
-- nothing ticks). The pens stand where the garden plots were (Plot_1 to
-- Plot_6 on each home island). The server draws every pen so visitors see
-- them; the owner's client adds the prompts and the live counters.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pens = require(Shared:WaitForChild("Pens"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local Economy = require(Shared:WaitForChild("Economy"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tow = require(Shared:WaitForChild("Tow"))
local Transfer = require(Shared:WaitForChild("Transfer"))
local Island = require(Shared:WaitForChild("Island"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))
local EconomyConfig = require(Shared.Config:WaitForChild("EconomyConfig"))
local PenConfig = require(Shared.Config:WaitForChild("PenConfig"))
local RarityConfig = require(Shared.Config:WaitForChild("RarityConfig"))
local SizeConfig = require(Shared.Config:WaitForChild("SizeConfig"))
local Sizes = require(Shared:WaitForChild("Sizes"))
local UpgradeConfig = require(Shared.Config:WaitForChild("UpgradeConfig"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))

local BoostService = require(script.Parent:WaitForChild("BoostService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))
local IntroService = require(script.Parent:WaitForChild("IntroService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local Assets = require(script.Parent.Parent:WaitForChild("Assets")) :: any
local Loaned = require(script.Parent.Parent:WaitForChild("Loaned"))

local PenService = {}

local limiter = RateLimiter.new(4, 8)
local ctx = DataSchema.penCtx()

-- D7: each player's pens earn with their Fast Pens and 2x Sunbeams boost. The
-- boost in use is kept here, so a change first settles every pen at the old
-- rate (see settleBoost) and only then earns at the new one.
local boostOf: { [Player]: number } = {}
local polishOf: { [Player]: number } = {} -- D53 Pen Polish, cached from the save
-- D7 Extra Pen: pens the pass opens for each player (read from BoostService)
local extraOf: { [Player]: number } = {}
-- D53 Pen Polish: the income multiplier a save's polish level gives.
local function polishFrom(data: any): number
	return Economy.upgradeEffect(UpgradeConfig.polish, data and data.upgrades.polish, 1)
end

local function ctxFor(player: Player?): any
	local boost = if player then boostOf[player] else nil
	local extra = if player then extraOf[player] else nil
	local polish = if player then polishOf[player] else nil
	if player and polish == nil then
		local data = DataService.read(player)
		if data then
			polish = polishFrom(data)
			polishOf[player] = polish
		end
	end
	if (not boost or boost == 1) and not extra and (not polish or polish == 1) then
		return ctx
	end
	local c = table.clone(ctx :: any)
	c.boost = boost
	c.extra = extra
	c.polish = polish
	return c
end

type Result = { ok: boolean, reason: string?, paid: number? }

-- pens whose cloud is out on loan (D31 S5): by player, then slot. In memory
-- only: a paused pen earns nothing until the cloud floats home.
type Pause = { by: string, backAt: number }
local paused: { [Player]: { [string]: Pause } } = {}
-- what each player's visitor pen holds right now (a borrowed cloud)
type Visit = { entry: any, from: string, start: number, ends: number, rate: number }
local visitors: { [Player]: Visit } = {}

-- where the visitor pen and the lock button sit on every home island, from
-- its pivot: clear of the plots, the decor slots, the sign and the spawn pad
local VISITOR_SPOT = CFrame.new(-6, 0.25, -3)
local LOCK_SPOT = CFrame.new(10.5, 0.25, -1.5)

local CLOUD_SIZE = 4.5 -- studs across for the cloud over a pen
local CLOUD_HEIGHT = 5.5 -- studs above the pad

local function now(): number
	return os.time()
end

local function part(props: { [string]: any }, parent: Instance): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

-- A stand-in cloud: three soft balls (Codex art replaces it when a template exists).
local function standInCloud(colour: Color3): Model
	local m = Instance.new("Model")
	m.Name = "PenCloud"
	local core = part({
		Name = "Puff",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 3,
		Color = colour,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	}, m)
	m.PrimaryPart = core
	for _, side in { -1, 1 } do
		part({
			Name = "Puff",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 2.2,
			CFrame = CFrame.new(side * 1.6, -0.35, 0),
			Color = colour,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}, m)
	end
	return m
end

-- The cloud model for a save entry, `size` studs across (Codex art or a
-- stand-in). Anchored; TowService unanchors and welds it to tow it.
function PenService.cloudModel(entry: any, size: number?): Model
	-- D52: bigger clouds sit a little bigger in pens and on tow ropes
	local want = (size or CLOUD_SIZE) * Sizes.def(SizeConfig :: any, entry.size).penScale
	local def = (CloudTypes :: any)[entry.type]
	local model = Assets.clone("Clouds/" .. entry.type) :: Model?
	if model then
		model.Name = "PenCloud"
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		local _, size = model:GetBoundingBox()
		local widest = math.max(size.X, size.Y, size.Z)
		if widest > 0 then
			model:ScaleTo(model:GetScale() * want / widest)
		end
		return model
	end
	local variant = entry.variant and (VariantConfig :: any).Variants[entry.variant]
	local m =
		standInCloud((variant and variant.color) or (def and def.color) or Color3.fromRGB(250, 250, 255))
	m:ScaleTo(want / CLOUD_SIZE)
	return m
end

-- Draws pen `slot` from the save: the pad, its glow, the cloud. A home pen
-- (a number) stands on `home`'s plot; a D39 ranch pen ("<WorldId>:<n>")
-- stands at `ranchTop` in its world's Cloud Ranch.
local function drawPen(
	home: any,
	folder: Folder,
	slot: any,
	data: any,
	open: number,
	ownerId: number,
	away: Pause?,
	ranchTop: CFrame?
)
	local ranchWorld = Pens.ranchOf(PenConfig :: any, slot)
	local top: CFrame
	if ranchWorld and ranchTop then
		top = ranchTop
	else
		local plot = home.plots[slot]
		if not plot then
			return
		end
		top = plot.CFrame * CFrame.new(0, plot.Size.Y / 2, 0)
	end
	local key = tostring(slot)
	local old = folder:FindFirstChild("Pen_" .. key)
	if old then
		old:Destroy()
	end
	local pen = Instance.new("Model")
	pen.Name = "Pen_" .. key
	local state = data.pens[key]
	local entry = state and data.clouds[state.uid]
	local tier = entry and Rarity.of(RarityConfig :: any, entry.tier)
	local tierColour: Color3 = (tier and (RarityConfig :: any).Tiers[tier].color)
		or Color3.fromRGB(235, 240, 250)
	local isOpen = if ranchWorld
		then type(data.worlds) == "table" and data.worlds[ranchWorld] == true
		else slot <= open
	local ownerCtx = ctxFor(Players:GetPlayerByUserId(ownerId))

	local pad = part({
		Name = "Pad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 5.4, 5.4),
		CFrame = top * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = if isOpen then Color3.fromRGB(255, 248, 225) else Color3.fromRGB(170, 170, 185),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanTouch = true,
		Transparency = if isOpen then 0 else 0.4,
	}, pen)
	part({
		Name = "Ring",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 5.9, 5.9),
		CFrame = top * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = tierColour,
		Material = if entry then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, pen)
	pen.PrimaryPart = pad

	pad:SetAttribute("Slot", slot)
	pad:SetAttribute("Owner", ownerId)
	pad:SetAttribute("Open", isOpen)
	if ranchWorld then
		pad:SetAttribute("Ranch", ranchWorld)
		if not isOpen then
			pad:SetAttribute("OpensWith", "Open this world")
		end
	elseif not isOpen then
		-- which island level opens it (counting the owner's Extra Pen pass)
		local extra = ownerCtx.extra or 0
		for level, n in PenConfig.PensByLevel do
			if n + extra >= slot then
				pad:SetAttribute("OpensAt", level)
				break
			end
		end
		if pad:GetAttribute("OpensAt") == nil then
			pad:SetAttribute("OpensWith", "Extra Pen") -- no level opens it
		end
	end
	if entry and state and away then
		-- borrowed (D31 S5): the pad says by whom and when it's back
		pad:SetAttribute("Borrowed", away.by)
		pad:SetAttribute("BackAt", away.backAt)
		pad:SetAttribute("Pending", state.pending)
	elseif entry and state then
		local level = data.island.level
		local rate = Pens.penRate(ownerCtx, entry, key, level)
		pad:SetAttribute("Rate", rate)
		pad:SetAttribute("Pending", state.pending)
		pad:SetAttribute("Since", state.since)
		pad:SetAttribute("Hold", rate * Pens.holdSeconds(PenConfig, level))
		pad:SetAttribute("Stack", Transfer.stackKey(entry))
		local cloud = PenService.cloudModel(entry)
		cloud:PivotTo(top * CFrame.new(0, CLOUD_HEIGHT, 0))
		local glow = Instance.new("Highlight")
		glow.FillTransparency = 1
		glow.OutlineColor = tierColour
		glow.OutlineTransparency = if Rarity.rank(RarityConfig :: any, tier) >= 3 then 0 else 1
		glow.Parent = cloud
		cloud.Parent = pen
	end
	pen.Parent = folder
end

-- The visitor pen (D31 S5): where a borrowed cloud earns for its borrower.
local function drawVisitor(home: any, folder: Folder, player: Player)
	local old = folder:FindFirstChild("Visitor")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Visitor"
	local top = home.model:GetPivot() * VISITOR_SPOT
	local visit = visitors[player]
	local pad = part({
		Name = "VisitorPad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 5, 5),
		CFrame = top * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 225, 240),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, model)
	part({
		Name = "Ring",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 5.5, 5.5),
		CFrame = top * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 140, 190),
		Material = if visit then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, model)
	model.PrimaryPart = pad
	pad:SetAttribute("Owner", player.UserId)
	if visit then
		pad:SetAttribute("From", visit.from)
		pad:SetAttribute("Start", visit.start)
		pad:SetAttribute("Ends", visit.ends)
		pad:SetAttribute("Rate", visit.rate)
		local cloud = PenService.cloudModel(visit.entry)
		cloud:PivotTo(top * CFrame.new(0, CLOUD_HEIGHT, 0))
		local glow = Instance.new("Highlight")
		glow.FillTransparency = 1
		glow.OutlineColor = Color3.fromRGB(255, 140, 190)
		glow.Parent = cloud
		cloud.Parent = model
	end
	model.Parent = folder
end

-- The pen lock button (D31 S5); its state is on the player's attributes.
local function drawLockButton(home: any, folder: Folder, player: Player)
	if folder:FindFirstChild("LockButton") then
		return
	end
	local base = home.model:GetPivot() * LOCK_SPOT
	local button = part({
		Name = "LockButton",
		Size = Vector3.new(2.6, 1.2, 2.6),
		CFrame = base * CFrame.new(0, 0.6, 0),
		Color = Color3.fromRGB(150, 200, 255),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = true,
		CanQuery = true,
		CanTouch = false,
	}, folder)
	button:SetAttribute("Owner", player.UserId)
end

-- Redraws every pen on the player's home island.
-- D39 Cloud Ranches: each Sky World's ranch folder, and where each player's
-- ranch pads stand (for range checks).
local ranchPads: { [Player]: { [string]: BasePart } } = {}
local ranchSites: { [string]: { centre: Vector3, out: Vector3, right: Vector3, folder: Folder } } = {}

local function ranchSite(worldId: string)
	local site = ranchSites[worldId]
	if site then
		return site
	end
	local sky = WorldService.getSkyWorld(worldId) :: any
	if not sky then
		return nil
	end
	local away = (sky.center - sky.spawn) * Vector3.new(1, 0, 1)
	local out = if away.Magnitude > 1e-3 then away.Unit else Vector3.xAxis
	local right = Vector3.new(-out.Z, 0, out.X)
	local r = (PenConfig :: any).Ranch
	local centre = Vector3.new(sky.center.X, sky.center.Y, sky.center.Z) + out * r.distance
	local folder = Instance.new("Folder")
	folder.Name = "CloudRanch"
	-- a stand-in wooden yard under all eight rows, with a sign
	local width = r.columnStep + r.penStep + 12
	local depth = (r.rows / 2) * r.rowStep + 6
	local yard = part({
		Name = "Yard",
		Size = Vector3.new(width, 0.4, depth),
		CFrame = CFrame.lookAt(centre + Vector3.new(0, 0.2, 0), centre + Vector3.new(0, 0.2, 0) + out),
		Color = Color3.fromRGB(214, 176, 128),
		Material = Enum.Material.WoodPlanks,
	}, folder)
	yard:SetAttribute("ThemeRole", "path")
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(220, 44)
	board.StudsOffset = Vector3.new(0, 9, 0)
	board.MaxDistance = 160
	board.Parent = yard
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 255, 255)
	text.TextStrokeTransparency = 0.2
	text.Text = "Cloud Ranch"
	text.Parent = board
	folder.Parent = sky.model
	site = { centre = centre + Vector3.new(0, 0.4, 0), out = out, right = right, folder = folder }
	ranchSites[worldId] = site
	return site
end

-- Where ranch pen `n` of home slot `row` stands in a world's ranch.
local function ranchSpot(site: any, row: number, n: number): CFrame
	local r = (PenConfig :: any).Ranch
	local column = (row - 1) % 2
	local line = math.floor((row - 1) / 2)
	local across = (column - 0.5) * r.columnStep + (n - 1.5) * r.penStep
	local forward = (line - (r.rows / 2 - 1) / 2) * r.rowStep
	local at = site.centre + site.right * across + site.out * forward
	return CFrame.lookAt(at, at - site.out)
end

local function buildRanch(player: Player, home: any, data: any)
	local r = (PenConfig :: any).Ranch
	local mine = {}
	ranchPads[player] = mine
	local row = math.clamp(home.index or 1, 1, r.rows)
	for _, world in r.worlds do
		local site = ranchSite(world)
		if site then
			local folderName = "Ranch_" .. player.UserId
			local folder = site.folder:FindFirstChild(folderName) :: Folder?
			if not folder then
				local f = Instance.new("Folder")
				f.Name = folderName
				f.Parent = site.folder
				folder = f
			end
			for n = 1, r.pens do
				local key = Pens.ranchKey(world, n)
				drawPen(home, folder :: Folder, key, data, 0, player.UserId, nil, ranchSpot(site, row, n))
				local model = (folder :: Folder):FindFirstChild("Pen_" .. key)
				local pad = model and model:FindFirstChild("Pad")
				if pad and pad:IsA("BasePart") then
					pad:SetAttribute("OwnerName", player.DisplayName)
					mine[key] = pad
				end
			end
		end
	end
end

local function clearRanch(player: Player)
	ranchPads[player] = nil
	for _, site in ranchSites do
		local folder = site.folder:FindFirstChild("Ranch_" .. player.UserId)
		if folder then
			folder:Destroy()
		end
	end
end

function PenService.build(player: Player)
	local home = WorldService.getHome(player) :: any
	local data = DataService.read(player)
	if not home or not data then
		return
	end
	local folder = home.model:FindFirstChild("Pens") :: Folder?
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "Pens"
		f.Parent = home.model
		folder = f
	end
	local open = Pens.open(ctxFor(player), data)
	local away = paused[player] or {}
	for slot = 1, PenConfig.MaxPens do
		-- a spot only the Extra Pen pass opens isn't drawn (no locked pass pen
		-- on every island) unless it's open or still holds a cloud
		local byLevel = slot <= PenConfig.PensByLevel[#PenConfig.PensByLevel]
		if byLevel or slot <= open or data.pens[tostring(slot)] then
			drawPen(home, folder :: Folder, slot, data, open, player.UserId, away[tostring(slot)])
		else
			local old = (folder :: Folder):FindFirstChild("Pen_" .. slot)
			if old then
				old:Destroy()
			end
		end
	end
	drawVisitor(home, folder :: Folder, player)
	drawLockButton(home, folder :: Folder, player)
	buildRanch(player, home, data)
end

-- Is the player standing by their own pen `slot`?
local function nearPen(player: Player, slot: any): boolean
	local home = WorldService.getHome(player) :: any
	local n = tonumber(slot)
	local plot: BasePart? = home and n and home.plots[n]
	if Pens.ranchOf(PenConfig :: any, slot) then
		plot = ranchPads[player] and ranchPads[player][slot]
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not plot or not root then
		return false
	end
	local flat = (root.Position - plot.Position) * Vector3.new(1, 0, 1)
	return flat.Magnitude <= PenConfig.CollectRange and math.abs(root.Position.Y - plot.Position.Y) < 12
end

-- Adds collected Sunbeams to the balance in the same update.
local function pay(data: any, amount: number): number
	if amount <= 0 then
		return 0
	end
	local balance = Economy.addToBalance(data.currency, amount, EconomyConfig.MaxBalance)
	if balance == nil then
		return 0
	end
	local paid = balance - data.currency -- what really fit: the balance clamps at the cap (Codex)
	if paid <= 0 then
		return 0 -- already at (or past) the cap: never lower a balance
	end
	data.currency = balance
	return paid
end

local function guard(player: Player, slot: any): string?
	if not DataService.isLoaded(player) then
		return "not_ready"
	end
	if not limiter:allow(player, os.clock()) then
		return "cooldown"
	end
	if not nearPen(player, slot) then
		return "too_far"
	end
	return nil
end

local function onCollect(player: Player, slot: any): Result
	local why = guard(player, slot)
	if why then
		return { ok = false, reason = why }
	end
	local paid = 0
	local written = DataService.update(player, function(data)
		-- a full balance keeps the Sunbeams in the pen rather than losing them
		local key = tostring(slot)
		local pen = data.pens[key]
		if not pen then
			return
		end
		local t = now() -- one clock read, so the pause and the collect agree (Codex)
		if paused[player] and paused[player][key] then
			pen.since = t -- away: it earns nothing until it's back
		end
		local amount = Pens.collect(ctxFor(player), data, slot, t)
		paid = pay(data, amount)
		pen.pending += amount - paid -- whatever didn't fit stays in the pen
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if paid > 0 then
		local data = DataService.read(player)
		Telemetry.economy(player, "Source", "Sunbeams", paid, data and data.currency or 0, "Gameplay", "Pen")
		IntroService.record(player, "collect", 1) -- the guided opening (D31)
		QuestService.record(player, "collect", nil, paid) -- "Collect %d Sunbeams from pens"
		PenService.build(player)
	end
	return { ok = true, paid = paid }
end

-- `stack` is "Type:Variant:Tier": clients never see uids, so the server picks
-- the lowest uid of that stack that is not already in a pen.
local function onPlace(player: Player, slot: any, stack: any): Result
	local why = guard(player, slot)
	if why then
		return { ok = false, reason = why }
	end
	if paused[player] and paused[player][tostring(slot)] then
		return { ok = false, reason = "borrowed" } -- wait for it to float home (D31 S5)
	end
	if type(stack) ~= "string" or #stack > 64 then
		return { ok = false, reason = "no_cloud" }
	end
	local ok, reason, paid = false, nil :: string?, 0
	local written = DataService.update(player, function(data)
		local picked = Transfer.pickClouds(data, { stack }, Loaned.of(data))
		if not picked then
			reason = "no_cloud"
			return
		end
		local placed, why2, collected = Pens.place(ctxFor(player), data, slot, picked[1], now())
		ok, reason = placed, why2
		if placed then
			paid = pay(data, collected)
		end
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if ok then
		PenService.build(player)
		Telemetry.event(player, "PenPlaced")
		IntroService.record(player, "pen", 1)
		QuestService.record(player, "pen", nil, 1)
	end
	return { ok = ok, reason = reason, paid = paid }
end

-- Docks towed clouds when their owner arrives home (TowService, D31 S4): each
-- goes into the first empty open pen, in the order caught. Returns
-- { uid = slot } and how many found no pen. `list` is not changed.
function PenService.dock(player: Player, list: { string }): ({ [string]: string }, number)
	local docked: { [string]: string }, left = {}, #list
	local written = DataService.update(player, function(data)
		docked, left = Tow.dock(ctxFor(player), data, table.clone(list), now())
	end)
	if not written then
		return {}, #list
	end
	local n = 0
	for _ in docked do
		n += 1
	end
	if n > 0 then
		PenService.build(player)
		Telemetry.event(player, "PenDocked")
		IntroService.record(player, "pen", n)
		QuestService.record(player, "pen", nil, n)
	end
	return docked, left
end

local function onClear(player: Player, slot: any): Result
	local why = guard(player, slot)
	if why then
		return { ok = false, reason = why }
	end
	if paused[player] and paused[player][tostring(slot)] then
		return { ok = false, reason = "borrowed" } -- wait for it to float home (D31 S5)
	end
	local ok, reason, paid = false, nil :: string?, 0
	local written = DataService.update(player, function(data)
		local cleared, why2, collected = Pens.clear(ctxFor(player), data, slot, now())
		ok, reason = cleared, why2
		if cleared then
			paid = pay(data, collected)
		end
	end)
	if not written then
		return { ok = false, reason = "not_ready" }
	end
	if ok then
		PenService.build(player)
	end
	return { ok = ok, reason = reason, paid = paid }
end

-- Pauses or resumes pen `slot` while its cloud is out on loan (D31 S5). On
-- pause the pen keeps what it held; on resume it starts earning again from
-- now, so the time away pays nobody but the borrower.
function PenService.pause(player: Player, slot: string, away: Pause?)
	local t = now()
	local mine = paused[player] or {}
	paused[player] = mine
	if away and mine[slot] then
		mine[slot] = away -- already away: only the "back at" time changes
		PenService.build(player)
		return
	end
	DataService.update(player, function(data)
		local pen = data.pens[slot]
		if not pen then
			return
		end
		if away then
			pen.pending = Pens.held(ctxFor(player), data, pen, t)
		end
		pen.since = t
	end)
	mine[slot] = away
	PenService.build(player)
end

function PenService.isPaused(player: Player, slot: string): boolean
	return paused[player] ~= nil and paused[player][slot] ~= nil
end

-- Sets (or clears, with nil) the cloud in the player's visitor pen.
function PenService.setVisitor(player: Player, visit: Visit?)
	visitors[player] = visit
	PenService.build(player)
end

-- Where pen `slot` (a number) of the player's island is, for range checks.
function PenService.padPosition(player: Player, slot: any): Vector3?
	local home = WorldService.getHome(player) :: any
	local n = tonumber(slot)
	local plot = home and n and home.plots[n]
	return plot and plot.Position
end

-- D53: after a Pen Polish purchase, pens keep what they made at the old rate,
-- then earn at the new one (UpgradeService calls this).
function PenService.settlePolish(player: Player)
	local data = DataService.read(player)
	if not data then
		return
	end
	local new = polishFrom(data)
	if new == (polishOf[player] or 1) then
		polishOf[player] = new
		return
	end
	local old = ctxFor(player)
	local t = now()
	DataService.update(player, function(d)
		for slot, pen in d.pens do
			if not (paused[player] and paused[player][slot]) then
				pen.pending = Pens.held(old, d, pen, t, slot)
				pen.since = t
			end
		end
	end)
	polishOf[player] = new
	PenService.build(player)
end

-- The cloud rate for a save entry (the visitor pen uses it).
function PenService.rate(entry: any): number
	return Pens.rate(ctx, entry)
end

-- D37 Cloud Bridge: landing on your own island pays every pen at once. Pens
-- whose cloud is out on loan, and anything a full balance can't take, stay put.
-- D39: `world` nil pays the home pens; a world id pays that world's ranch pens.
local function collectAll(player: Player, world: string?): number
	local paid = 0
	DataService.update(player, function(data)
		local t = now()
		local c = ctxFor(player)
		for key, pen in data.pens do
			local inRanch = Pens.ranchOf(PenConfig :: any, key)
			if inRanch == world and not (paused[player] and paused[player][key]) then
				local amount = Pens.collect(c, data, key, t)
				local got = pay(data, amount)
				pen.pending += amount - got
				paid += got
			end
		end
	end)
	if paid > 0 then
		local data = DataService.read(player)
		Telemetry.economy(
			player,
			"Source",
			"Sunbeams",
			paid,
			data and data.currency or 0,
			"Gameplay",
			"PenBridge"
		)
		QuestService.record(player, "collect", nil, paid)
		PenService.build(player);
		(Remotes.get("IslandFeed") :: RemoteEvent):FireClient(player, "bridge", paid)
	end
	return paid
end

local BRIDGE_REACH = 30 -- studs from the home top's centre that count as "landed"
local function watchBridge()
	local home: { [Player]: boolean } = {}
	local lastWorld: { [Player]: string } = {}
	while true do
		task.wait(1)
		for _, player in Players:GetPlayers() do
			-- D39: arriving in a Sky World pays its ranch pens (with the Cloud Bridge)
			local world = WorldService.worldOf(player)
			local had = DataService.read(player)
			if
				world ~= lastWorld[player]
				and had
				and table.find((PenConfig :: any).Ranch.worlds, world)
				and Island.has(IslandConfig, had.island.level, "CloudBridge")
			then
				collectAll(player, world)
			end
			lastWorld[player] = world
			local data = DataService.read(player)
			local h = WorldService.getHome(player) :: any
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local here = false
			if data and h and root and Island.has(IslandConfig, data.island.level, "CloudBridge") then
				local d = root.Position - h.center
				here = Vector3.new(d.X, 0, d.Z).Magnitude <= BRIDGE_REACH and math.abs(d.Y) < 20
			end
			if here and not home[player] then
				collectAll(player)
			end
			home[player] = here
		end
		for player in home do
			if player.Parent == nil then
				home[player] = nil
				lastWorld[player] = nil
			end
		end
	end
end

function PenService.start()
	task.spawn(watchBridge);
	(Remotes.get("CollectPen") :: RemoteFunction).OnServerInvoke = onCollect;
	(Remotes.get("PlacePen") :: RemoteFunction).OnServerInvoke = onPlace;
	(Remotes.get("ClearPen") :: RemoteFunction).OnServerInvoke = onClear
	DataService.onLoaded(function(player)
		PenService.build(player)
	end)
	WorldService.onHomeAssigned(function(player)
		PenService.build(player)
	end)
	for _, player in Players:GetPlayers() do
		PenService.build(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
		paused[player] = nil
		visitors[player] = nil
		boostOf[player] = nil
		extraOf[player] = nil
		polishOf[player] = nil
		clearRanch(player)
	end)
	-- D7: a pass bought (or its owner's join) changes the pen boost. Pens first
	-- keep what they made at the old rate, then earn at the new one.
	local function settleBoost(player: Player)
		local new = BoostService.penBoost(player)
		local extra = BoostService.extraPens(player)
		if extra ~= (extraOf[player] or 0) then
			extraOf[player] = if extra > 0 then extra else nil
			if new == (boostOf[player] or 1) then
				PenService.build(player)
				return
			end
		end
		if new == (boostOf[player] or 1) then
			return
		end
		if DataService.isLoaded(player) then
			local old = ctxFor(player)
			local t = now()
			DataService.update(player, function(data)
				for slot, pen in data.pens do
					if not (paused[player] and paused[player][slot]) then
						pen.pending = Pens.held(old, data, pen, t, slot)
						pen.since = t
					end
				end
			end)
		end
		boostOf[player] = new
		PenService.build(player)
	end
	BoostService.onChanged(function(player)
		if player then
			settleBoost(player)
		else
			for _, p in Players:GetPlayers() do
				settleBoost(p)
			end
		end
	end)
	-- an island level opens more pens: redraw now and then (cheap: six pens)
	local levels: { [Player]: number } = {}
	while true do
		task.wait(5)
		for _, player in Players:GetPlayers() do
			local data = DataService.read(player)
			-- the level, plus how many worlds are open (D39: a new world opens its ranch row)
			local opened = 0
			for _, on in (data and type(data.worlds) == "table" and data.worlds) or {} do
				if on == true then
					opened += 1
				end
			end
			local mark = if data then data.island.level * 100 + opened else nil
			if data and levels[player] ~= mark then
				levels[player] = mark :: number
				PenService.build(player)
			end
		end
		for player in levels do
			if player.Parent == nil then
				levels[player] = nil
			end
		end
	end
end

return PenService

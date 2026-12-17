--!strict
-- Rainbow portals to the Sky Worlds (D25, PLAN.md section 20). Walking into a
-- portal's Gate asks the server for the trip; the server checks and moves the
-- player (SpawnController fades the screen). If the world isn't open yet, a
-- small card offers to open it for Sunbeams. The card shows only after the
-- player walks into the portal, never by itself, and "Not now" always closes it.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))
local UiMath = require(Shared:WaitForChild("UiMath"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Worlds = require(Shared:WaitForChild("Worlds"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local HudConfig = require(Shared.Config:WaitForChild("HudConfig"))

local ViewStore = require(script.Parent:WaitForChild("ViewStore"))
local HudController = require(script.Parent:WaitForChild("HudController"))

local PortalController = {}

local CREAM = Color3.fromRGB(255, 250, 238)
local INK = Color3.fromRGB(60, 64, 90)
local SUN = Color3.fromRGB(255, 196, 70)
local GREY = Color3.fromRGB(225, 222, 214)
local GOOD = Color3.fromRGB(255, 226, 120)
local SOFT = Color3.fromRGB(220, 230, 255)

local REASON_TEXT = {
	cooldown = "One moment...",
	not_ready = "Loading your save, one moment...",
	short = "Not enough Sunbeams yet. Keep catching!",
	goals = "Finish all three goals to open it!",
	no_portal = "This portal is resting. Try again soon.",
	home_already = "You're already home!",
}

local cfg = WorldConfig :: any
local player = Players.LocalPlayer
local view: any = nil
local card: Frame
local cardTitle: TextLabel
local cardLine: TextLabel
local cardWallet: TextLabel
local openButton: TextButton
local cardWorld: string? = nil
local busy = false
local armed: { [BasePart]: boolean } = {} -- a gate fires again only after the player steps away
local labels: { [BasePart]: TextLabel } = {}

local function round(inst: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = inst
end

local function label(parent: Instance, value: string, height: number, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, height)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = color or INK
	l.Text = value
	l.Parent = parent
	return l
end

local function isOpen(worldId: string): boolean
	if not view then
		return worldId == cfg.Hub
	end
	return Worlds.isOpen(cfg, view, worldId) -- the view carries the save's `worlds` set
end

-- D40: one line for a goal, with a tick once it's done.
local function goalText(g: any): string
	local what
	if g.kind == "catches" then
		what = string.format("Catch %d clouds", g.n)
	elseif g.kind == "worldCatches" then
		local w = cfg.Worlds[g.world]
		what = string.format("Catch %d %s clouds", g.n, if w then w.displayName else tostring(g.world))
	elseif g.kind == "level" then
		what = string.format("Reach island level %d", g.n)
	elseif g.kind == "book" then
		what = string.format("Fill %d Cloud Book entries", g.n)
	elseif g.kind == "critters" then
		what = string.format("Find %d critters", g.n)
	elseif g.kind == "obby" then
		what = "Clear the Plaza obby"
	else
		what = tostring(g.kind)
	end
	if g.have >= g.n then
		return "✅ " .. what
	end
	return string.format("%s (%d/%d)", what, g.have, g.n)
end

local function goalsOf(worldId: string): ({ any }, number)
	local list = view and view.worldGoals and view.worldGoals[worldId] or {}
	local done = 0
	for _, g in list do
		if g.have >= g.n then
			done += 1
		end
	end
	return list, done
end

-- The sign above each hub portal: the world's name, and its goals while shut.
local function drawLabel(gate: BasePart)
	local portal = gate:GetAttribute("Portal")
	local text = labels[gate]
	if not text or type(portal) ~= "string" then
		return
	end
	if portal == "Home" then
		text.Text = "Home to " .. cfg.Worlds[cfg.Hub].displayName
		return
	elseif portal == "Plaza" then -- D36: the portal ring round each home
		text.Text = cfg.PlazaName
		return
	end
	local def = cfg.Worlds[portal]
	if not def then
		return
	end
	local list, done = goalsOf(portal)
	text.Text = if isOpen(portal)
		then def.displayName
		else string.format("%s\n🔒 %d/%d goals", def.displayName, done, #list)
end

local function addGate(gate: Instance)
	if not gate:IsA("BasePart") or labels[gate] then
		return
	end
	armed[gate] = true
	-- a readable pill above the arch that walls and trees never cut (D27 S2b)
	local board = UiKit.nameTag(gate, "", {
		name = "PortalSign",
		width = 300,
		height = 80,
		-- high above the arch, so nothing covers it even where AlwaysOnTop can't draw
		offset = Vector3.new(0, gate.Size.Y / 2 + 9, 0),
		maxDistance = HudConfig.PortalSignDistance,
		color = UiKit.Colors.Lilac,
	})
	local text = (board:FindFirstChild("Pill") :: Frame):FindFirstChild("Text") :: TextLabel
	labels[gate] = text
	drawLabel(gate)
end

local function removeGate(gate: Instance)
	if gate:IsA("BasePart") then
		labels[gate] = nil
		armed[gate] = nil
	end
end

local function drawCard()
	local worldId = cardWorld
	if not worldId or not view then
		return
	end
	local def = cfg.Worlds[worldId]
	cardTitle.Text = def.displayName
	cardLine.Text = def.tagline
	local list, done = goalsOf(worldId)
	local lines = {}
	for _, g in list do
		table.insert(lines, goalText(g))
	end
	cardWallet.Text = table.concat(lines, "\n")
	-- W4: an opened world's card offers the trip straight there
	if isOpen(worldId) then
		openButton.Text = "Travel there!"
		openButton.BackgroundColor3 = SUN
		return
	end
	local ready = #list > 0 and done == #list
	openButton.Text = if ready then "Open it!" else string.format("%d of %d goals done", done, #list)
	openButton.BackgroundColor3 = if ready then SUN else GREY
end

-- HUD units kept clear around the card (D34 phone pass): the top message
-- toast (68 down, 54 tall) and the bottom hint (22 up, 46 tall), plus a gap.
local CARD_TOP, CARD_BOTTOM = 126, 74
local CARD_HEIGHT = 296 -- D40: room for three goal lines

-- Centres the card between the toast and the hint, shrinking it on short
-- phone screens so its title is never under the toast.
local function placeCard()
	local gui = HudController.getGui()
	local hud = gui:FindFirstChildOfClass("UIScale")
	local s = if hud and hud.Scale > 0 then hud.Scale else 1
	local y, scale = UiMath.fitBetween(CARD_HEIGHT, gui.AbsoluteSize.Y / s, CARD_TOP, CARD_BOTTOM)
	card.Position = UDim2.new(0.5, 0, 0, y)
	local fit = card:FindFirstChild("ScreenFit") :: UIScale?
	if fit then
		fit.Scale = scale
	end
end

local function showCard(worldId: string)
	cardWorld = worldId
	placeCard()
	card.Visible = true
	drawCard()
end

local function hideCard()
	card.Visible = false
	cardWorld = nil
end

-- answers worth asking again a moment later, without a message: the server
-- may still see the character a few studs back, or the save may be loading
local RETRY = { too_far = true, cooldown = true, not_ready = true }

local function travel(portal: string, gate: BasePart?)
	if busy then
		if gate then
			armed[gate] = true
		end
		return
	end
	busy = true
	local remote = Remotes.get("UsePortal") :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, portal)
	busy = false
	if not (ok and type(result) == "table") then
		return
	end
	if result.ok then
		hideCard()
		local def = cfg.Worlds[result.world]
		if result.world == "Plaza" then
			HudController.showFeedback("Welcome to the " .. cfg.PlazaName .. "!", GOOD, 2.5)
		elseif def then
			HudController.showFeedback("Welcome to " .. def.displayName .. "!", GOOD, 2.5)
		end
	elseif result.reason == "locked" and type(result.world) == "string" then
		showCard(result.world)
	elseif RETRY[result.reason] then
		if gate then
			task.delay(0.6, function()
				if labels[gate] then
					armed[gate] = true
				end
			end)
		end
	elseif result.reason ~= "wrong_side" then
		HudController.showFeedback(REASON_TEXT[result.reason or ""] or "The portal flickers.", SOFT)
	end
end

-- W4 (Emile approved 2026-12-17): straight to an opened world from its card.
local function fastTravel(worldId: string)
	busy = true
	local remote = Remotes.get("TravelToWorld") :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, worldId)
	busy = false
	if ok and type(result) == "table" and result.ok then
		hideCard()
		HudController.showFeedback("Welcome to " .. cfg.Worlds[worldId].displayName .. "!", GOOD, 2.5)
	else
		local reason = if ok and type(result) == "table" then result.reason else nil
		local text = if reason == "cooldown"
			then "One moment..."
			elseif reason == "already_here" then "You're already there!"
			else REASON_TEXT[reason or ""] or "Couldn't travel there yet."
		HudController.showFeedback(text, SOFT)
	end
end

local function unlock()
	local worldId = cardWorld
	if busy or not worldId then
		return
	end
	if isOpen(worldId) then
		fastTravel(worldId)
		return
	end
	busy = true
	local remote = Remotes.get("UnlockWorld") :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, worldId)
	busy = false
	if ok and type(result) == "table" and result.ok then
		hideCard()
		HudController.showFeedback(cfg.Worlds[worldId].displayName .. " is open!", GOOD, 2.5)
		travel(worldId) -- still standing in the portal: off they go
	else
		local reason = if ok and type(result) == "table" then result.reason else nil
		HudController.showFeedback(REASON_TEXT[reason or ""] or "Couldn't open that yet.", SOFT)
	end
end

local function buildCard()
	card = Instance.new("Frame")
	card.Name = "WorldCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(320, 250)
	card.BackgroundColor3 = CREAM
	local fit = Instance.new("UIScale")
	fit.Name = "ScreenFit"
	fit.Parent = card
	card.Visible = false
	round(card, 18)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 14)
	pad.PaddingBottom = UDim.new(0, 14)
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.Parent = card
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Parent = card

	cardTitle = label(card, "", 34)
	cardTitle.LayoutOrder = 1
	cardLine = label(card, "", 40)
	cardLine.LayoutOrder = 2
	cardLine.Font = Enum.Font.Gotham
	cardLine.TextWrapped = true
	cardWallet = label(card, "", 66) -- D40: the three goals, one a line
	cardWallet.LayoutOrder = 3

	openButton = Instance.new("TextButton")
	openButton.Name = "OpenButton"
	openButton.LayoutOrder = 4
	openButton.Size = UDim2.new(1, 0, 0, 48)
	openButton.Font = Enum.Font.FredokaOne
	openButton.TextSize = 20
	openButton.TextColor3 = INK
	openButton.BackgroundColor3 = SUN
	round(openButton, 12)
	openButton.Parent = card
	openButton.Activated:Connect(unlock)

	local later = Instance.new("TextButton")
	later.Name = "NotNowButton"
	later.LayoutOrder = 5
	later.Size = UDim2.new(1, 0, 0, 40)
	later.Font = Enum.Font.FredokaOne
	later.TextSize = 18
	later.TextColor3 = INK
	later.BackgroundColor3 = GREY
	later.Text = "Not now"
	round(later, 12)
	later.Parent = card
	later.Activated:Connect(hideCard)

	card.Parent = HudController.getGui()
end

-- Shows a world's goal card (the HUD's "next island" line, 2026-12-16).
function PortalController.showWorldCard(worldId: string)
	if cfg.Worlds[worldId] and card then
		showCard(worldId)
	end
end

function PortalController.start()
	buildCard()

	ViewStore.onChanged(function(newView: any)
		if type(newView) ~= "table" then
			return
		end
		view = newView
		-- the view lists opened worlds as a set, like the save
		if type(view.worlds) ~= "table" then
			view.worlds = {}
		end
		for gate in labels do
			drawLabel(gate)
		end
		if card.Visible then
			drawCard()
		end
	end)

	-- D40: a world whose goals are done opens with a celebration
	local feed = Remotes.get("WorldFeed") :: RemoteEvent
	feed.OnClientEvent:Connect(function(kind: any, worldId: any)
		local def = type(worldId) == "string" and cfg.Worlds[worldId]
		if kind == "opened" and def then
			HudController.showFeedback(
				"🎉 " .. def.displayName .. " is open! Walk to its gate or travel there from Visit.",
				SUN,
				5
			)
		end
	end)

	CollectionService:GetInstanceAddedSignal("Portal"):Connect(addGate)
	CollectionService:GetInstanceRemovedSignal("Portal"):Connect(removeGate)
	for _, gate in CollectionService:GetTagged("Portal") do
		addGate(gate)
	end

	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since < 0.1 then
			return
		end
		since = 0
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart")) then
			return
		end
		for gate in labels do
			local portal = gate:GetAttribute("Portal")
			local distance = (root.Position - gate.Position).Magnitude
			if distance <= WorldConfig.TouchRange and armed[gate] and type(portal) == "string" then
				armed[gate] = false
				task.spawn(travel, portal, gate)
			elseif distance > WorldConfig.TouchRange + 4 then
				armed[gate] = true
				if card.Visible and cardWorld == portal then
					hideCard() -- walked away: the offer goes too
				end
			end
		end
	end)
end

return PortalController

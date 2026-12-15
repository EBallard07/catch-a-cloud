--!strict
-- Gifts and trades on the client (D28d). The Visit list gives each player a
-- Gift and a Trade button. Gift: pick things, Send; they get Accept or No
-- thanks. Trade: meet in the plaza Trade Circle, both pick, both Ready, both
-- Confirm. The server decides and moves everything (TradeService); this only
-- shows offers and asks. Plain on purpose: Codex designs the UI look.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sizes = require(Shared:WaitForChild("Sizes"))
local Transfer = require(Shared:WaitForChild("Transfer"))
local SizeConfig = require(Shared.Config:WaitForChild("SizeConfig"))

local ViewStore = require(script.Parent:WaitForChild("ViewStore"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local CollectableConfig = require(Shared.Config:WaitForChild("CollectableConfig"))
local DecorConfig = require(Shared.Config:WaitForChild("DecorConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))

local TradeUI = {}

local C = UiKit.Colors
local MAX_CLOUDS, MAX_KINDS, MAX_EACH = 4, 4, 10
local REASONS = {
	cooldown = "One moment, then try again.",
	gone = "They aren't here any more.",
	busy = "One of you is already trading.",
	circle = "Meet in the Trade Circle at the plaza to trade!",
	empty = "Pick something to give first.",
	full = "Their cloud collection is full.",
	decor_full = "They can't carry any more of that decor.",
	items_full = "They can't carry any more of that item.",
	no_cloud = "You don't have a free cloud like that (clouds in pens stay home).",
	on_plot = "That cloud is planted. Take it off the plot first.",
	in_pen = "That cloud is in a pen. Take it out first.",
	pet = "That's your pet's last cloud. Pick a different pet first.",
	no_decor = "Take that decor off your island first.",
	no_item = "You don't have that any more.",
	robux = "Robux items can't be traded or given.",
	locked = "Wait a moment: the offer just changed.",
	not_ready = "Both of you need to press Ready first.",
	outbox_full = "Too many gifts on their way. Try again soon.",
	changed = "Something changed. Try again.",
}

type Offer = { clouds: { string }, decor: { [string]: number }, items: { [string]: number } }

local view: any = {}
local gui: ScreenGui
local panel: Frame
local titleText: TextLabel
local mineText: TextLabel
local theirsText: TextLabel
local statusText: TextLabel
local picker: ScrollingFrame
local sendButton: TextButton
local readyButton: TextButton
local confirmButton: TextButton
local mode: string? = nil -- "gift" or "trade"
local giftTarget: Player? = nil
local offer: Offer = { clouds = {}, decor = {}, items = {} }
local askFrame: Frame
local askText: TextLabel
local askYes: () -> () = function() end
local askNo: () -> () = function() end

local function emptyOffer(): Offer
	return { clouds = {}, decor = {}, items = {} }
end

-- "Sunny:Golden" or "Sunny:Golden:Epic" (D31) -> "Epic Golden Sunny Cloud"
-- D52: a fourth part is the size, "Sunny:Golden:Epic:Giant" -> "Epic Golden Giant Sunny Cloud"
local function cloudName(kind: string): string
	local t, v, r, z = Transfer.parseStack(kind)
	if not t then
		t, v = string.match(kind, "^(%w+):(%w+)$")
	end
	local def = t and (CloudTypes :: any)[t]
	local base = Sizes.label(SizeConfig :: any, z, if def then def.displayName else (t or kind))
	local name = if v and v ~= "Normal" then v .. " " .. base else base
	return if r and r ~= "" and r ~= "Common" then r .. " " .. name else name
end

-- "Golden Sunny Cloud, 2 Sun Lamp, Cloud Hat" (or "nothing yet").
local function summary(o: any): string
	if type(o) ~= "table" then
		return "nothing yet"
	end
	local parts = {}
	for _, kind in o.clouds or {} do
		table.insert(parts, cloudName(kind))
	end
	for id, n in o.decor or {} do
		local item = DecorConfig.Items[id]
		table.insert(parts, string.format("%d %s", n, if item then item.displayName else id))
	end
	for id, n in o.items or {} do
		local item = (CollectableConfig :: any).Items[id]
		table.insert(parts, string.format("%d %s", n, if item then item.displayName else id))
	end
	return if #parts > 0 then table.concat(parts, ", ") else "nothing yet"
end

local function bundleSummary(b: any): string
	if type(b) ~= "table" then
		return "a gift"
	end
	local kinds = {}
	for _, c in b.clouds or {} do
		table.insert(kinds, Transfer.stackKey(c))
	end
	return summary({ clouds = kinds, decor = b.decor, items = b.items })
end

local function ask(name: string, ...: any): any
	local remote = Remotes.get(name) :: RemoteFunction
	local ok, answer = pcall(remote.InvokeServer, remote, ...)
	if ok and type(answer) == "table" then
		if not answer.ok then
			HudController.showFeedback(REASONS[answer.reason or ""] or "That didn't work. Try again.", C.Pink)
		end
		return answer.ok
	end
	HudController.showFeedback("That didn't work. Try again.", C.Pink)
	return false
end

local function count(t: { [string]: number }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- What you could offer: free cloud kinds, unplaced decor, tradeable items.
local function choices(): { { key: string, label: string, have: number, group: string } }
	local list = {}
	for kind, n in view.cloudStacks or view.cloudKinds or {} do
		table.insert(list, { key = kind, label = cloudName(kind), have = n, group = "clouds" })
	end
	local island = view.island or {}
	local placed = {}
	for _, id in island.decor or {} do
		placed[id] = (placed[id] or 0) + 1
	end
	for id, n in island.items or {} do
		local item = DecorConfig.Items[id]
		local free = n - (placed[id] or 0)
		if item and free > 0 then
			table.insert(list, { key = id, label = item.displayName, have = free, group = "decor" })
		end
	end
	for id, n in view.owned or {} do
		local item = (CollectableConfig :: any).Items[id]
		if item and not item.robuxProduct and item.kind ~= "Pet" then
			table.insert(list, { key = id, label = item.displayName, have = n, group = "items" })
		end
	end
	table.sort(list, function(x, y)
		if x.group ~= y.group then
			return x.group < y.group
		end
		return x.label < y.label
	end)
	return list
end

local function inOffer(group: string, key: string): number
	if group == "clouds" then
		local n = 0
		for _, k in offer.clouds do
			if k == key then
				n += 1
			end
		end
		return n
	end
	return (offer :: any)[group][key] or 0
end

local function sendOffer()
	if mode == "trade" then
		ask("TradeAction", "offer", offer)
	end
end

local function change(group: string, key: string, delta: number, have: number)
	local now = inOffer(group, key)
	local want = math.clamp(now + delta, 0, math.min(have, MAX_EACH))
	if want == now then
		return
	end
	if group == "clouds" then
		if delta > 0 then
			if #offer.clouds >= MAX_CLOUDS then
				HudController.showFeedback("Up to 4 clouds at a time.", C.Pink)
				return
			end
			table.insert(offer.clouds, key)
		else
			local i = table.find(offer.clouds, key)
			if i then
				table.remove(offer.clouds, i)
			end
		end
	else
		local t = (offer :: any)[group]
		if not t[key] and count(t) >= MAX_KINDS then
			HudController.showFeedback("Up to 4 kinds at a time.", C.Pink)
			return
		end
		t[key] = if want > 0 then want else nil
	end
	mineText.Text = "You give: " .. summary(offer)
	sendOffer()
	TradeUI.drawPicker()
end

function TradeUI.drawPicker()
	for _, child in picker:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for i, c in choices() do
		local row = Instance.new("Frame")
		row.Name = c.key
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -12, 0, 44)
		row.BackgroundColor3 = C.White
		row.BackgroundTransparency = 0.2
		row.Parent = picker
		UiKit.corner(row, UDim.new(0, 10))
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Position = UDim2.fromOffset(10, 4)
		name.Size = UDim2.new(1, -130, 1, -8)
		name.TextScaled = true
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Text = string.format("%s  (%d/%d)", c.label, inOffer(c.group, c.key), c.have)
		name.Parent = row
		UiKit.styleText(name, C.Ink)
		for j, step in { -1, 1 } do
			local b = Instance.new("TextButton")
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, if j == 1 then -62 else -6, 0.5, 0)
			b.Size = UDim2.fromOffset(52, 36)
			b.TextSize = 22
			b.Text = if step > 0 then "+" else "-"
			b.Parent = row
			UiKit.skinButton(b, if step > 0 then C.Mint else C.Peach)
			b.Activated:Connect(function()
				change(c.group, c.key, step, c.have)
			end)
		end
	end
end

local function close()
	panel.Visible = false
	mode = nil
	giftTarget = nil
end

local function openPanel(newMode: string, title: string)
	for _, other in gui:GetChildren() do
		if other ~= panel and other:IsA("Frame") and other.Name:match("Panel$") then
			other.Visible = false
		end
	end
	mode = newMode
	offer = emptyOffer()
	titleText.Text = title
	mineText.Text = "You give: nothing yet"
	theirsText.Visible = newMode == "trade"
	theirsText.Text = "They give: nothing yet"
	statusText.Text = if newMode == "gift"
		then "Pick what to give, then Send."
		else "Pick what to give. Then both press Ready and Confirm."
	sendButton.Visible = newMode == "gift"
	readyButton.Visible = newMode == "trade"
	confirmButton.Visible = newMode == "trade"
	TradeUI.drawPicker()
	panel.Visible = true
end

-- Opens the gift picker for `target` (from the Visit list).
function TradeUI.openGift(target: Player)
	giftTarget = target
	openPanel("gift", "Gift for " .. target.DisplayName .. " " .. UiKit.Icons.Gift)
end

-- Asks `target` to trade (both must be in the Trade Circle).
function TradeUI.request(target: Player)
	if ask("TradeAction", "request", target.UserId) then
		HudController.showFeedback("Trade request sent to " .. target.DisplayName .. ".", C.Mint)
	end
end

local function showAsk(text: string, yes: () -> (), no: () -> ())
	askText.Text = text
	askYes, askNo = yes, no
	askFrame.Visible = true
end

local function onState(s: any)
	-- the trade is open now, so its "wants to trade" question is answered
	if askFrame.Visible and string.find(askText.Text, "wants to trade", 1, true) then
		askFrame.Visible = false
	end
	if mode ~= "trade" then
		openPanel("trade", "Trading with " .. tostring(s.partner) .. " " .. UiKit.Icons.Trade)
	end
	theirsText.Text = "They give: " .. summary(s.theirs)
	local status
	if s.busy then
		status = "Trading... keep standing in the circle."
	elseif s.myConfirm and not s.theirConfirm then
		status = "Waiting for them to Confirm."
	elseif s.myReady and s.theirReady then
		status = "Both ready! Check the offers, then Confirm."
	elseif s.myReady then
		status = "Waiting for them to press Ready."
	elseif s.theirReady then
		status = "They're ready. Press Ready when you are."
	else
		status = "Pick what to give, then press Ready."
	end
	statusText.Text = status
	readyButton.Text = if s.myReady then "Ready ✓" else "Ready"
	confirmButton.Text = if s.myConfirm then "Confirmed ✓" else "Confirm"
	confirmButton.Visible = s.myReady and s.theirReady
end

local function label(parent: Instance, text: string, height: number, order: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.LayoutOrder = order
	l.Size = UDim2.new(1, 0, 0, height)
	l.TextWrapped = true
	l.TextSize = 18
	l.Text = text
	l.Parent = parent
	UiKit.styleText(l, C.Ink)
	return l
end

local function button(parent: Instance, text: string, order: number, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.LayoutOrder = order
	b.Size = UDim2.new(1, 0, 0, 44)
	b.TextSize = 20
	b.Text = text
	b.Parent = parent
	UiKit.skinButton(b, color)
	return b
end

local function build()
	gui = HudController.getGui()
	panel = Instance.new("Frame")
	panel.Name = "TradePanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.92, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = C.Cream
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(480, math.huge)
	limit.Parent = panel
	local pad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[side] = UDim.new(0, 12)
	end
	pad.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	titleText = label(panel, "", 32, 0)
	titleText.TextScaled = true
	UiKit.skinPanel(panel, C.Mint, titleText)
	mineText = label(panel, "", 40, 1)
	theirsText = label(panel, "", 40, 2)
	statusText = label(panel, "", 24, 3)
	statusText.TextColor3 = Color3.fromRGB(120, 110, 150)

	picker = Instance.new("ScrollingFrame")
	picker.Name = "Picker"
	picker.LayoutOrder = 4
	picker.Size = UDim2.new(1, 0, 0, 220)
	picker.BackgroundTransparency = 1
	picker.BorderSizePixel = 0
	picker.ScrollBarThickness = 8
	picker.ScrollBarImageColor3 = C.Lilac
	picker.AutomaticCanvasSize = Enum.AutomaticSize.Y
	picker.CanvasSize = UDim2.new()
	picker.Parent = panel
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = picker

	sendButton = button(panel, "Send gift " .. UiKit.Icons.Gift, 5, C.Mint)
	sendButton.Activated:Connect(function()
		local target = giftTarget
		if target and ask("GiftSend", target.UserId, offer) then
			HudController.showFeedback("Gift offered! Waiting for " .. target.DisplayName .. ".", C.Mint)
			close()
		end
	end)
	readyButton = button(panel, "Ready", 6, C.Sun)
	readyButton.Activated:Connect(function()
		ask("TradeAction", "ready")
	end)
	confirmButton = button(panel, "Confirm", 7, C.Mint)
	confirmButton.Activated:Connect(function()
		ask("TradeAction", "confirm")
	end)
	local cancel = button(panel, "Cancel", 8, C.Pink)
	cancel.Activated:Connect(function()
		if mode == "trade" then
			ask("TradeAction", "cancel")
		end
		close()
	end)

	-- the Accept / No question for requests and gifts
	askFrame = Instance.new("Frame")
	askFrame.Name = "TradeAsk"
	askFrame.AnchorPoint = Vector2.new(0.5, 0)
	askFrame.Position = UDim2.new(0.5, 0, 0, 90)
	askFrame.Size = UDim2.fromOffset(360, 130)
	askFrame.BackgroundColor3 = C.Cream
	askFrame.Visible = false
	askFrame.ZIndex = 8
	askFrame.Parent = gui
	UiKit.corner(askFrame, UDim.new(0, 16))
	askText = Instance.new("TextLabel")
	askText.BackgroundTransparency = 1
	askText.Position = UDim2.fromOffset(12, 8)
	askText.Size = UDim2.new(1, -24, 0, 64)
	askText.TextWrapped = true
	askText.TextSize = 18
	askText.ZIndex = 8
	askText.Parent = askFrame
	UiKit.styleText(askText, C.Ink)
	for i, info in { { "Accept", C.Mint }, { "No thanks", C.Pink } } do
		local b = Instance.new("TextButton")
		b.Name = info[1]
		b.Position = UDim2.new(if i == 1 then 0 else 0.5, 12, 1, -52)
		b.Size = UDim2.new(0.5, -18, 0, 42)
		b.TextSize = 18
		b.Text = info[1]
		b.ZIndex = 8
		b.Parent = askFrame
		UiKit.skinButton(b, info[2] :: Color3)
		b.Activated:Connect(function()
			askFrame.Visible = false
			if i == 1 then
				askYes()
			else
				askNo()
			end
		end)
	end
end

local function onEvent(kind: any, payload: any)
	if kind == "gift_offer" and type(payload) == "table" then
		local id = payload.id
		showAsk(
			string.format("%s wants to give you %s!", tostring(payload.from), summary(payload.offer)),
			function()
				ask("GiftAnswer", id, true)
			end,
			function()
				ask("GiftAnswer", id, false)
			end
		)
		task.delay(30, function()
			if askFrame.Visible and string.find(askText.Text, tostring(payload.from), 1, true) then
				askFrame.Visible = false
			end
		end)
	elseif kind == "request" and type(payload) == "table" then
		showAsk(string.format("%s wants to trade with you.", tostring(payload.from)), function()
			ask("TradeAction", "answer", true)
		end, function()
			ask("TradeAction", "answer", false)
		end)
		-- the server forgets a request after 30 seconds, so the question goes too
		local text = askText.Text
		task.delay(30, function()
			if askFrame.Visible and askText.Text == text then
				askFrame.Visible = false
			end
		end)
	elseif kind == "state" and type(payload) == "table" then
		onState(payload)
	elseif kind == "ended" then
		if mode == "trade" then
			close()
		end
		HudController.showFeedback(tostring(payload), C.Lilac, 4)
	elseif kind == "received" and type(payload) == "table" then
		HudController.showFeedback(
			string.format(
				"%s %s: %s!",
				UiKit.Icons.Gift,
				if payload.kind == "trade" then "Trade arrived" else tostring(payload.from) .. " sent you",
				bundleSummary(payload.bundle)
			),
			C.Mint,
			5
		)
	elseif kind == "notice" then
		HudController.showFeedback(tostring(payload), C.Lilac, 4)
	end
end

function TradeUI.start()
	build()
	ViewStore.onChanged(function(newView)
		if type(newView) == "table" then
			view = newView
			if panel.Visible then
				TradeUI.drawPicker()
			end
		end
	end)
	local event = Remotes.get("TradeEvent") :: RemoteEvent
	event.OnClientEvent:Connect(onEvent)
end

return TradeUI

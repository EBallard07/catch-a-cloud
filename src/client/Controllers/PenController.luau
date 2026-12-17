--!strict
-- Cloud pens on the player's side (D31 S2, PLAN.md section 26). Every pen
-- shows a live counter ("+3/s", "☀ 240"). On your own island each open pen
-- gets a prompt that opens the cloud picker (best earners first), and
-- stepping on a pad collects what it holds with a rising "+240".

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pens = require(Shared:WaitForChild("Pens"))
local Fuse = require(Shared:WaitForChild("Fuse"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Economy = require(Shared:WaitForChild("Economy"))
local Sizes = require(Shared:WaitForChild("Sizes"))
local Transfer = require(Shared:WaitForChild("Transfer"))
local SizeConfig = require(Shared.Config:WaitForChild("SizeConfig"))
local UpgradeConfig = require(Shared.Config:WaitForChild("UpgradeConfig"))

local ViewStore = require(script.Parent:WaitForChild("ViewStore"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local PenConfig = require(Shared.Config:WaitForChild("PenConfig"))
local HudConfig = require(Shared.Config:WaitForChild("HudConfig"))
local RarityConfig = require(Shared.Config:WaitForChild("RarityConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))
local SoundController = require(Controllers:WaitForChild("SoundController"))
local RevealUI = require(Controllers:WaitForChild("RevealUI"))

local PenController = {}

local player = Players.LocalPlayer
local C = UiKit.Colors
local ctx: any = { cfg = PenConfig, cloudTypes = CloudTypes, rarity = RarityConfig, sizes = SizeConfig }

local view: any = nil
local boards: { [BasePart]: { label: TextLabel } } = {}
local prompts: { [BasePart]: ProximityPrompt } = {}
local lastCollect: { [any]: number } = {}
local panel: Frame? = nil
local list: ScrollingFrame? = nil
local panelSlot: any = 0 -- a home pen number, or a D39 ranch key "<WorldId>:<n>"

local REASONS = {
	too_far = "Walk up to the pen first.",
	locked = "Grow your island to open this pen.",
	no_cloud = "You don't have that cloud free.",
	in_pen = "That cloud is already in a pen.",
	cooldown = "One moment...",
	not_ready = "Loading your save, one moment...",
	borrowed = "That cloud is borrowed. It'll float home soon!",
	not_enough = "You need 3 free clouds of the same kind to fuse.",
	top = "Secret is the rarest tier. It can't fuse any higher!",
	bad_stack = "That didn't work. Try again.",
}

local function clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function short(n: number): string
	if n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e4 then
		return string.format("%.1fK", n / 1e3)
	end
	return tostring(math.floor(n))
end

-- "Sunny:Golden:Epic" -> "Epic Golden Sunny Cloud", tier id, entry table
-- D52: "Sunny:Golden:Epic:Giant" -> "Epic Golden Giant Sunny Cloud"
local function describe(stack: string): (string, string, any)
	local t, v, r, z = Transfer.parseStack(stack)
	local def = t and (CloudTypes :: any)[t]
	local name = Sizes.label(SizeConfig :: any, z, if def then def.displayName else (t or "Cloud"))
	if v and v ~= "Normal" then
		name = v .. " " .. name
	end
	local tier = Rarity.of(RarityConfig :: any, r)
	if tier ~= "Common" then
		name = tier .. " " .. name
	end
	return name, tier, { type = t, variant = if v ~= "Normal" then v else nil, tier = r, size = z }
end

local function invoke(name: string, ...: any): any
	local remote = Remotes.get(name) :: RemoteFunction
	local ok, answer = pcall(remote.InvokeServer, remote, ...)
	if ok and type(answer) == "table" then
		if not answer.ok and answer.reason and answer.reason ~= "empty" then
			HudController.showFeedback(REASONS[answer.reason] or "That didn't work. Try again.", C.Pink)
		end
		return answer
	end
	return nil
end

local function closePanel()
	if panel then
		panel.Visible = false
	end
end

-- Other panels call this so only one panel is open at a time.
PenController.closePanel = closePanel

local function drawList()
	if not list or not view then
		return
	end
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local rows = {}
	for stack, n in view.cloudStacks or {} do
		local name, tier, entry = describe(stack)
		table.insert(rows, {
			stack = stack,
			name = name,
			tier = tier,
			n = n,
			-- D53 Pen Polish multiplies every pen, as the server counts it
			rate = Pens.penRate(ctx, entry, panelSlot, view.island and view.island.level)
				* Economy.upgradeEffect(UpgradeConfig.polish, view.upgrades and view.upgrades.polish, 1),
		})
	end
	table.sort(rows, function(a, b)
		if a.rate ~= b.rate then
			return a.rate > b.rate
		end
		return a.name < b.name
	end)
	local current = view.pens and view.pens[tostring(panelSlot)]
	local order = 0
	if current then
		local out = Instance.new("TextButton")
		out.Name = "TakeOut"
		out.Size = UDim2.new(1, -8, 0, 44)
		out.Text = "Take " .. (describe(current.stack)) .. " out"
		out.LayoutOrder = order
		out.Parent = list
		UiKit.skinButton(out, C.Peach)
		out.Activated:Connect(function()
			local answer = invoke("ClearPen", panelSlot)
			if answer and answer.ok then
				SoundController.play("poof")
				closePanel()
			end
		end)
	end
	if #rows == 0 then
		local none = Instance.new("TextLabel")
		none.BackgroundTransparency = 1
		none.Size = UDim2.new(1, -8, 0, 60)
		none.Text = "No free clouds yet. Go catch one!"
		none.LayoutOrder = 1
		none.Parent = list
		UiKit.styleText(none, C.Ink)
	end
	for i, row in rows do
		local b = Instance.new("TextButton")
		b.Name = "Row"
		b.Size = UDim2.new(1, -8, 0, 48)
		b.Text = string.format("%s  x%d   +%s/s", row.name, row.n, short(row.rate))
		b.LayoutOrder = i + 1
		b.Parent = list
		local tierDef = (RarityConfig :: any).Tiers[row.tier]
		UiKit.skinButton(b, (tierDef and tierDef.color) or C.Sky)
		local nextTier = Rarity.next(RarityConfig :: any, row.tier)
		if row.n >= Fuse.COUNT and nextTier then
			-- three the same fuse into the next tier (D31 S6)
			local pad = Instance.new("UIPadding")
			pad.PaddingRight = UDim.new(0, 104)
			pad.Parent = b
			local fuse = Instance.new("TextButton")
			fuse.Name = "Fuse"
			fuse.AnchorPoint = Vector2.new(1, 0.5)
			fuse.Position = UDim2.new(1, 100, 0.5, 0) -- in the padding on the right
			fuse.Size = UDim2.fromOffset(92, 36)
			fuse.Text = "Fuse 3"
			fuse.Parent = b
			UiKit.skinButton(fuse, C.Lilac)
			fuse.Activated:Connect(function()
				local answer = invoke("FuseClouds", row.stack)
				if answer and answer.ok then
					local name = describe(Transfer.stackKey({
						type = answer.type,
						variant = answer.variant,
						tier = answer.tier,
						size = answer.size, -- D52
					}))
					-- the picker stays open so more clouds can fuse in a row
					-- (2026-12-17 phone playtest); it redraws from the new view
					RevealUI.show(name, answer.tier)
					if answer.gaveBack then
						-- D37 Cloud Workshop
						HudController.showFeedback(
							"🛠️ Cloud Workshop: one of the three came back to you!",
							C.Mint,
							4
						)
					end
				end
			end)
		end
		b.Activated:Connect(function()
			local answer = invoke("PlacePen", panelSlot, row.stack)
			if answer and answer.ok then
				SoundController.play("catch")
				HudController.showFeedback(
					row.name .. " is earning +" .. short(row.rate) .. "/s!",
					C.Sun,
					2.5
				)
				closePanel()
			end
		end)
	end
	local layout = list:FindFirstChildOfClass("UIListLayout")
	if layout then
		list.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y + 8)
	end
end

local function buildPanel()
	local gui = Instance.new("ScreenGui")
	gui.Name = "PenPicker"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 12
	gui.Parent = player:WaitForChild("PlayerGui")
	local p = Instance.new("Frame")
	p.Name = "Panel"
	p.AnchorPoint = Vector2.new(0.5, 0.5)
	p.Position = UDim2.fromScale(0.5, 0.52)
	p.Size = UDim2.fromOffset(420, 380)
	p.Visible = false
	p.Parent = gui
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Position = UDim2.fromOffset(16, 12)
	title.Size = UDim2.new(1, -84, 0, 44)
	title.Text = "Pick a cloud"
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.Parent = p
	UiKit.skinPanel(p, C.Sun, title, UiKit.Icons.Sunbeams)
	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -12, 0, 12)
	close.Size = UDim2.fromOffset(48, 44)
	close.Text = UiKit.Icons.Close
	close.Parent = p
	UiKit.skinButton(close, C.Pink)
	close.Activated:Connect(closePanel)
	local l = Instance.new("ScrollingFrame")
	l.Name = "List"
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Position = UDim2.fromOffset(16, 66)
	l.Size = UDim2.new(1, -32, 1, -82)
	l.ScrollBarThickness = 8
	l.Parent = p
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = l
	panel, list = p, l
	HudController.registerPanel(p) -- one window at a time, with the HUD panels
end

local function openPanel(slot: any)
	panelSlot = slot
	drawList()
	if panel then
		panel.Visible = true
	end
end

-- The counter over a pad, made once per pad and updated every frame.
local function boardFor(pad: BasePart): TextLabel
	local b = boards[pad]
	if b then
		return b.label
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "PenBoard"
	gui.Size = UDim2.fromScale(5, 1.7) -- studs, so far boards shrink and don't overlap
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = HudConfig.PenBoardDistance
	gui.AlwaysOnTop = false
	gui.Adornee = pad
	gui.Parent = pad
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = UiKit.Font
	label.TextScaled = true
	label.TextColor3 = C.White
	label.TextStrokeColor3 = C.Ink
	label.TextStrokeTransparency = 0.2
	label.Parent = gui
	boards[pad] = { label = label }
	return label
end

local function collect(pad: BasePart)
	local slot = pad:GetAttribute("Slot")
	if type(slot) ~= "number" and type(slot) ~= "string" then
		return
	end
	local t = os.clock()
	if (lastCollect[slot] or 0) + 1.5 > t then
		return
	end
	lastCollect[slot] = t
	local answer = invoke("CollectPen", slot)
	if answer and answer.ok and type(answer.paid) == "number" and answer.paid > 0 then
		SoundController.play("coin")
		EffectsController.floatText(pad.Position + Vector3.new(0, 4, 0), "+" .. short(answer.paid), C.Sun)
	end
end

local function hookPad(pad: BasePart)
	if pad:GetAttribute("Owner") ~= player.UserId then
		return
	end
	if pad:GetAttribute("Open") == true and not prompts[pad] then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PenPrompt"
		prompt.ActionText = if pad:GetAttribute("Rate") then "Change cloud" else "Put a cloud here"
		local slot = pad:GetAttribute("Slot")
		prompt.ObjectText = if pad:GetAttribute("Ranch") ~= nil
			then "Ranch pen " .. tostring(string.match(tostring(slot), "%d+$"))
			else "Pen " .. tostring(slot)
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Parent = pad
		prompts[pad] = prompt
		prompt.Triggered:Connect(function()
			openPanel(pad:GetAttribute("Slot") :: any)
		end)
	end
	pad.Touched:Connect(function(hit)
		local character = player.Character
		if character and hit:IsDescendantOf(character) and pad:GetAttribute("Rate") then
			collect(pad)
		end
	end)
end

local function eachPad(fn: (BasePart) -> ())
	local homes = Workspace:FindFirstChild("World") and Workspace.World:FindFirstChild("Homes")
	if not homes then
		return
	end
	for _, home in homes:GetChildren() do
		local folder = home:FindFirstChild("Pens")
		if folder then
			for _, pen in folder:GetChildren() do
				local pad = pen:FindFirstChild("Pad")
				if pad and pad:IsA("BasePart") then
					fn(pad)
				end
			end
		end
	end
end

local function refreshBoards()
	local nowT = Workspace:GetServerTimeNow()
	for pad, b in boards do
		if not pad.Parent then
			boards[pad] = nil
			prompts[pad] = nil
		else
			local rate = pad:GetAttribute("Rate")
			local borrowed = pad:GetAttribute("Borrowed")
			if borrowed ~= nil then
				-- out on loan (D31 S5): who has it and when it floats home
				local backAt = (pad:GetAttribute("BackAt") :: number?) or nowT
				b.label.Text =
					string.format("Borrowed by %s\nBack in %s", tostring(borrowed), clock(backAt - nowT))
				b.label.TextColor3 = Color3.fromRGB(255, 140, 190)
			elseif type(rate) == "number" then
				local pending = (pad:GetAttribute("Pending") :: number?) or 0
				local since = (pad:GetAttribute("Since") :: number?) or nowT
				local hold = (pad:GetAttribute("Hold") :: number?) or math.huge
				local held = math.min(hold, pending + rate * math.max(0, nowT - since))
				b.label.Text = string.format("+%s/s\n%s %s", short(rate), UiKit.Icons.Sunbeams, short(held))
				b.label.TextColor3 = if held >= hold then C.Sun else C.White
			elseif pad:GetAttribute("Open") == true then
				b.label.Text = if pad:GetAttribute("Owner") == player.UserId then "Empty pen" else ""
				b.label.TextColor3 = C.White
			else
				local at = pad:GetAttribute("OpensAt")
				local with = pad:GetAttribute("OpensWith")
				b.label.Text = if at == nil and type(with) == "string"
					then UiKit.Icons.Lock .. " " .. with
					else UiKit.Icons.Lock .. " Island level " .. tostring(at or "?")
				b.label.TextColor3 = C.Cream
			end
		end
	end
end

function PenController.start()
	buildPanel()
	ViewStore.onChanged(function(newView)
		if type(newView) == "table" then
			view = newView
			if panel and panel.Visible then
				drawList()
			end
		end
	end)
	-- pens are redrawn by the server; pick up new pads as they stream in
	Workspace.DescendantAdded:Connect(function(d)
		if d.Name == "Pad" and d:IsA("BasePart") and d.Parent and d.Parent.Name:match("^Pen_") then
			task.defer(function()
				if d.Parent then
					boardFor(d)
					hookPad(d)
				end
			end)
		end
	end)
	eachPad(function(pad)
		boardFor(pad)
		hookPad(pad)
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		if prompt.Name == "PenPrompt" then
			closePanel()
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.2 then
			acc = 0
			refreshBoards()
		end
	end)
end

return PenController

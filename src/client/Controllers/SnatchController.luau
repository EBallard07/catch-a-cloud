--!strict
-- Soft stealing on the player's side (D31 S5). Adds a "Snatch" prompt to
-- clouds other players are towing and to their unlocked pens, a "Take back"
-- prompt to your own cloud while someone tows it away, the pen lock button on
-- your island, the visitor pen counter, the "Snatch: On/Off" setting, and the
-- loan messages. The server checks everything; prompts only hide what it
-- would refuse anyway.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rarity = require(Shared:WaitForChild("Rarity"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ViewStore = require(script.Parent:WaitForChild("ViewStore"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local RarityConfig = require(Shared.Config:WaitForChild("RarityConfig"))
local SnatchConfig = require(Shared.Config:WaitForChild("SnatchConfig"))
local HudConfig = require(Shared.Config:WaitForChild("HudConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local SoundController = require(Controllers:WaitForChild("SoundController"))

local SnatchController = {}

local player = Players.LocalPlayer
local C = UiKit.Colors
local PINK = Color3.fromRGB(255, 140, 190)

-- what each tracked part or model needs: its prompt and, for some, a board
type Tracked = { kind: string, prompt: ProximityPrompt?, label: TextLabel? }
local tracked: { [Instance]: Tracked } = {}
local snatchOn = true
local menuButton: TextButton? = nil

local REASONS = {
	yours = "That's your own cloud!",
	you_opted_out = "Turn Snatch on in the menu to borrow clouds.",
	protected = "This player has snatching turned off.",
	new_player = "New islands are safe from snatching.",
	locked = "Those pens are locked right now.",
	too_far = "Get closer first.",
	immune = "That cloud just got home. Let it rest!",
	owner_busy = "One of their clouds is already borrowed.",
	you_busy = "You're already borrowing a cloud.",
	gone = "That cloud isn't there any more.",
	visiting = "It's in their visitor pen. It'll float home soon!",
	cooldown = "One moment...",
	hold = "Keep holding to snatch it!",
	always_safe = "New islands are always safe. No lock needed!",
	not_ready = "Loading your save, one moment...",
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

local function nameOf(cloudType: any, variant: any, tier: any): (string, Color3)
	local def = (CloudTypes :: any)[cloudType]
	local base = if def then def.displayName else "Cloud"
	local id = Rarity.of(RarityConfig :: any, tier)
	local tierDef = (RarityConfig :: any).Tiers[id]
	local parts = {}
	if id ~= (RarityConfig :: any).StarterTier then
		table.insert(parts, tierDef.displayName)
	end
	if type(variant) == "string" then
		table.insert(parts, variant)
	end
	table.insert(parts, base)
	return table.concat(parts, " "), tierDef.color or C.Sky
end

local function invoke(name: string, ...: any): any
	local remote = Remotes.get(name) :: RemoteFunction
	local ok, answer = pcall(remote.InvokeServer, remote, ...)
	if ok and type(answer) == "table" then
		if not answer.ok and answer.reason then
			HudController.showFeedback(REASONS[answer.reason] or "That didn't work. Try again.", C.Pink)
		end
		return answer
	end
	return nil
end

local function nowT(): number
	return Workspace:GetServerTimeNow()
end

local function playerOf(userId: any): Player?
	return if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
end

-- Could clouds of this owner be snatched at all (setting, new island)?
local function snatchable(owner: Player?): boolean
	return owner ~= nil
		and owner ~= player
		and snatchOn
		and owner:GetAttribute("NoSnatch") ~= true
		and owner:GetAttribute("SnatchSafe") ~= true
end

local function pensLocked(owner: Player): boolean
	local untilT = owner:GetAttribute("PensLockedUntil")
	return type(untilT) == "number" and untilT > nowT()
end

local function makePrompt(parent: Instance, action: string, object: string, hold: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SnatchPrompt"
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = hold
	prompt.MaxActivationDistance = SnatchConfig.Range - 4
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.Parent = parent
	return prompt
end

local function makeBoard(adornee: BasePart, height: number): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Name = "SnatchBoard"
	gui.Size = UDim2.fromScale(5.5, 1.7) -- studs, like the pen boards
	gui.StudsOffset = Vector3.new(0, height, 0)
	gui.MaxDistance = HudConfig.LockBoardDistance
	gui.Adornee = adornee
	gui.Parent = adornee
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = UiKit.Font
	label.TextScaled = true
	label.TextColor3 = C.White
	label.TextStrokeColor3 = C.Ink
	label.TextStrokeTransparency = 0.2
	label.Parent = gui
	return label
end

local function primaryOf(model: Instance): BasePart?
	if model:IsA("Model") then
		return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

-- The server times every Snatch hold from this note (Codex review).
local function holdBegan(kind: string, ownerId: number, key: any)
	if type(key) == "number" then
		(Remotes.get("SnatchHold") :: RemoteEvent):FireServer(kind, ownerId, key)
	end
end

-- A cloud someone tows: Snatch it (theirs) or Take it back (yours, borrowed).
local function trackTow(model: Instance)
	if tracked[model] or not model:IsA("Model") then
		return
	end
	task.wait(0.2) -- let the attributes and parts arrive
	local part = primaryOf(model)
	if not part or not model.Parent then
		return
	end
	local borrowedFrom = model:GetAttribute("BorrowedFrom")
	if borrowedFrom == player.UserId then
		local prompt = makePrompt(part, "Take back", "Your cloud", SnatchConfig.TakeBackHold)
		prompt.Triggered:Connect(function()
			local answer = invoke("TakeBack", model:GetAttribute("Borrower"))
			if answer and answer.ok then
				SoundController.play("catch")
			end
		end)
		tracked[model] = { kind = "takeback", prompt = prompt }
	elseif borrowedFrom == nil then
		local owner = playerOf(model:GetAttribute("Owner"))
		if not owner or owner == player then
			return
		end
		local index = tonumber(string.match(model.Name, "_(%d+)$"))
		local prompt = makePrompt(part, "Snatch", owner.DisplayName .. "'s cloud", SnatchConfig.TowHold)
		prompt.PromptButtonHoldBegan:Connect(function()
			holdBegan("tow", owner.UserId, index)
		end)
		prompt.Triggered:Connect(function()
			local answer = invoke("Snatch", "tow", owner.UserId, index)
			if answer and answer.ok then
				SoundController.play("catch")
			end
		end)
		tracked[model] = { kind = "tow", prompt = prompt }
	end
end

-- Another player's pen pad: Snatch the cloud in it when the pens are open.
local function trackPad(pad: BasePart)
	if tracked[pad] then
		return
	end
	local owner = playerOf(pad:GetAttribute("Owner"))
	if not owner or owner == player then
		return
	end
	if pad:GetAttribute("Ranch") ~= nil then
		return -- D39: ranch pens are safe from snatching
	end
	local slot = pad:GetAttribute("Slot")
	local prompt = makePrompt(pad, "Snatch", owner.DisplayName .. "'s pen", SnatchConfig.PenHold)
	prompt.Enabled = false
	prompt.PromptButtonHoldBegan:Connect(function()
		holdBegan("pen", owner.UserId, slot)
	end)
	prompt.Triggered:Connect(function()
		local answer = invoke("Snatch", "pen", owner.UserId, slot)
		if answer and answer.ok then
			SoundController.play("catch")
		end
	end)
	tracked[pad] = { kind = "pen", prompt = prompt }
end

local function trackLock(button: BasePart)
	if tracked[button] then
		return
	end
	local mine = button:GetAttribute("Owner") == player.UserId
	local label = makeBoard(button, 4.2) -- above the island sign's label
	local prompt: ProximityPrompt? = nil
	if mine then
		local p = makePrompt(button, "Lock pens", "Pen lock", 0)
		p.KeyboardKeyCode = Enum.KeyCode.E
		p.Triggered:Connect(function()
			local answer = invoke("LockPens")
			if answer and answer.ok then
				SoundController.play("levelUp")
				HudController.showFeedback(
					string.format("Pens locked for %s!", clock(SnatchConfig.LockSeconds)),
					C.Sky,
					2.5
				)
			end
		end)
		prompt = p
	end
	tracked[button] = { kind = if mine then "mylock" else "lock", prompt = prompt, label = label }
end

local function trackVisitor(pad: BasePart)
	if tracked[pad] then
		return
	end
	tracked[pad] = { kind = "visitor", label = makeBoard(pad, 3) }
end

local function consider(d: Instance)
	if d.Parent and d.Parent.Name == "Tows" and d:IsA("Model") then
		task.spawn(trackTow, d)
	elseif d.Name == "Pad" and d:IsA("BasePart") and d.Parent and d.Parent.Name:match("^Pen_") then
		task.defer(trackPad, d)
	elseif d.Name == "LockButton" and d:IsA("BasePart") then
		task.defer(trackLock, d)
	elseif d.Name == "VisitorPad" and d:IsA("BasePart") then
		task.defer(trackVisitor, d)
	end
end

local function refresh()
	local t = nowT()
	for inst, info in tracked do
		if not inst.Parent then
			tracked[inst] = nil
			continue
		end
		if info.kind == "tow" and info.prompt then
			info.prompt.Enabled = snatchable(playerOf(inst:GetAttribute("Owner")))
		elseif info.kind == "pen" and info.prompt then
			local owner = playerOf(inst:GetAttribute("Owner"))
			info.prompt.Enabled = snatchable(owner)
				and inst:GetAttribute("Rate") ~= nil
				and inst:GetAttribute("Borrowed") == nil
				and not pensLocked(owner :: Player)
		elseif (info.kind == "mylock" or info.kind == "lock") and info.label then
			local owner = playerOf(inst:GetAttribute("Owner"))
			if not owner then
				continue
			end
			local untilT = (owner:GetAttribute("PensLockedUntil") :: number?) or 0
			local readyAt = (owner:GetAttribute("PensLockReadyAt") :: number?) or 0
			local text, colour = "", C.White
			if owner:GetAttribute("SnatchSafe") == true or owner:GetAttribute("NoSnatch") == true then
				text, colour = UiKit.Icons.Lock .. " Always safe", C.Cream
			elseif untilT > t then
				text, colour = UiKit.Icons.Lock .. " Locked " .. clock(untilT - t), C.Sky
			elseif info.kind == "mylock" then
				text = if readyAt > t then "Lock ready in " .. clock(readyAt - t) else "Lock your pens!"
				colour = if readyAt > t then C.Cream else C.Sun
			else
				text, colour = "Pens open!", C.Pink
			end
			info.label.Text = text
			info.label.TextColor3 = colour
			if info.prompt then
				info.prompt.Enabled = owner:GetAttribute("SnatchSafe") ~= true and readyAt <= t
			end
		elseif info.kind == "visitor" and info.label then
			local rate = inst:GetAttribute("Rate")
			local mine = inst:GetAttribute("Owner") == player.UserId
			if type(rate) == "number" then
				local start = (inst:GetAttribute("Start") :: number?) or t
				local ends = (inst:GetAttribute("Ends") :: number?) or t
				local made = rate * math.clamp(t - start, 0, ends - start)
				info.label.Text = string.format(
					"%s's cloud +%s/s\n%s %s  %s",
					tostring(inst:GetAttribute("From")),
					short(rate),
					UiKit.Icons.Sunbeams,
					short(made),
					clock(ends - t)
				)
				info.label.TextColor3 = PINK
			else
				info.label.Text = if mine then "Visitor pen" else ""
				info.label.TextColor3 = C.White
			end
		end
	end
end

local function showSetting()
	if menuButton then
		menuButton.Text = if snatchOn then "Snatch: On" else "Snatch: Off"
	end
end

local function buildSetting()
	local b = Instance.new("TextButton")
	b.Name = "SnatchButton"
	HudController.addMenuButton(b, "🤲", PINK, 7)
	menuButton = b
	showSetting()
	b.Activated:Connect(function()
		local want = not snatchOn
		local answer = invoke("SetSnatch", want)
		if answer and answer.ok then
			snatchOn = want
			showSetting()
			HudController.showFeedback(
				if want
					then "Snatch is on: you can borrow clouds, and others can borrow yours."
					else "Snatch is off: nobody can borrow your clouds, and you can't borrow theirs.",
				PINK,
				3.5
			)
		end
	end)
end

local function onFeed(kind: any, a: any, b: any, c: any, d: any, e: any)
	local t = nowT()
	if kind == "borrowed" then
		local name, colour = nameOf(b, c, d)
		HudController.showFeedback(
			string.format("%s borrowed your %s! Back in %s", tostring(a), name, clock((e or t) - t)),
			colour,
			4
		)
		SoundController.play("poof")
	elseif kind == "got" then
		local name, colour = nameOf(b, c, d)
		HudController.showFeedback(
			string.format("You borrowed %s's %s! Take it home in %s", tostring(a), name, clock((e or t) - t)),
			colour,
			4
		)
	elseif kind == "visiting" then
		HudController.showFeedback(
			string.format("It's earning you +%s/s for %s!", short(tonumber(a) or 0), clock((b or t) - t)),
			PINK,
			3
		)
		SoundController.play("levelUp")
	elseif kind == "back" then
		local name = nameOf(b, c, d)
		local text = if a == "taken_back"
			then "You got your " .. name .. " back!"
			else "Your " .. name .. " floated home!"
		HudController.showFeedback(text, C.Sky, 3)
	elseif kind == "ended" then
		local paid = tonumber(b) or 0
		local text = if a == "taken_back"
			then tostring(c) .. " took their cloud back!"
			elseif a == "tow_timeout" then tostring(c)
				.. "'s cloud floated home. Get it home faster next time!"
			elseif paid > 0 then string.format(
				"%s's cloud floated home. You earned %s Sunbeams!",
				tostring(c),
				short(paid)
			)
			else tostring(c) .. "'s cloud floated home."
		HudController.showFeedback(text, PINK, 4)
		if paid > 0 then
			SoundController.play("coin")
		end
	end
end

function SnatchController.start()
	buildSetting()
	ViewStore.onChanged(function(view)
		if type(view) == "table" and type(view.settings) == "table" then
			snatchOn = view.settings.noSnatch ~= true
			showSetting()
		end
	end);
	(Remotes.get("SnatchFeed") :: RemoteEvent).OnClientEvent:Connect(onFeed)
	Workspace.DescendantAdded:Connect(consider)
	for _, d in Workspace:GetDescendants() do
		consider(d)
	end
	task.spawn(function()
		while true do
			task.wait(0.25)
			refresh()
		end
	end)
end

return SnatchController

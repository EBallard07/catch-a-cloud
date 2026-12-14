--!strict
-- Nimbus (D27 S4): a little cloud spirit built from parts (white puffs, big
-- eyes, rosy cheeks) that floats at the player's shoulder. It says each tip
-- once, the first time its moment happens (the server saves it in `tips`),
-- hops and cheers on catches and finished quests, and replays heard tips when
-- tapped. Client only: nothing here changes a reward or the save except the
-- list of tips heard.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Nimbus = require(Shared:WaitForChild("Nimbus"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local HudConfig = require(Shared.Config:WaitForChild("HudConfig"))
local ClientArt = require(Shared:WaitForChild("ClientArt"))

local ViewStore = require(script.Parent:WaitForChild("ViewStore"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local NimbusController = {}

local player = Players.LocalPlayer
local C = UiKit.Colors

local model: Model
local body: BasePart
local eyes: { BasePart } = {}
local nextBlink = 0
local bubble: TextButton
local board: BillboardGui
local seen: { [string]: boolean } = {}
local heardSave = false
local replayIndex = 0
local hop = 0 -- extra height from a hop, eased back to 0
local queue: { { text: string, seconds: number } } = {}
local talking = false

local IDLE_TEXT = "💬"

local function ball(name: string, size: number, color: Color3, offset: Vector3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.CFrame = CFrame.new(offset)
	p.Parent = parent
	return p
end

-- The face looks along -Z, so CFrame.lookAt turns it toward whatever it looks at.
-- Codex's Nimbus (Templates/Nimbus, D29) when it exists: anchored, no touch.
local function fromTemplate(): boolean
	local art = ClientArt.clone("Nimbus")
	if not art then
		return false
	end
	for _, d in art:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
	model = art
	model.Name = "Nimbus"
	body = art.PrimaryPart :: BasePart
	model.Parent = Workspace
	return true
end

local function build()
	if not fromTemplate() then
		model = Instance.new("Model")
		model.Name = "Nimbus"
		local white = Color3.fromRGB(255, 255, 255)
		body = ball("Body", 2.2, white, Vector3.zero, model)
		ball("PuffL", 1.5, white, Vector3.new(-1.1, -0.2, 0.2), model)
		ball("PuffR", 1.5, white, Vector3.new(1.1, -0.2, 0.2), model)
		ball("PuffTop", 1.3, white, Vector3.new(0.3, 0.9, 0.2), model)
		ball("EyeL", 0.42, C.Ink, Vector3.new(-0.42, 0.15, -1.0), model)
		ball("EyeR", 0.42, C.Ink, Vector3.new(0.42, 0.15, -1.0), model)
		ball("ShineL", 0.14, white, Vector3.new(-0.36, 0.25, -1.18), model)
		ball("ShineR", 0.14, white, Vector3.new(0.48, 0.25, -1.18), model)
		local cheekL = ball("CheekL", 0.36, C.Pink, Vector3.new(-0.75, -0.18, -0.86), model)
		local cheekR = ball("CheekR", 0.36, C.Pink, Vector3.new(0.75, -0.18, -0.86), model)
		cheekL.Transparency = 0.35
		cheekR.Transparency = 0.35
		model.PrimaryPart = body
		model.Parent = Workspace
	end
	for _, name in { "EyeL", "EyeR" } do
		local eye = model:FindFirstChild(name, true)
		if eye and eye:IsA("BasePart") then
			table.insert(eyes, eye)
		end
	end
	nextBlink = os.clock() + 2

	-- the speech bubble lives in PlayerGui so taps reach it on phones
	board = Instance.new("BillboardGui")
	board.Name = "NimbusSpeech"
	board.Adornee = body
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.Size = UDim2.fromOffset(250, 96)
	board.StudsOffset = Vector3.new(0, 2.6, 0)
	board.MaxDistance = 80
	board.Active = true
	board.ResetOnSpawn = false
	board.Parent = player:WaitForChild("PlayerGui")

	bubble = Instance.new("TextButton")
	bubble.Name = "Bubble"
	bubble.AnchorPoint = Vector2.new(0.5, 1)
	bubble.Position = UDim2.fromScale(0.5, 1)
	bubble.Size = UDim2.fromOffset(48, 48)
	bubble.BackgroundColor3 = C.Cream
	bubble.AutoButtonColor = false
	bubble.Text = IDLE_TEXT
	bubble.Font = Enum.Font.GothamBold
	bubble.TextSize = 24
	bubble.TextWrapped = true
	bubble.TextColor3 = C.Ink
	bubble.Parent = board
	UiKit.corner(bubble, UDim.new(0, 18))
	UiKit.stroke(bubble, C.Sky, 3)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	pad.Parent = bubble
end

local function hopUp(height: number)
	hop = math.max(hop, height)
end

local function showNext()
	if talking or #queue == 0 then
		return
	end
	talking = true
	local line = table.remove(queue, 1) :: { text: string, seconds: number }
	bubble.Text = line.text
	bubble.Font = UiKit.Font
	bubble.TextSize = 18
	local grow = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(bubble, grow, { Size = UDim2.fromOffset(240, 84) }):Play()
	hopUp(0.8)
	task.delay(line.seconds, function()
		local shrink = TweenService:Create(bubble, TweenInfo.new(0.2), { Size = UDim2.fromOffset(48, 48) })
		shrink:Play()
		shrink.Completed:Wait()
		bubble.Text = IDLE_TEXT
		bubble.Font = Enum.Font.GothamBold
		bubble.TextSize = 24
		talking = false
		showNext()
	end)
end

local function say(text: string, seconds: number?)
	table.insert(queue, { text = text, seconds = seconds or 4.5 })
	showNext()
end

-- Says a tip the first time its moment comes; later slices call this too
-- (island level up, a trade request, a Giant Cloud).
function NimbusController.tip(id: string)
	if not heardSave or not Nimbus.tipFor(seen, id) then
		return
	end
	seen[id] = true
	local text = Nimbus.text(id)
	if text then
		say(text, 5.5)
		local seenTip = Remotes.get("SeenTip") :: RemoteEvent
		seenTip:FireServer(id)
	end
end

-- A happy hop, sometimes with a word.
function NimbusController.cheer(withWord: boolean?)
	hopUp(1.2)
	if withWord and not talking then
		say(Nimbus.cheer(math.random()), 1.6)
	end
end

local function follow(dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local now = os.clock()
	hop = math.max(0, hop - dt * 2.5)
	local bounce = math.abs(math.sin(hop * math.pi)) * hop
	local goalPos = (root.CFrame * CFrame.new(-3.2, 2.6 + math.sin(now * 2.2) * 0.35 + bounce, 1.2)).Position
	local current = model:GetPivot().Position
	local pos = if (current - goalPos).Magnitude > 40
		then goalPos
		else current:Lerp(goalPos, math.min(1, dt * 6))
	-- look toward the camera so the face shows, with a little sway
	local camera = Workspace.CurrentCamera
	local lookAt = Vector3.new(camera.CFrame.Position.X, pos.Y, camera.CFrame.Position.Z)
	local facing = if (lookAt - pos).Magnitude > 0.1 then CFrame.lookAt(pos, lookAt) else CFrame.new(pos)
	model:PivotTo(facing * CFrame.Angles(0, 0, math.sin(now * 1.7) * 0.12))
	-- blink every few seconds: the eyes squash flat for a moment
	if now >= nextBlink then
		nextBlink = now + 2.5 + math.random() * 3
		for _, eye in eyes do
			local full = eye.Size
			eye.Size = Vector3.new(full.X, full.Y * 0.15, full.Z)
			task.delay(0.12, function()
				eye.Size = full
			end)
		end
	end
end

function NimbusController.start()
	build()
	bubble.Activated:Connect(function()
		SoundController.play("giggle", 0.7)
		hopUp(0.8)
		if talking then
			return
		end
		local id, index = Nimbus.replay(seen, replayIndex)
		replayIndex = index
		local text = id and Nimbus.text(id)
		say(text or Nimbus.cheer(math.random()), 4)
	end)
	RunService.RenderStepped:Connect(follow)

	local last: { [string]: any }? = nil
	ViewStore.onChanged(function(view)
		if type(view) ~= "table" then
			return
		end
		if type(view.tips) == "table" then
			for id, heard in view.tips do
				if heard == true then
					seen[id] = true
				end
			end
		end
		local first = not heardSave
		heardSave = true
		if first then
			task.delay(2, function()
				NimbusController.tip("hello")
			end)
		end
		local prev = last
		if prev then
			local total, before = view.cloudTotal, prev.cloudTotal
			if type(total) == "number" and type(before) == "number" and total > before then
				if before == 0 then
					NimbusController.tip("firstCatch")
				end
				NimbusController.cheer(HudConfig.NimbusCatchWords and math.random() < 0.35)
			end
			-- D31: the first cloud in a pen, then the first Sunbeams collected from one
			local pensNow, pensBefore = 0, 0
			for _ in (if type(view.pens) == "table" then view.pens else {}) :: { any } do
				pensNow += 1
			end
			for _ in (if type(prev.pens) == "table" then prev.pens else {}) :: { any } do
				pensBefore += 1
			end
			if pensNow > pensBefore then
				NimbusController.tip("firstPlant")
			end
			local cash, cashBefore = view.currency, prev.currency
			if
				pensNow > 0
				and pensNow == pensBefore
				and type(cash) == "number"
				and type(cashBefore) == "number"
				and cash > cashBefore
			then
				NimbusController.tip("firstHarvest")
			end
			local bookNow, bookBefore = 0, 0
			for _ in (if type(view.book) == "table" then view.book else {}) :: { any } do
				bookNow += 1
			end
			for _ in (if type(prev.book) == "table" then prev.book else {}) :: { any } do
				bookBefore += 1
			end
			if bookNow > bookBefore and bookBefore > 0 then
				NimbusController.tip("book")
			end
		end
		last = view
	end)
	-- the guided opening (D27 S4b): Nimbus cheers each step and says the next one
	local introStep = Remotes.get("IntroStep") :: RemoteEvent
	introStep.OnClientEvent:Connect(function(_id: any, _reward: any, nextText: any)
		hopUp(1.2)
		if type(nextText) == "string" then
			say("Yay! Next: " .. nextText, 4.5)
		else
			say("You did it! Now try the Sky Quests!", 4.5)
		end
	end)
	local questDone = Remotes.get("QuestDone") :: RemoteEvent
	questDone.OnClientEvent:Connect(function()
		NimbusController.cheer(true)
	end)
end

return NimbusController

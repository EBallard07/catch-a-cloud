--!strict
-- D43 companion pets on the client: draws the companion following each
-- player who has one (player attribute "Companion"), fills the Inventory's
-- Pets tab, and cheers when you earn one. Stand-in shapes until Codex's
-- models exist at ReplicatedStorage Templates/Companions/<id>. Only the 8
-- nearest within 150 studs are drawn, to keep phones smooth.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Companions = require(Shared:WaitForChild("Companions"))
local Pets = require(Shared:WaitForChild("Pets"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local CompanionConfig = require(Shared.Config:WaitForChild("CompanionConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local InventoryUI = require(Controllers:WaitForChild("InventoryUI"))
local PetUI = require(Controllers:WaitForChild("PetUI"))

local CompanionController = {}

local C = UiKit.Colors
local cfg = CompanionConfig :: any
local PICK_EVERY = 0.5
local OFFSET = CFrame.new(2.6, -1.9, 1.4) -- walks beside your right foot
local INK = Color3.fromRGB(50, 52, 74)

type Shown = { id: string, model: Model, phase: number }

local drawn: { [Player]: Shown } = {}
local visible: { [Player]: boolean } = {}
local folder: Folder

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function part(model: Model, shape: Enum.PartType, size: Vector3, at: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = model
	return p
end

-- Codex's model if it exists, else a chunky stand-in: body, head, ears or
-- wings, and two eyes.
local function build(id: string): Model?
	local pet = cfg.List[id]
	if not pet then
		return nil
	end
	local templates = ReplicatedStorage:FindFirstChild("Templates")
	local shelf = templates and templates:FindFirstChild("Companions")
	local template = shelf and shelf:FindFirstChild(id)
	if template and template:IsA("Model") then
		local m = template:Clone()
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		return m
	end
	local m = Instance.new("Model")
	m.Name = id
	local body, accent = rgb(pet.color), rgb(pet.accent)
	local root = part(m, Enum.PartType.Ball, Vector3.new(1.4, 1.2, 1.6), CFrame.new(), body)
	m.PrimaryPart = root
	part(m, Enum.PartType.Ball, Vector3.one * 1.1, CFrame.new(0, 0.7, -0.6), body)
	part(m, Enum.PartType.Ball, Vector3.new(0.9, 0.6, 0.5), CFrame.new(0, 0.3, -0.7), accent)
	for _, side in { -1, 1 } do
		part(m, Enum.PartType.Ball, Vector3.one * 0.18, CFrame.new(side * 0.22, 0.85, -1.12), INK)
		if pet.ears == "fox" then
			part(
				m,
				Enum.PartType.Block,
				Vector3.new(0.3, 0.45, 0.15),
				CFrame.new(side * 0.3, 1.35, -0.55),
				body
			)
		elseif pet.ears == "long" then
			part(
				m,
				Enum.PartType.Block,
				Vector3.new(0.22, 0.8, 0.15),
				CFrame.new(side * 0.22, 1.55, -0.5),
				body
			)
		elseif pet.ears == "round" then
			part(m, Enum.PartType.Ball, Vector3.one * 0.35, CFrame.new(side * 0.35, 1.2, -0.55), accent)
		elseif pet.ears == "wings" then
			part(
				m,
				Enum.PartType.Block,
				Vector3.new(0.15, 0.6, 0.9),
				CFrame.new(side * 0.75, 0.2, 0) * CFrame.Angles(0, 0, side * 0.4),
				accent
			)
		end
	end
	return m
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function sync(player: Player)
	local id = player:GetAttribute("Companion")
	local cur = drawn[player]
	if cur and cur.id == id then
		return
	end
	if cur then
		cur.model:Destroy()
		drawn[player] = nil
		visible[player] = nil
	end
	if type(id) == "string" then
		local model = build(id)
		if model then
			drawn[player] = { id = id, model = model, phase = math.random() * math.pi * 2 }
		end
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal("Companion"):Connect(function()
		sync(player)
	end)
	sync(player)
end

local function pick()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local here = camera.CFrame.Position
	local seen = {}
	for player in drawn do
		local root = rootOf(player)
		if root then
			table.insert(seen, { id = player, distance = (root.Position - here).Magnitude })
		end
	end
	local keep = {}
	for _, player in Pets.pickShown(seen, cfg.MaxDistance, cfg.MaxShown) do
		keep[player] = true
	end
	for player, shown in drawn do
		local on = keep[player] == true
		if on and not visible[player] then
			local root = rootOf(player)
			if root then
				shown.model:PivotTo(root.CFrame * OFFSET)
			end
		end
		shown.model.Parent = if on then folder else nil
		visible[player] = if on then true else nil
	end
end

local function dateText(t: number): string
	return os.date("!%d %b", t) :: string
end

-- The Inventory's Pets tab: your cloud pet, then every companion.
local function petsPage(page: ScrollingFrame, view: any)
	local state = view.companions or { owned = {}, progress = {} }
	local now = Workspace:GetServerTimeNow()

	local cloudRow = Instance.new("TextButton")
	cloudRow.Name = "CloudPet"
	cloudRow.LayoutOrder = 0
	cloudRow.Size = UDim2.new(1, -12, 0, 48)
	cloudRow.TextSize = 18
	cloudRow.Text = UiKit.Icons.Pet .. " Choose a cloud to float beside you"
	cloudRow.Parent = page
	UiKit.skinButton(cloudRow, C.Peach)
	cloudRow.Activated:Connect(function()
		PetUI.open()
	end)

	for i, id in cfg.Order do
		local pet = cfg.List[id]
		local owned = state.owned[id] == true
		local offered = Companions.isOffered(pet, now)
		local upcoming = pet.event and now < pet.event.starts
		if owned or offered or upcoming then
			local on = state.equipped == id
			local row = Instance.new("Frame")
			row.Name = id
			row.LayoutOrder = i
			row.Size = UDim2.new(1, -12, 0, 60)
			row.BackgroundColor3 = if on then C.Mint else C.White
			row.BackgroundTransparency = if on then 0.35 else 0.2
			row.Parent = page
			UiKit.corner(row, UDim.new(0, 14))
			local icon = UiKit.iconBubble(row, pet.icon, C.Sky, 48)
			icon.Position = UDim2.fromOffset(6, 6)
			if not owned then
				icon.TextTransparency = 0.6
			end
			local name = Instance.new("TextLabel")
			name.BackgroundTransparency = 1
			name.Position = UDim2.fromOffset(62, 6)
			name.Size = UDim2.new(1, -170, 0, 26)
			name.TextScaled = true
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.Text = pet.displayName .. (if pet.event then " (limited)" else "")
			name.Parent = row
			UiKit.styleText(name, C.Ink)
			local sub = Instance.new("TextLabel")
			sub.BackgroundTransparency = 1
			sub.Position = UDim2.fromOffset(62, 34)
			sub.Size = UDim2.new(1, -170, 0, 18)
			sub.TextScaled = true
			sub.TextXAlignment = Enum.TextXAlignment.Left
			sub.Parent = row
			UiKit.styleText(sub, Color3.fromRGB(120, 110, 150))
			if owned then
				sub.Text = if on then "Following you" else "Yours"
				local b = Instance.new("TextButton")
				b.Name = "Follow"
				b.AnchorPoint = Vector2.new(1, 0.5)
				b.Position = UDim2.new(1, -6, 0.5, 0)
				b.Size = UDim2.fromOffset(96, 44)
				b.TextSize = 18
				b.Text = if on then "Send home" else "Follow"
				b.Parent = row
				UiKit.skinButton(b, if on then C.Pink else C.Mint)
				b.Activated:Connect(function()
					local remote = Remotes.get("SetCompanion") :: RemoteFunction
					local ok, answer = pcall(remote.InvokeServer, remote, if on then nil else id)
					if not (ok and type(answer) == "table" and answer.ok) then
						HudController.showFeedback("That didn't work. Try again.", C.Pink)
					end
				end)
			elseif upcoming then
				sub.Text = string.format("%s, from %s", pet.event.name, dateText(pet.event.starts))
			else
				local p = state.progress[id] or { have = 0, need = pet.goal.n }
				local until_ = if pet.event then " (until " .. dateText(pet.event.ends) .. ")" else ""
				sub.Text = string.format("%s: %d/%d%s", pet.how, p.have, p.need, until_)
			end
		end
	end
end

function CompanionController.start()
	folder = Instance.new("Folder")
	folder.Name = "Companions"
	folder.Parent = Workspace
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		local cur = drawn[player]
		if cur then
			cur.model:Destroy()
		end
		drawn[player] = nil
		visible[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	InventoryUI.setPetsPage(petsPage)
	local feed = Remotes.get("CompanionFeed") :: RemoteEvent
	feed.OnClientEvent:Connect(function(kind: any, id: any)
		local pet = kind == "earned" and type(id) == "string" and cfg.List[id]
		if pet then
			HudController.showFeedback(
				string.format("%s %s joined you! Find it in Inventory, Pets.", pet.icon, pet.displayName),
				C.Mint
			)
			InventoryUI.refresh()
		end
	end)
	local since = PICK_EVERY
	RunService.RenderStepped:Connect(function(dt)
		since += dt
		if since >= PICK_EVERY then
			since = 0
			pick()
		end
		local now = os.clock()
		for player in visible do
			local shown = drawn[player]
			local root = rootOf(player)
			if shown and root then
				local hop = math.abs(math.sin(now * 5 + shown.phase)) * 0.25
				local moving = root.AssemblyLinearVelocity.Magnitude > 2
				local goal = root.CFrame * OFFSET * CFrame.new(0, if moving then hop else 0, 0)
				local current = shown.model:GetPivot()
				shown.model:PivotTo(current:Lerp(goal, math.clamp(dt * 8, 0, 1)))
			end
		end
	end)
end

return CompanionController

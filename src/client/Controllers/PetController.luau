--!strict
-- Draws cloud pets (D25 slice B, PLAN.md section 20): a small puffy cloud with
-- a face that floats beside each player who picked one ("PetCloud" attribute),
-- bobs, and puffs up when its owner jumps. Built from a few parts here, so a
-- pet shows even where no wild cloud of its kind is streamed in. Only the 8
-- nearest within 150 studs are drawn, to keep phones smooth. Nothing collides
-- or can be tapped.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pets = require(Shared:WaitForChild("Pets"))
local ClientArt = require(Shared:WaitForChild("ClientArt"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local VariantConfig = require(Shared.Config:WaitForChild("VariantConfig"))

local PetController = {}

local MAX_SHOWN = 8
local MAX_DISTANCE = 150
local PICK_EVERY = 0.5 -- seconds between choosing which pets to draw
local PUFF_TIME = 0.35
local JUMP_SPEED = 18 -- upward speed that counts as a jump
local CREAM = Color3.fromRGB(255, 251, 246)
local INK = Color3.fromRGB(50, 52, 74)
local BLUSH = Color3.fromRGB(255, 170, 196)

type Pet =
	{ kind: string, model: Model, puffs: { BasePart }, phase: number, puffAt: number, rainbow: boolean }

local pets: { [Player]: Pet } = {}
local shown: { [Player]: boolean } = {}
local folder: Folder

local function ball(model: Model, size: number, offset: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * size
	p.CFrame = CFrame.new(offset)
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = model
	return p
end

-- `skin` (D7 cloud skin, from the owner's PetSkin attribute) recolours the
-- pet's puffs; it changes nothing else.
local function build(kind: string, skin: Color3?): Pet?
	local cloudType, variant = Pets.split(kind)
	local def = cloudType and CloudTypes[cloudType]
	if not def then
		return nil
	end
	local key = kind .. (if skin then "|" .. skin:ToHex() else "")
	local color = def.color or CREAM
	local rare = variant and VariantConfig.Variants[variant]
	if rare and rare.color then
		color = color:Lerp(rare.color, 0.6)
	end
	if skin then
		color = skin
	end
	-- Codex's follower (Templates/Pets/<CloudType>, D29) when it exists; a
	-- rainbow one shimmers its named "Puff" parts, as the stand-in does
	local art = ClientArt.clone("Pets/" .. cloudType)
	if art then
		local tinted = {}
		for _, d in art:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = false
				if d.Name == "Puff" then
					table.insert(tinted, d)
					if skin then
						d.Color = skin
					end
				end
			end
		end
		art.Name = "Pet"
		return {
			kind = key,
			model = art,
			puffs = tinted,
			phase = math.random() * math.pi * 2,
			puffAt = -1,
			rainbow = variant == "Rainbow",
		}
	end
	local model = Instance.new("Model")
	model.Name = "Pet"
	-- faces -Z, like a character: eyes and cheeks on the front
	local core = ball(model, 1.5, Vector3.zero, color)
	local puffs = {
		core,
		ball(model, 1.05, Vector3.new(0.78, -0.15, 0.05), color),
		ball(model, 1.05, Vector3.new(-0.78, -0.15, 0.05), color),
		ball(model, 1.1, Vector3.new(0, 0.55, 0.25), color),
	}
	ball(model, 0.2, Vector3.new(0.28, 0.12, -0.7), INK)
	ball(model, 0.2, Vector3.new(-0.28, 0.12, -0.7), INK)
	ball(model, 0.22, Vector3.new(0.5, -0.12, -0.6), BLUSH)
	ball(model, 0.22, Vector3.new(-0.5, -0.12, -0.6), BLUSH)
	model.PrimaryPart = core
	return {
		kind = key,
		model = model,
		puffs = puffs,
		phase = math.random() * math.pi * 2,
		puffAt = -1,
		rainbow = variant == "Rainbow",
	}
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- keeps each player's pet model in step with their PetCloud attribute
local function sync(player: Player)
	local kind = player:GetAttribute("PetCloud")
	local rawSkin = player:GetAttribute("PetSkin")
	local skin: Color3? = if typeof(rawSkin) == "Color3" then rawSkin else nil
	local key = if type(kind) == "string" then kind .. (if skin then "|" .. skin:ToHex() else "") else nil
	local pet = pets[player]
	if pet and pet.kind == key then
		return
	end
	if pet then
		pet.model:Destroy()
		pets[player] = nil
		shown[player] = nil
	end
	if type(kind) == "string" then
		pets[player] = build(kind, skin)
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal("PetCloud"):Connect(function()
		sync(player)
	end)
	player:GetAttributeChangedSignal("PetSkin"):Connect(function()
		sync(player)
	end)
	sync(player)
end

-- choose the nearest pets to draw; the rest wait out of the world
local function pick()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local here = camera.CFrame.Position
	local seen = {}
	for player in pets do
		local root = rootOf(player)
		if root then
			table.insert(seen, { id = player, distance = (root.Position - here).Magnitude })
		end
	end
	local keep = {}
	for _, player in Pets.pickShown(seen, MAX_DISTANCE, MAX_SHOWN) do
		keep[player] = true
	end
	for player, pet in pets do
		local on = keep[player] == true
		if on and not shown[player] then
			local root = rootOf(player)
			if root then
				pet.model:PivotTo(root.CFrame * CFrame.new(-2.8, 1.6, 1.2)) -- start beside them, no fly-in
			end
		end
		pet.model.Parent = if on then folder else nil
		shown[player] = if on then true else nil
	end
end

function PetController.start()
	folder = Instance.new("Folder")
	folder.Name = "Pets"
	folder.Parent = Workspace

	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		local pet = pets[player]
		if pet then
			pet.model:Destroy()
		end
		pets[player] = nil
		shown[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end

	local since = PICK_EVERY
	RunService.RenderStepped:Connect(function(dt)
		since += dt
		if since >= PICK_EVERY then
			since = 0
			pick()
		end
		local now = os.clock()
		for player in shown do
			local pet = pets[player]
			local root = rootOf(player)
			if pet and root then
				-- a jump makes the pet puff up for a moment
				if root.AssemblyLinearVelocity.Y > JUMP_SPEED and now - pet.puffAt > PUFF_TIME * 2 then
					pet.puffAt = now
				end
				local bob = math.sin(now * 2.2 + pet.phase) * 0.35
				local goal = root.CFrame * CFrame.new(-2.8, 1.6 + bob, 1.2)
				local current = pet.model:GetPivot()
				pet.model:PivotTo(current:Lerp(goal, math.clamp(dt * 7, 0, 1)))
				local age = now - pet.puffAt
				if age <= PUFF_TIME then
					pet.model:ScaleTo(1 + 0.3 * math.sin(math.pi * age / PUFF_TIME))
				elseif pet.model:GetScale() ~= 1 then
					pet.model:ScaleTo(1)
				end
				if pet.rainbow then
					local colour = Color3.fromHSV((now * 0.2) % 1, 0.45, 1)
					for _, puff in pet.puffs do
						puff.Color = colour
					end
				end
			end
		end
	end)
end

return PetController

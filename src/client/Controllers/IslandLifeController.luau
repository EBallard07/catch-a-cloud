--!strict
-- Makes sky islands feel alive (D27 S5c).
--   Floating clouds: the server places each player's caught clouds round their
--   island, tagged "FloatingCloud"; here each one bobs and sways gently, on
--   this client only, so moving them costs no network traffic. Golden and
--   Rainbow ones sparkle.
--   Decor prompts: on the player's own island only, a placed item gets a "Put
--   away" prompt and an empty glowing ring a "Decorate" prompt that opens the
--   decor shop aimed at that spot. Other players' islands get no prompts.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local IslandUI = require(Controllers:WaitForChild("IslandUI"))
local SoundController = require(Controllers:WaitForChild("SoundController"))

local IslandLifeController = {}

local BOB_RANGE = 260 -- studs from the camera; farther clouds stay still
local player = Players.LocalPlayer

type Floater = { model: Model, base: CFrame, phase: number }
local floaters: { [Model]: Floater } = {}

local function addFloater(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local model = inst :: Model
	local phase = model:GetAttribute("Phase")
	floaters[model] = {
		model = model,
		base = model:GetPivot(),
		phase = if type(phase) == "number" then phase else math.random() * math.pi * 2,
	}
	if model:GetAttribute("Sparkle") and model.PrimaryPart then
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Rate = 3
		sparkle.Lifetime = NumberRange.new(0.8, 1.4)
		sparkle.Speed = NumberRange.new(0.5, 1.5)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Size = NumberSequence.new(0.6, 0)
		sparkle.LightEmission = 1
		sparkle.Color = ColorSequence.new(model.PrimaryPart.Color)
		sparkle.Parent = model.PrimaryPart
	end
end

local function bob()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local t = os.clock()
	for model, f in floaters do
		if not model.Parent then
			floaters[model] = nil
		elseif (f.base.Position - eye).Magnitude < BOB_RANGE then
			local y = math.sin(t * 0.9 + f.phase) * 0.9
			local x = math.sin(t * 0.37 + f.phase * 1.7) * 0.6
			model:PivotTo(
				f.base * CFrame.new(x, y, 0) * CFrame.Angles(0, 0, math.sin(t * 0.6 + f.phase) * 0.06)
			)
		end
	end
end

local function putAway(slot: number)
	local remote = Remotes.get("PlaceDecor") :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, slot, nil)
	if ok and type(result) == "table" and result.ok then
		SoundController.play("poof")
		HudController.showFeedback("Put away. You can place it again from My Island.", UiKit.Colors.Sky)
	else
		HudController.showFeedback("One moment...")
	end
end

-- Adds this player's own prompt to one decor slot model.
local function addPrompt(slot: Model)
	if slot:GetAttribute("OwnerUserId") ~= player.UserId then
		return
	end
	local n = slot:GetAttribute("Slot")
	local anchor = slot.PrimaryPart
	if type(n) ~= "number" or not anchor or anchor:FindFirstChild("DecorPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DecorPrompt"
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 9
	prompt.HoldDuration = 0
	local itemName = slot:GetAttribute("ItemName")
	if type(itemName) == "string" then
		prompt.ActionText = "Put away"
		prompt.ObjectText = itemName
		prompt.Triggered:Connect(function()
			putAway(n)
		end)
	else
		prompt.ActionText = "Decorate"
		prompt.ObjectText = "Spot " .. n
		prompt.Triggered:Connect(function()
			IslandUI.openDecor(n)
		end)
	end
	prompt.Parent = anchor
end

local function watchHomes(homes: Instance)
	local function consider(inst: Instance)
		-- a slot's parts can stream in after the slot itself, so a part arriving counts too
		local slot = if inst:IsA("BasePart") then inst.Parent else inst
		if
			slot
			and slot:IsA("Model")
			and slot.Name:match("^Slot_%d+$")
			and slot.Parent
			and slot.Parent.Name == "IslandDecor"
		then
			addPrompt(slot)
		end
	end
	homes.DescendantAdded:Connect(consider)
	for _, inst in homes:GetDescendants() do
		consider(inst)
	end
end

function IslandLifeController.start()
	CollectionService:GetInstanceAddedSignal("FloatingCloud"):Connect(addFloater)
	CollectionService:GetInstanceRemovedSignal("FloatingCloud"):Connect(function(inst)
		if inst:IsA("Model") then
			floaters[inst] = nil
		end
	end)
	for _, inst in CollectionService:GetTagged("FloatingCloud") do
		addFloater(inst)
	end
	RunService.RenderStepped:Connect(bob)
	task.spawn(function()
		local world = Workspace:WaitForChild("World")
		watchHomes(world:WaitForChild("Homes"))
	end)
end

return IslandLifeController

--!strict
-- The critter hunt on the client (D25 slice B, PLAN.md section 20). Walking up
-- to a hidden critter asks the server to find it; on success it hops, a heart
-- pops, and it goes into the Sticker Page. Critters already found wear a small
-- check, for this player only. Nearby critters still hiding hop now and then,
-- so younger players can spot them. Display and input only: the server pays.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Critters = require(Shared:WaitForChild("Critters"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CritterConfig = require(Shared.Config:WaitForChild("CritterConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local HudController = require(script.Parent:WaitForChild("HudController"))
local EffectsController = require(script.Parent:WaitForChild("EffectsController"))

local CritterController = {}

local cfg = CritterConfig :: any
local TAG = "Critter"
local PINK = Color3.fromRGB(255, 120, 170)
local GOOD = Color3.fromRGB(255, 226, 120)
local HOP_TIME = 0.45
local HOP_HEIGHT = 1.6
local IDLE_RANGE = 40 -- hiding critters this close hop now and then
local IDLE_CHANCE = 0.02 -- per check, about one hop every 7 seconds each
local RETRY = { too_far = true, cooldown = true, not_ready = true, no_character = true }

local player = Players.LocalPlayer
local tracked: { [Model]: boolean } = {}
local armed: { [Model]: boolean } = {}
local hopping: { [Model]: boolean } = {}
local found: { [string]: boolean } = {}
local busy = false

local function hop(model: Model)
	if hopping[model] then
		return
	end
	hopping[model] = true
	local base = model:GetPivot()
	task.spawn(function()
		local start = os.clock()
		while model.Parent and os.clock() - start < HOP_TIME do
			local a = (os.clock() - start) / HOP_TIME
			model:PivotTo(base * CFrame.new(0, math.sin(a * math.pi) * HOP_HEIGHT, 0))
			RunService.Heartbeat:Wait()
		end
		if model.Parent then
			model:PivotTo(base)
		end
		hopping[model] = nil
	end)
end

-- the small check over a found critter, seen only by this player
local function mark(model: Model)
	local id = model:GetAttribute("CritterId")
	local part = model.PrimaryPart
	local board = part and part:FindFirstChild("FoundMark")
	local isFound = type(id) == "string" and found[id] == true
	if isFound and part and not board then
		local badge = Instance.new("BillboardGui")
		badge.Name = "FoundMark"
		badge.Size = UDim2.fromOffset(40, 40)
		badge.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
		badge.MaxDistance = 60
		badge.LightInfluence = 0
		badge.AlwaysOnTop = true -- never hidden behind the critter's hiding spot (D27 S2b)
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.FredokaOne
		text.TextScaled = true
		text.TextColor3 = Color3.fromRGB(120, 210, 120)
		text.TextStrokeTransparency = 0.2
		text.Text = "✓"
		text.Parent = badge
		badge.Parent = part
	elseif not isFound and board then
		board:Destroy()
	end
end

local function add(inst: Instance)
	if inst:IsA("Model") then
		tracked[inst] = true
		armed[inst] = true
		mark(inst)
	end
end

local function remove(inst: Instance)
	if inst:IsA("Model") then
		tracked[inst] = nil
		armed[inst] = nil
		hopping[inst] = nil
	end
end

local function celebrate(model: Model, def: any, result: any)
	hop(model)
	local pos = model:GetPivot().Position + Vector3.new(0, 2.5, 0)
	EffectsController.burst(pos, PINK, 24)
	EffectsController.floatText(pos, "❤", PINK)
	local reward = if type(result.reward) == "number" then result.reward else 0
	local line = string.format("You found the %s!", def.displayName)
	if result.islandDone == true then
		local world = WorldConfig.Worlds[def.world]
		local _, total = Critters.count(cfg, found, def.world)
		line = string.format(
			"You found all %d friends on %s!",
			total,
			world and world.displayName or "this island"
		)
	end
	if reward > 0 then
		line ..= string.format(" +%d Sunbeams", reward)
	end
	HudController.showFeedback(line, GOOD, 3)
end

local function tryFind(model: Model)
	local id = model:GetAttribute("CritterId")
	local def = Critters.def(cfg, id)
	if busy or not def then
		armed[model] = true
		return
	end
	busy = true
	local remote = Remotes.get("FindCritter") :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, def.id)
	busy = false
	if not (ok and type(result) == "table") then
		return
	end
	if result.ok then
		found[def.id] = true -- the save view follows; mark now so the check shows at once
		mark(model)
		celebrate(model, def, result)
	elseif result.reason == "already" then
		found[def.id] = true
		mark(model)
	elseif RETRY[result.reason] then
		task.delay(0.6, function()
			if tracked[model] then
				armed[model] = true
			end
		end)
	end
end

function CritterController.start()
	local dataChanged = Remotes.get("DataChanged") :: RemoteEvent
	dataChanged.OnClientEvent:Connect(function(view)
		if type(view) == "table" and type(view.critters) == "table" then
			found = view.critters
			for model in tracked do
				mark(model)
			end
		end
	end)

	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
	for _, inst in CollectionService:GetTagged(TAG) do
		add(inst)
	end

	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since < 0.15 then
			return
		end
		since = 0
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart")) then
			return
		end
		local here = player:GetAttribute("World") or WorldConfig.Hub
		for model in tracked do
			if model:GetAttribute("World") ~= here or not model.PrimaryPart then
				continue
			end
			local id = model:GetAttribute("CritterId")
			local isFound = type(id) == "string" and found[id] == true
			local distance = (root.Position - model:GetPivot().Position).Magnitude
			if distance <= cfg.TouchRange then
				if armed[model] and not isFound then
					armed[model] = false
					task.spawn(tryFind, model)
				end
			elseif distance > cfg.TouchRange + 4 then
				armed[model] = true
				if not isFound and distance <= IDLE_RANGE and math.random() < IDLE_CHANCE then
					hop(model) -- "here I am!"
				end
			end
		end
	end)
end

return CritterController

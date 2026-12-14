--!strict
-- Tow it home, the client side (D31 S4). The server makes the floating cloud
-- and docks it; this says what is happening and, while you tow, draws a soft
-- beam from you to your home pens so you know where to go.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rarity = require(Shared:WaitForChild("Rarity"))
local Sizes = require(Shared:WaitForChild("Sizes"))
local SizeConfig = require(Shared.Config:WaitForChild("SizeConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local RarityConfig = require(Shared.Config:WaitForChild("RarityConfig"))
local TowConfig = require(Shared.Config:WaitForChild("TowConfig"))
local HudConfig = require(Shared.Config:WaitForChild("HudConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local SoundController = require(Controllers:WaitForChild("SoundController"))

local TowController = {}

local player = Players.LocalPlayer
local towing = 0
local beam: Beam
local from: Attachment
local to: Attachment

local SKY = Color3.fromRGB(140, 210, 255)
local MINT = Color3.fromRGB(120, 220, 170)
local REVEAL_DELAY = 1.6 -- let the catch card show first

local function nameOf(cloudType: any, variant: any, tier: any, size: any): (string, Color3)
	local def = (CloudTypes :: any)[cloudType]
	-- D52: "Giant Sunny Cloud"; Little clouds keep their plain name
	local base = Sizes.label(SizeConfig :: any, size, if def then def.displayName else "Cloud")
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
	return table.concat(parts, " "), tierDef.color or SKY
end

local function makeBeam()
	from = Instance.new("Attachment")
	from.Name = "TowGuideFrom"
	from.Position = Vector3.new(0, 1, 0)
	to = Instance.new("Attachment")
	to.Name = "TowGuideTo"
	beam = Instance.new("Beam")
	beam.Name = "TowHomeGuide"
	beam.Attachment0 = from
	beam.Attachment1 = to
	beam.Color = ColorSequence.new(MINT)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.3, 0.55),
		NumberSequenceKeypoint.new(1, 0.3),
	})
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Width0, beam.Width1 = 0.4, 1.4
	beam.Segments = 12
	beam.Enabled = false
end

-- My first open, empty pen pad (or any of mine), to point the beam at.
local function homePad(): BasePart?
	local any: BasePart? = nil
	for _, d in Workspace:GetDescendants() do
		if d.Name == "Pad" and d:IsA("BasePart") and d:GetAttribute("Owner") == player.UserId then
			if d:GetAttribute("Open") and d:GetAttribute("Rate") == nil then
				return d
			end
			any = any or d
		end
	end
	return any
end

local function setGuide(on: boolean)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local pad = on and homePad()
	if not (on and root and pad) then
		beam.Enabled = false
		return
	end
	from.Parent = root
	to.Parent = pad
	to.Position = Vector3.zero
	beam.Parent = root
	beam.Enabled = true
end

local function onFeed(kind: any, a: any, b: any, c: any, d: any, e: any, f: any)
	if kind == "start" then
		towing = if type(d) == "number" then d else towing + 1
		local name, colour = nameOf(a, b, c, f)
		local count = towing
		local max = if type(e) == "number" then e else TowConfig.Max -- D53 Tow Rope
		task.delay(REVEAL_DELAY, function()
			if HudConfig.TowToastEveryCloud or count <= 1 then
				HudController.showFeedback(
					string.format("Take your %s home! (%d/%d)", name, count, max),
					colour,
					3
				)
			end
			setGuide(towing > 0)
		end)
	elseif kind == "waiting" then
		local name = nameOf(a, b, c, f)
		task.delay(REVEAL_DELAY, function()
			HudController.showFeedback(
				string.format("Your rope is full. The %s waits in your collection.", name),
				SKY,
				3
			)
		end)
	elseif kind == "dock" then
		towing = 0
		setGuide(false)
		local slots = if type(a) == "table" then a else {}
		local left = if type(b) == "number" then b else 0
		if #slots > 0 then
			SoundController.play("levelUp")
			local text = if #slots == 1
				then string.format("Home! Your cloud is in pen %d and earning Sunbeams.", slots[1])
				else string.format("Home! %d clouds are in pens and earning Sunbeams.", #slots)
			if left > 0 then
				text ..= string.format(" %d more wait: pens are full.", left)
			end
			HudController.showFeedback(text, MINT, 4)
		elseif left > 0 then
			HudController.showFeedback("Home! Your pens are full. Swap a cloud at a pen.", SKY, 4)
		end
	elseif kind == "count" then
		towing = if type(a) == "number" then a else 0
		setGuide(towing > 0)
	end
end

function TowController.init()
	makeBeam()
end

function TowController.start()
	(Remotes.get("TowFeed") :: RemoteEvent).OnClientEvent:Connect(onFeed)
	-- a respawn makes a new root: move the beam onto it
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		if towing > 0 then
			setGuide(true)
		end
	end)
end

return TowController

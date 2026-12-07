--!strict
-- The first-catch guide (D21): until the player's first catch, a soft beam of
-- light runs from them to the nearest starter cloud (the easy one in front of
-- their home pad), and the hint line says to follow it. Both go away for good
-- once the server reports the player's first catch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Guide = require(Shared:WaitForChild("Guide"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Controllers = script.Parent
local CloudVisualController = require(Controllers:WaitForChild("CloudVisualController"))

local GuideController = {}

local player = Players.LocalPlayer
local done = false
local beam: Beam
local fromAttachment: Attachment
local toAttachment: Attachment

local SUN = Color3.fromRGB(255, 214, 110)

local function makeBeam()
	fromAttachment = Instance.new("Attachment")
	fromAttachment.Name = "GuideFrom"
	toAttachment = Instance.new("Attachment")
	toAttachment.Name = "GuideTo"
	beam = Instance.new("Beam")
	beam.Name = "FirstCatchGuide"
	beam.Attachment0 = fromAttachment
	beam.Attachment1 = toAttachment
	beam.Color = ColorSequence.new(SUN)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(0.3, 0.45),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Width0 = 0.4
	beam.Width1 = 1.6
	beam.Segments = 12
	beam.Enabled = false
end

-- Starter clouds this client can see, as Guide candidates.
local function starters(): { Guide.Candidate }
	local list = {}
	for _, id in CloudVisualController.ids() do
		local model = CloudVisualController.modelOf(id)
		local pos = CloudVisualController.positionOf(id)
		if model and pos and CloudVisualController.isVisible(id) then
			table.insert(
				list,
				{ id = id, position = pos, isStarter = model:GetAttribute("IsStarter") == true }
			)
		end
	end
	return list
end

local function hide()
	beam.Enabled = false
	beam.Parent = nil
end

local function update()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		hide()
		return
	end
	local pick = Guide.pickStarter(root.Position, starters())
	local model = pick and CloudVisualController.modelOf(pick.id)
	local target = model and model.PrimaryPart
	if not target then
		hide()
		return
	end
	if fromAttachment.Parent ~= root then
		fromAttachment.Parent = root
		fromAttachment.Position = Vector3.new(0, 1, 0) -- chest height
	end
	if toAttachment.Parent ~= target then
		toAttachment.Parent = target
	end
	beam.Parent = root
	beam.Enabled = true
end

local function finish()
	done = true
	hide()
	fromAttachment:Destroy()
	toAttachment:Destroy()
	beam:Destroy()
end

-- True until the player's first catch.
function GuideController.isGuiding(): boolean
	return not done
end

function GuideController.init()
	makeBeam()
end

function GuideController.start()
	local feed = Remotes.get("CatchFeed") :: RemoteEvent
	feed.OnClientEvent:Connect(function(userId: any)
		if userId == player.UserId and not done then
			finish()
		end
	end)
	while not done do
		update()
		task.wait(0.25)
	end
end

return GuideController

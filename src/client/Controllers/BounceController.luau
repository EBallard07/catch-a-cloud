--!strict
-- Bounce clouds (D26, PLAN.md section 21): springy cloud pads that lift the
-- player up to a higher small island. Client only: the client owns its
-- character's physics, so the bounce is set here, capped in height and spaced
-- by a cooldown. It stores nothing and pays nothing (Codex review).
--
-- A bounce pad is any part tagged "Bounce" (tools/BuildWorlds.luau tags
-- them), with a number attribute BounceHeight in studs.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared:WaitForChild("Worlds"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local BounceController = {}

local SQUISH = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true)

local player = Players.LocalPlayer
local lastBounce = -math.huge
local watched: { [BasePart]: RBXScriptConnection } = {}

local function bounce(pad: BasePart, hit: BasePart)
	local character = player.Character
	if not (character and hit:IsDescendantOf(character)) then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return
	end
	-- only from on top, so brushing the side of a pad does nothing
	local top = pad.Position.Y + pad.Size.Y / 2
	if root.Position.Y < top then
		return
	end
	local now = os.clock()
	if now - lastBounce < WorldConfig.BounceCooldown then
		return
	end
	lastBounce = now
	local up =
		Worlds.bounceSpeed(pad:GetAttribute("BounceHeight"), Workspace.Gravity, WorldConfig.BounceMaxHeight)
	local v = root.AssemblyLinearVelocity
	-- straight up, keeping only a little of the run so the jump stays on the world
	root.AssemblyLinearVelocity = Vector3.new(v.X * 0.5, up, v.Z * 0.5)
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	-- a quick squish, seen only by this player
	local size = pad.Size
	TweenService:Create(pad, SQUISH, { Size = Vector3.new(size.X * 1.08, size.Y * 0.7, size.Z * 1.08) })
		:Play()
end

local function watch(instance: Instance)
	if not instance:IsA("BasePart") or watched[instance] then
		return
	end
	local pad = instance :: BasePart
	watched[pad] = pad.Touched:Connect(function(hit)
		bounce(pad, hit)
	end)
end

local function unwatch(instance: Instance)
	local connection = watched[instance :: BasePart]
	if connection then
		connection:Disconnect()
		watched[instance :: BasePart] = nil
	end
end

function BounceController.start()
	-- pads stream in and out with their world
	CollectionService:GetInstanceAddedSignal("Bounce"):Connect(watch)
	CollectionService:GetInstanceRemovedSignal("Bounce"):Connect(unwatch)
	for _, pad in CollectionService:GetTagged("Bounce") do
		watch(pad)
	end
end

return BounceController

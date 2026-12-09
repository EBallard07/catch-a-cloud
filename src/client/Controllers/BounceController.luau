--!strict
-- Bounce clouds (D26, PLAN.md section 21): springy cloud pads that lift the
-- player up to a higher small island. Client only: the client owns its
-- character's physics, so the bounce is set here, capped in height and spaced
-- by a cooldown. It stores nothing and pays nothing (Codex review).
--
-- A bounce pad is any part tagged "Bounce" (tools/BuildWorlds.luau tags
-- them), with a number attribute BounceHeight in studs.
--
-- Jelly cubes (D30, Candy Sky; PlayService builds them) are bounce pads with
-- `Jelly`, `Note`, `Rise` and `Aim` (a world point): the launch rises `Rise`
-- studs and is aimed to land on `Aim` (the next cube or the wafer), so a
-- child climbs without having to steer. The cube squashes and plays its note;
-- with sound off the climb works just the same.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared:WaitForChild("Worlds"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local Play = require(Shared:WaitForChild("Play"))

local SoundController = require(script.Parent:WaitForChild("SoundController"))

local BounceController = {}

local SQUISH = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true)
local WOBBLE = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, true)

local player = Players.LocalPlayer
local lastBounce = -math.huge
local watched: { [BasePart]: RBXScriptConnection } = {}
local squishing: { [BasePart]: boolean } = {}
-- a jelly jump in flight: the Humanoid brakes sideways speed in the air when
-- there is no input, so the aimed speed is held until the jump lands, the
-- child steers, or the flight time is up
local carry: { vx: number, vz: number, from: number, untilTime: number }? = nil
local JELLY_COOLDOWN = 0.3 -- seconds: one bounce per landing on a jelly cube
local LIFTOFF = 0.15 -- seconds before a landing counts (it starts on the cube)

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
	-- only from on top, so brushing the side of a pad does nothing; the half
	-- height is measured in world space (a pad is often a cylinder on its side,
	-- whose Size.Y is its diameter)
	local cf, s = pad.CFrame, pad.Size
	local halfHeight = (
		math.abs(cf.RightVector.Y) * s.X
		+ math.abs(cf.UpVector.Y) * s.Y
		+ math.abs(cf.LookVector.Y) * s.Z
	) / 2
	if root.Position.Y < pad.Position.Y + halfHeight then
		return
	end
	local now = os.clock()
	-- a jelly hop to the next cube is quicker than the plain pad cooldown, so
	-- jelly only waits long enough for one landing to bounce once
	local wait = if pad:GetAttribute("Jelly") then JELLY_COOLDOWN else WorldConfig.BounceCooldown
	if now - lastBounce < wait then
		return
	end
	lastBounce = now
	local up =
		Worlds.bounceSpeed(pad:GetAttribute("BounceHeight"), Workspace.Gravity, WorldConfig.BounceMaxHeight)
	local v = root.AssemblyLinearVelocity
	-- straight up, keeping only a little of the run so the jump stays on the world
	local vx, vz = v.X * 0.5, v.Z * 0.5
	local aim = pad:GetAttribute("Aim")
	local rise = pad:GetAttribute("Rise")
	if pad:GetAttribute("Jelly") and typeof(aim) == "Vector3" and type(rise) == "number" then
		local g = Workspace.Gravity
		local jellyUp = Play.upFor(math.min(rise, WorldConfig.BounceMaxHeight), g)
		local feet = root.Position.Y - (humanoid.HipHeight + root.Size.Y / 2)
		local ax, az, flight =
			Play.aim(root.Position.X, feet, root.Position.Z, aim.X, aim.Y, aim.Z, jellyUp, g)
		if ax and az and flight then
			up, vx, vz = jellyUp, ax, az
			carry = { vx = ax, vz = az, from = now, untilTime = now + flight }
		end
	end
	root.AssemblyLinearVelocity = Vector3.new(vx, up, vz)
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	local note = pad:GetAttribute("Note")
	if type(note) == "number" then
		SoundController.playNote("star", note)
	end
	if pad:GetAttribute("Jelly") then
		-- jelly squashes wide and springs back, seen only by this player
		if not squishing[pad] then
			squishing[pad] = true
			local size = pad.Size
			local base = pad.CFrame
			local squat = Vector3.new(size.X * 1.12, size.Y * 0.78, size.Z * 1.12)
			local tween = TweenService:Create(pad, WOBBLE, {
				Size = squat,
				CFrame = base - Vector3.new(0, (size.Y - squat.Y) / 2, 0),
			})
			tween.Completed:Once(function()
				pad.Size = size
				pad.CFrame = base
				squishing[pad] = nil
			end)
			tween:Play()
		end
		return
	end
	-- a quick dip along the pad, seen only by this player (it springs back)
	if not squishing[pad] then
		squishing[pad] = true
		local base = pad.CFrame
		local tween = TweenService:Create(pad, SQUISH, { CFrame = base - Vector3.new(0, 0.4, 0) })
		tween.Completed:Once(function()
			pad.CFrame = base
			squishing[pad] = nil
		end)
		tween:Play()
	end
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

-- The Candy Sky wafer (D30): landing on it at the top of the climb plays the
-- high note once per arrival.
local lastGoal = -math.huge
local function watchGoal(instance: Instance)
	if not instance:IsA("BasePart") or watched[instance] then
		return
	end
	local goal = instance :: BasePart
	watched[goal] = goal.Touched:Connect(function(hit)
		local character = player.Character
		if not (character and hit:IsDescendantOf(character)) then
			return
		end
		local now = os.clock()
		if now - lastGoal < 3 then
			return
		end
		lastGoal = now
		local note = goal:GetAttribute("Note")
		SoundController.playNote("star", if type(note) == "number" then note else 2)
		SoundController.play("levelUp", 0.6)
	end)
end

-- holds an aimed jelly jump's sideways speed until it lands (see `carry`)
local function holdCarry()
	local c = carry
	if not c then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not (root and root:IsA("BasePart") and humanoid)
		or os.clock() >= c.untilTime
		or humanoid.MoveDirection.Magnitude > 0.1 -- the child steers: let them
		or (os.clock() - c.from > LIFTOFF and humanoid.FloorMaterial ~= Enum.Material.Air) -- landed
	then
		carry = nil
		return
	end
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(c.vx, v.Y, c.vz)
end

function BounceController.start()
	RunService.Heartbeat:Connect(holdCarry)
	CollectionService:GetInstanceAddedSignal("JellyGoal"):Connect(watchGoal)
	CollectionService:GetInstanceRemovedSignal("JellyGoal"):Connect(unwatch)
	for _, goal in CollectionService:GetTagged("JellyGoal") do
		watchGoal(goal)
	end
	-- pads stream in and out with their world
	CollectionService:GetInstanceAddedSignal("Bounce"):Connect(watch)
	CollectionService:GetInstanceRemovedSignal("Bounce"):Connect(unwatch)
	for _, pad in CollectionService:GetTagged("Bounce") do
		watch(pad)
	end
end

return BounceController

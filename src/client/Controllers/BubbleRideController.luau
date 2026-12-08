--!strict
-- The Bubble Bay bubble ride (D30, PLAN.md section 25). A "Ride" prompt on
-- the dock bubble (tagged "BubbleDock" by PlayService) floats the player one
-- loop over the lily pads and back to the dock. A big Pop button (and E,
-- Space or the gamepad's A) pops the bubble: the rider hops down onto the
-- nearest lily pad. The client owns its character's physics, so the ride is
-- driven here; the server only marks the rider (player attribute
-- "BubbleRide") so every client draws their bubble. The ride ends cleanly on
-- a pop, at the dock, on death or respawn, or if the character is moved away
-- (a portal trip). Nothing is saved or paid.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Play = require(Shared:WaitForChild("Play"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))

local HudController = require(script.Parent:WaitForChild("HudController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local BubbleRideController = {}

local player = Players.LocalPlayer
local POP_ACTION = "PopBubble"
local MOVED_AWAY = 20 -- studs off the path in one step: something else moved us
local HOP_RISE = 6 -- studs the pop hop rises

type Riding = {
	ride: Play.Ride,
	t: number,
	root: BasePart,
	humanoid: Humanoid,
	lift: number,
	bubble: Part,
	last: Vector3,
	conns: { RBXScriptConnection },
}

local riding: Riding? = nil
-- the pop hop in flight: the Humanoid brakes sideways speed in the air, so the
-- aimed speed is held until it lands or the child steers (as jelly cubes do)
local hop: { root: BasePart, humanoid: Humanoid, vx: number, vz: number, from: number, untilTime: number }? =
	nil
local popButton: TextButton
local others: { [Player]: Part } = {}
local remote: RemoteEvent

local function bubblePart(size: number): Part
	local b = Instance.new("Part")
	b.Name = "RideBubble"
	b.Shape = Enum.PartType.Ball
	b.Size = Vector3.one * size
	b.Anchored = true
	b.CanCollide = false
	b.CanQuery = false
	b.CanTouch = false
	b.CastShadow = false
	b.Material = Enum.Material.Glass
	b.Color = Color3.fromRGB(170, 235, 255)
	b.Transparency = 0.6
	b.Parent = Workspace
	return b
end

local function rideFrom(dock: BasePart): Play.Ride?
	local centre = dock:GetAttribute("RideCentre")
	if typeof(centre) ~= "Vector3" then
		return nil
	end
	return {
		cx = centre.X,
		cy = centre.Y,
		cz = centre.Z,
		radius = dock:GetAttribute("RideRadius") :: number,
		height = dock:GetAttribute("RideHeight") :: number,
		seconds = dock:GetAttribute("RideSeconds") :: number,
		rise = dock:GetAttribute("RideRise") :: number,
		startAngle = dock:GetAttribute("RideStart") :: number,
	}
end

-- Ends the ride. `how`: "pop" hops onto the nearest lily pad, "dock" sets the
-- rider down at the dock, "lost" just lets go (death, respawn, a portal).
local function stop(how: "pop" | "dock" | "lost")
	local r = riding
	if not r then
		return
	end
	riding = nil
	for _, c in r.conns do
		c:Disconnect()
	end
	r.bubble:Destroy()
	popButton.Visible = false
	ContextActionService:UnbindAction(POP_ACTION)
	remote:FireServer(false)
	if how == "lost" or not r.root.Parent or r.humanoid.Health <= 0 then
		r.humanoid.PlatformStand = false
		return
	end
	r.humanoid.PlatformStand = false
	if how == "dock" then
		local x, y, z = Play.ridePoint(r.ride, r.ride.seconds)
		r.root.CFrame = CFrame.new(x, y + r.lift, z) * r.root.CFrame.Rotation
		r.root.AssemblyLinearVelocity = Vector3.zero
		r.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		return
	end
	-- pop: a little hop that comes down on the nearest lily pad
	SoundController.play("poof", 1)
	local points, tops = {}, {}
	for _, pad in CollectionService:GetTagged("LilyPad") do
		if pad:IsA("BasePart") then
			table.insert(points, { pad.Position.X, pad.Position.Z })
			table.insert(tops, pad.Position + Vector3.new(0, 0.3, 0))
		end
	end
	local pos = r.root.Position
	local g = Workspace.Gravity
	local up = Play.upFor(HOP_RISE, g)
	local i = Play.nearest(points, pos.X, pos.Z)
	local vx, vz = 0, 0
	if i then
		local feet = pos.Y - r.lift
		local ax, az, flight = Play.aim(pos.X, feet, pos.Z, tops[i].X, tops[i].Y, tops[i].Z, up, g)
		if ax and az and flight then
			vx, vz = ax, az
			local now = os.clock()
			hop = {
				root = r.root,
				humanoid = r.humanoid,
				vx = ax,
				vz = az,
				from = now,
				untilTime = now + flight,
			}
		end
	end
	r.root.AssemblyLinearVelocity = Vector3.new(vx, up, vz)
	r.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
end

local function holdHop()
	local h = hop
	if not h then
		return
	end
	local now = os.clock()
	if
		not h.root.Parent
		or now >= h.untilTime
		or h.humanoid.MoveDirection.Magnitude > 0.1
		or (now - h.from > 0.15 and h.humanoid.FloorMaterial ~= Enum.Material.Air)
	then
		hop = nil
		return
	end
	local v = h.root.AssemblyLinearVelocity
	h.root.AssemblyLinearVelocity = Vector3.new(h.vx, v.Y, h.vz)
end

local function step(dt: number)
	holdHop()
	local r = riding
	if not r then
		return
	end
	if not r.root.Parent or r.humanoid.Health <= 0 then
		stop("lost")
		return
	end
	if (r.root.Position - r.last).Magnitude > MOVED_AWAY then
		stop("lost") -- a portal or the server moved the character
		return
	end
	r.t += dt
	local x, y, z, done = Play.ridePoint(r.ride, r.t)
	if done then
		stop("dock")
		return
	end
	-- face along the loop
	local nx, _, nz = Play.ridePoint(r.ride, r.t + 0.2)
	local here = Vector3.new(x, y + r.lift, z)
	local ahead = Vector3.new(nx, y + r.lift, nz)
	local cf = if (ahead - here).Magnitude > 0.01 then CFrame.lookAt(here, ahead) else CFrame.new(here)
	r.root.CFrame = cf
	r.root.AssemblyLinearVelocity = Vector3.zero
	r.root.AssemblyAngularVelocity = Vector3.zero
	r.last = here
	r.bubble.CFrame = CFrame.new(here)
end

local function board(dock: BasePart)
	if riding then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return
	end
	local ride = rideFrom(dock)
	if not ride then
		return
	end
	local lift = humanoid.HipHeight + root.Size.Y / 2
	local x, y, z = Play.ridePoint(ride, 0)
	local start = Vector3.new(x, y + lift, z)
	local r: Riding = {
		ride = ride,
		t = 0,
		root = root,
		humanoid = humanoid,
		lift = lift,
		bubble = bubblePart(math.max(dock.Size.X, 7)),
		last = start,
		conns = {},
	}
	riding = r
	humanoid.PlatformStand = true
	root.CFrame = CFrame.new(start) * root.CFrame.Rotation
	remote:FireServer(true)
	SoundController.play("swish", 0.8)
	table.insert(
		r.conns,
		humanoid.Died:Connect(function()
			stop("lost")
		end)
	)
	table.insert(
		r.conns,
		player.CharacterRemoving:Connect(function()
			stop("lost")
		end)
	)
	popButton.Visible = true
	ContextActionService:BindActionAtPriority(
		POP_ACTION,
		function(_, state)
			if state == Enum.UserInputState.Begin then
				stop("pop")
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.E,
		Enum.KeyCode.Space,
		Enum.KeyCode.ButtonA
	)
end

local function addDock(instance: Instance)
	if not instance:IsA("BasePart") or instance:FindFirstChild("RidePrompt") then
		return
	end
	local dock = instance :: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RidePrompt"
	prompt.ActionText = "Ride"
	prompt.ObjectText = "Bubble"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = dock
	prompt.Triggered:Connect(function()
		board(dock)
	end)
end

-- every other rider gets a bubble round them on this screen
local function drawOthers()
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local character = other.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local on = other:GetAttribute("BubbleRide") == true and root ~= nil and root:IsA("BasePart")
			local bubble = others[other]
			if on and root then
				if not bubble then
					bubble = bubblePart(8)
					others[other] = bubble
				end
				(bubble :: Part).CFrame = CFrame.new((root :: BasePart).Position)
			elseif bubble then
				bubble:Destroy()
				others[other] = nil
			end
		end
	end
	for other, bubble in others do
		if other.Parent == nil then
			bubble:Destroy()
			others[other] = nil
		end
	end
end

local function buildButton()
	popButton = Instance.new("TextButton")
	popButton.Name = "PopButton"
	-- the lower middle of the screen: clear of the Catch stack and the touch
	-- jump button at the bottom right, even on a narrow portrait phone
	popButton.AnchorPoint = Vector2.new(0.5, 0.5)
	popButton.Position = UDim2.fromScale(0.5, 0.68)
	popButton.Size = UDim2.fromOffset(170, 84)
	popButton.Text = "Pop!"
	popButton.TextSize = 36
	popButton.Visible = false
	popButton.ZIndex = 20
	popButton.Parent = HudController.getGui()
	UiKit.skinButton(popButton, UiKit.Colors.Sky)
	popButton.Activated:Connect(function()
		stop("pop")
	end)
end

function BubbleRideController.start()
	remote = Remotes.get("BubbleRide") :: RemoteEvent
	buildButton()
	CollectionService:GetInstanceAddedSignal("BubbleDock"):Connect(addDock)
	for _, dock in CollectionService:GetTagged("BubbleDock") do
		addDock(dock)
	end
	RunService.Heartbeat:Connect(function(dt)
		step(dt)
		drawOthers()
	end)
end

return BubbleRideController

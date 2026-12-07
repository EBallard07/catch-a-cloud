--!strict
-- Animates server-created clouds locally from their seed (CloudPath), hides
-- clouds this player just caught, and shows the latest catch following them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloudPath = require(Shared:WaitForChild("CloudPath"))

local CloudVisualController = {}

type Tracked = {
	model: Model,
	params: CloudPath.PathParams,
	home: Vector3,
	spawnTime: number,
	hiddenUntil: number,
}

local tracked: { [string]: Tracked } = {}
local follower: Model? = nil
local player = Players.LocalPlayer

local function setVisible(model: Model, visible: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if visible then 0 else 1
		elseif d:IsA("PointLight") then
			d.Enabled = visible
		end
	end
end

local function track(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local id = model:GetAttribute("CloudId")
	local seed = model:GetAttribute("Seed")
	local home = model:GetAttribute("Home")
	local spawnTime = model:GetAttribute("SpawnTime")
	local radius = model:GetAttribute("DriftRadius")
	local speed = model:GetAttribute("DriftSpeed")
	if
		type(id) ~= "string"
		or type(seed) ~= "number"
		or typeof(home) ~= "Vector3"
		or type(spawnTime) ~= "number"
		or type(radius) ~= "number"
		or type(speed) ~= "number"
	then
		return
	end
	tracked[id] = {
		model = model,
		params = CloudPath.params(seed, radius, speed),
		home = home :: Vector3,
		spawnTime = spawnTime,
		hiddenUntil = 0,
	}
end

function CloudVisualController.positionOf(id: string): Vector3?
	local t = tracked[id]
	if not t then
		return nil
	end
	local elapsed = Workspace:GetServerTimeNow() - t.spawnTime
	local x, y, z = CloudPath.position(t.params, t.home.X, t.home.Y, t.home.Z, elapsed)
	return Vector3.new(x, y, z)
end

function CloudVisualController.isVisible(id: string): boolean
	local t = tracked[id]
	return t ~= nil and Workspace:GetServerTimeNow() >= t.hiddenUntil
end

function CloudVisualController.ids(): { string }
	local list = {}
	for id in tracked do
		table.insert(list, id)
	end
	return list
end

-- The cloud's model on this client, if it is tracked.
function CloudVisualController.modelOf(id: string): Model?
	local t = tracked[id]
	return if t then t.model else nil
end

-- Which cloud (if any) does this part belong to?
function CloudVisualController.idFromPart(part: Instance): string?
	local model = part:FindFirstAncestorOfClass("Model")
	local id = model and model:GetAttribute("CloudId")
	return if type(id) == "string" then id else nil
end

-- Called after a successful catch: hide the roaming cloud for this player and
-- show a small copy following their character ("bring it home").
function CloudVisualController.onCaught(id: string, hideSeconds: number)
	local t = tracked[id]
	if not t then
		return
	end
	t.hiddenUntil = Workspace:GetServerTimeNow() + hideSeconds
	setVisible(t.model, false)
	if follower then
		follower:Destroy()
	end
	local copy = t.model:Clone()
	copy.Name = "FollowerCloud"
	for attr in copy:GetAttributes() do
		copy:SetAttribute(attr, nil)
	end
	copy:ScaleTo(0.5)
	setVisible(copy, true)
	copy.Parent = Workspace
	follower = copy
end

function CloudVisualController.start()
	local folder = Workspace:WaitForChild("Clouds")
	folder.ChildAdded:Connect(track)
	for _, child in folder:GetChildren() do
		track(child)
	end
	folder.ChildRemoved:Connect(function(child)
		local id = child:GetAttribute("CloudId")
		if type(id) == "string" then
			tracked[id] = nil
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local serverNow = Workspace:GetServerTimeNow()
		for id, t in tracked do
			if t.hiddenUntil > 0 and serverNow >= t.hiddenUntil then
				t.hiddenUntil = 0
				setVisible(t.model, true)
			end
			local pos = CloudVisualController.positionOf(id)
			if pos then
				t.model:PivotTo(
					CFrame.new(pos) * CFrame.Angles(0, math.sin(serverNow * 0.3 + t.params.px) * 0.4, 0)
				)
			end
		end
		-- follower floats behind and above the character
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if follower and root then
			local goal = root.CFrame * CFrame.new(2.5, 3 + math.sin(serverNow * 2) * 0.4, 4)
			local current = follower:GetPivot()
			follower:PivotTo(current:Lerp(goal, math.clamp(dt * 6, 0, 1)))
		end
	end)
end

return CloudVisualController

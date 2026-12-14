--!strict
-- Cloud sizes on screen (D52) and Cloud Sense (D53).
-- Every cloud bigger than Little wears a small name tag ("Giant") that shows
-- when the player is close; Giant and King clouds also give off a soft light
-- so they read from far away. With the Cloud Sense upgrade, Big, Giant and
-- King clouds get a ring marker that shows through scenery up to the
-- upgrade's range. Display only: the server sets each cloud's "Size".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local Sizes = require(Shared:WaitForChild("Sizes"))
local SizeConfig = require(Shared.Config:WaitForChild("SizeConfig"))
local UpgradeConfig = require(Shared.Config:WaitForChild("UpgradeConfig"))

local ViewStore = require(script.Parent:WaitForChild("ViewStore"))

local CloudSizeController = {}

local cfg = SizeConfig :: any
local TAG_DISTANCE = 80 -- studs: the size tag shows this close
local SENSE_FROM = "Big" -- Cloud Sense marks this size and up
local COLOURS: { [string]: Color3 } = {
	Fluffy = Color3.fromRGB(190, 220, 255),
	Big = Color3.fromRGB(150, 235, 200),
	Giant = Color3.fromRGB(255, 205, 90),
	King = Color3.fromRGB(255, 150, 200),
}
local INK = Color3.fromRGB(60, 64, 90)

local markers: { [Model]: BillboardGui } = {} -- Cloud Sense rings, by cloud
local senseRange = 0

local function bodyOf(model: Model): BasePart?
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

local function tagFor(model: Model, body: BasePart, size: string, def: any)
	local colour = COLOURS[size] or Color3.new(1, 1, 1)
	local tag = Instance.new("BillboardGui")
	tag.Name = "SizeTag"
	tag.Adornee = body
	tag.Size = UDim2.fromOffset(110, 28)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 4 * def.scale, 0)
	tag.MaxDistance = TAG_DISTANCE
	tag.LightInfluence = 0
	tag.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = colour
	label.BackgroundTransparency = 0.1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = INK
	label.Text = def.displayName
	label.Parent = tag
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = label
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 3)
	pad.PaddingBottom = UDim.new(0, 3)
	pad.Parent = label
	tag.Parent = model
	if def.glow then
		local light = Instance.new("PointLight")
		light.Name = "SizeGlow"
		light.Color = colour
		light.Range = 10 + 4 * def.scale
		light.Brightness = 1.2
		light.Shadows = false
		light.Parent = body
	end
end

local function markerFor(model: Model, body: BasePart, size: string): BillboardGui
	local colour = COLOURS[size] or Color3.new(1, 1, 1)
	local ring = Instance.new("BillboardGui")
	ring.Name = "SenseMarker"
	ring.Adornee = body
	ring.Size = UDim2.fromOffset(34, 34)
	ring.AlwaysOnTop = true
	ring.LightInfluence = 0
	ring.ResetOnSpawn = false
	local circle = Instance.new("Frame")
	circle.Size = UDim2.fromScale(1, 1)
	circle.BackgroundTransparency = 1
	circle.Parent = ring
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = circle
	local stroke = Instance.new("UIStroke")
	stroke.Color = colour
	stroke.Thickness = if size == "King" then 4 else 3
	stroke.Parent = circle
	ring.MaxDistance = senseRange
	ring.Enabled = senseRange > 0
	ring.Parent = model
	return ring
end

local function decorate(child: Instance)
	if not child:IsA("Model") then
		return
	end
	local model = child :: Model
	local size = model:GetAttribute("Size")
	if not Sizes.isSize(cfg, size) or size == cfg.PlainSize then
		return
	end
	local body = bodyOf(model)
	if not body then
		return
	end
	local def = Sizes.def(cfg, size)
	tagFor(model, body, size :: string, def)
	if Sizes.rank(cfg, size) >= Sizes.rank(cfg, SENSE_FROM) then
		markers[model] = markerFor(model, body, size :: string)
	end
end

local function setSense(level: any)
	local range = Economy.upgradeEffect(UpgradeConfig.sense, level, 0)
	if range == senseRange then
		return
	end
	senseRange = range
	for _, ring in markers do
		ring.MaxDistance = range
		ring.Enabled = range > 0
	end
end

function CloudSizeController.start()
	local folder = Workspace:WaitForChild("Clouds")
	folder.ChildAdded:Connect(decorate)
	for _, child in folder:GetChildren() do
		decorate(child)
	end
	folder.ChildRemoved:Connect(function(child)
		if child:IsA("Model") then
			markers[child :: Model] = nil
		end
	end)
	ViewStore.onChanged(function(view: any)
		if type(view) == "table" and type(view.upgrades) == "table" then
			setSense(view.upgrades.sense)
		end
	end)
end

return CloudSizeController

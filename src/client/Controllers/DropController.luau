--!strict
-- Sun Drops on screen (D24, PLAN.md section 19): glowing orbs that bob on the
-- shared island. Walking into one asks the server to collect it; the server
-- checks and pays, then says "hide" (and later "set" somewhere new). Only this
-- player sees their own drops.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local ActivityConfig = require(Shared.Config:WaitForChild("ActivityConfig"))

local Controllers = script.Parent
local EffectsController = require(Controllers:WaitForChild("EffectsController"))

local DropController = {}

type Shown = { part: Part, base: Vector3, phase: number, pendingAt: number? }

local cfg = ActivityConfig.Drops
local GOLD = Color3.fromRGB(255, 214, 90)
local RETRY_SECONDS = 2 -- show a drop again if the server never answered

local player = Players.LocalPlayer
local folder: Folder
local shown: { [string]: Shown } = {}

local function makePart(): Part
	local part = Instance.new("Part")
	part.Name = "SunDrop"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 1.8
	part.Material = Enum.Material.Neon
	part.Color = GOLD
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 8
	light.Brightness = 1.2
	light.Parent = part
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(GOLD)
	sparkle.LightEmission = 0.6
	sparkle.Rate = 4
	sparkle.Lifetime = NumberRange.new(0.6, 1)
	sparkle.Speed = NumberRange.new(1, 2)
	sparkle.Size = NumberSequence.new(0.35, 0)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Parent = part
	return part
end

local function set(id: string, position: Vector3)
	local entry = shown[id]
	if not entry then
		entry = { part = makePart(), base = position, phase = math.random() * math.pi * 2, pendingAt = nil }
		shown[id] = entry
	end
	entry.base = position
	entry.pendingAt = nil
	entry.part.Transparency = 0
	entry.part.Parent = folder
end

local function hide(id: string, paid: number?)
	local entry = shown[id]
	if not entry then
		return
	end
	if type(paid) == "number" and paid > 0 then
		EffectsController.floatText(entry.part.Position, string.format("+%d Sunbeam", paid), GOLD)
	end
	entry.part.Parent = nil
	entry.pendingAt = nil
end

function DropController.start()
	folder = Instance.new("Folder")
	folder.Name = "SunDrops"
	folder.Parent = Workspace

	local feed = Remotes.get("DropFeed") :: RemoteEvent
	feed.OnClientEvent:Connect(function(kind: any, id: any, value: any)
		if type(id) ~= "string" then
			return
		end
		if kind == "set" and typeof(value) == "Vector3" then
			set(id, value)
		elseif kind == "hide" then
			hide(id, value)
		end
	end)

	local collect = Remotes.get("CollectDrop") :: RemoteEvent
	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local here = if root and root:IsA("BasePart") then root.Position else nil
		for id, entry in shown do
			if entry.part.Parent then
				local y = math.sin(t * 2 + entry.phase) * 0.4
				entry.part.CFrame = CFrame.new(entry.base + Vector3.new(0, y, 0))
					* CFrame.Angles(0, t + entry.phase, 0)
				if entry.pendingAt then
					-- asked already: dim it, and show it again if no answer came
					entry.part.Transparency = 0.6
					if t - entry.pendingAt > RETRY_SECONDS then
						entry.pendingAt = nil
						entry.part.Transparency = 0
					end
				elseif here and (here - entry.base).Magnitude <= cfg.TouchRange then
					entry.pendingAt = t
					collect:FireServer(id)
				end
			end
		end
	end)

	-- the starting set; the server makes it on first ask
	local ok, list = pcall(function()
		return (Remotes.get("GetDrops") :: RemoteFunction):InvokeServer()
	end)
	if ok and type(list) == "table" then
		for id, position in list do
			if type(id) == "string" and typeof(position) == "Vector3" then
				set(id, position)
			end
		end
	end
end

return DropController

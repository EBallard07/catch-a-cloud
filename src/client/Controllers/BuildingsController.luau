--!strict
-- Island building news (D37): the toasts for what the island's buildings did
-- (the Cloud Bridge paid your pens, the Fluff Pond was collected, the Palace
-- chest, the Nursery's cloud, the Telescope's tip, the Weather Vane's warning).
-- Display only: the server did the work.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Buildings = require(Shared:WaitForChild("Buildings"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local BuildingConfig = require(Shared.Config:WaitForChild("BuildingConfig"))

local HudController = require(script.Parent:WaitForChild("HudController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local BuildingsController = {}

local C = UiKit.Colors
local handlers: { [string]: (...any) -> () } = {}

-- Other controllers (the Telescope marker) can listen for one kind.
function BuildingsController.on(kind: string, fn: (...any) -> ())
	handlers[kind] = fn
end

-- Lookout Telescope: a glow on the cloud about to turn Golden or Rainbow
local function showSoon(cloudId: string, variant: string, lead: number)
	local folder = Workspace:FindFirstChild("Clouds")
	local cloud = folder and folder:FindFirstChild("Cloud_" .. cloudId)
	HudController.showFeedback(
		string.format("🔭 Telescope: a cloud near you turns %s in %d seconds!", variant, lead),
		C.Sun,
		4
	)
	if not cloud then
		return
	end
	local glow = Instance.new("Highlight")
	glow.Name = "TelescopeGlow"
	glow.FillTransparency = 0.7
	glow.FillColor = if variant == "Rainbow" then Color3.fromRGB(200, 150, 255) else C.Sun
	glow.OutlineColor = glow.FillColor
	glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	glow.Parent = cloud
	Debris:AddItem(glow, lead + 10)
end

-- Fluff Pond: a count over your own pond and a prompt to collect it
local ponds: { [BasePart]: TextLabel } = {}
local function hookPond(pond: BasePart)
	if ponds[pond] or pond:GetAttribute("PondOwner") ~= Players.LocalPlayer.UserId then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "PondCount"
	board.Size = UDim2.fromOffset(160, 40)
	board.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
	board.MaxDistance = 80
	board.AlwaysOnTop = true
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Parent = board
	UiKit.styleText(label, C.White)
	board.Parent = pond
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Collect fluff"
	prompt.ObjectText = "Fluff Pond"
	prompt.MaxActivationDistance = BuildingConfig.FluffPond.reach
	prompt.RequiresLineOfSight = false
	prompt.Parent = pond
	prompt.Triggered:Connect(function()
		local ok, answer = pcall(function()
			return (Remotes.get("CollectPond") :: RemoteFunction):InvokeServer()
		end)
		if ok and type(answer) == "table" and answer.ok then
			SoundController.play("coin")
			HudController.showFeedback(
				string.format("🌊 Fluff Pond: +%s %d", UiKit.Icons.Fluff, answer.fluff or 0),
				C.Mint
			)
		elseif ok and type(answer) == "table" and answer.reason == "empty" then
			HudController.showFeedback("The pond is still making fluff.", C.Sky)
		end
	end)
	ponds[pond] = label
	pond.Destroying:Connect(function()
		ponds[pond] = nil
	end)
end

local function drawPonds()
	local t = math.floor(Workspace:GetServerTimeNow())
	for pond, label in ponds do
		local since = pond:GetAttribute("PondSince")
		local stock =
			Buildings.pondStock(BuildingConfig.FluffPond, if type(since) == "number" then since else 0, t)
		label.Text = string.format("%s %d / %d", UiKit.Icons.Fluff, stock, BuildingConfig.FluffPond.max)
	end
end

function BuildingsController.start()
	for _, d in Workspace:GetDescendants() do
		if d.Name == "Pond" and d:IsA("BasePart") then
			hookPond(d)
			d:GetAttributeChangedSignal("PondOwner"):Connect(function()
				hookPond(d)
			end)
		end
	end
	Workspace.DescendantAdded:Connect(function(d)
		if d.Name == "Pond" and d:IsA("BasePart") then
			task.defer(hookPond, d)
			d:GetAttributeChangedSignal("PondOwner"):Connect(function()
				hookPond(d)
			end)
		end
	end)
	local acc = 0
	RunService.Heartbeat
		:Connect(function(dt)
			acc += dt
			if acc >= 1 then
				acc = 0
				drawPonds()
			end
		end)(Remotes.get("IslandFeed") :: RemoteEvent).OnClientEvent
		:Connect(function(kind: any, ...)
			if kind == "bridge" then
				local paid = ...
				if type(paid) == "number" then
					HudController.showFeedback(
						string.format("🌉 Cloud Bridge: your pens paid %s %d!", UiKit.Icons.Sunbeams, paid),
						C.Sun,
						3
					)
					SoundController.play("coin")
				end
			end
			if kind == "palace" then
				local gave = ...
				if type(gave) == "table" then
					HudController.showFeedback(
						string.format(
							"🏰 Sky Palace chest: %s %d and %s %d!",
							UiKit.Icons.Sunbeams,
							gave.sunbeams or 0,
							UiKit.Icons.Fluff,
							gave.fluff or 0
						),
						C.Sun,
						5
					)
					SoundController.play("coin")
				end
			elseif kind == "nursery" then
				HudController.showFeedback(
					"🐣 A cloud drifted onto your island from the Nursery! Catch it.",
					C.Mint,
					4
				)
				SoundController.play("star")
			elseif kind == "vane" then
				local seconds = ...
				HudController.showFeedback(
					string.format(
						"🌬️ Weather Vane: a storm gathers over the plaza in %d seconds!",
						tonumber(seconds) or 60
					),
					C.Sky,
					5
				)
			elseif kind == "telescope" then
				local cloudId, variant, lead = ...
				showSoon(tostring(cloudId), tostring(variant), tonumber(lead) or 20)
			end
			local fn = handlers[kind]
			if fn then
				fn(...)
			end
		end)
end

return BuildingsController

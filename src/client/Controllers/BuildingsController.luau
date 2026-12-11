--!strict
-- Island building news (D37): the toasts for what the island's buildings did
-- (the Cloud Bridge paid your pens, the Fluff Pond was collected, the Palace
-- chest, the Nursery's cloud, the Telescope's tip, the Weather Vane's warning).
-- Display only: the server did the work.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))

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

function BuildingsController.start()
	(Remotes.get("IslandFeed") :: RemoteEvent).OnClientEvent:Connect(function(kind: any, ...)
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
		if kind == "nursery" then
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

--!strict
-- Island building news (D37): the toasts for what the island's buildings did
-- (the Cloud Bridge paid your pens, the Fluff Pond was collected, the Palace
-- chest, the Nursery's cloud, the Telescope's tip, the Weather Vane's warning).
-- Display only: the server did the work.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
		local fn = handlers[kind]
		if fn then
			fn(...)
		end
	end)
end

return BuildingsController

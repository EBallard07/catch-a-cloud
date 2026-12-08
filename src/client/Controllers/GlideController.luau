--!strict
-- The Cloud Glider (D28c). The server sets the player's GlideFall attribute
-- (studs per second, negative) while a glider is worn. Tap jump again while
-- falling and you glide: the fall is slowed to GlideFall until you land.
-- Runs on the client because the player's own character physics live here.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GlideController = {}

local player = Players.LocalPlayer
local gliding = false

local function humanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

function GlideController.start()
	UserInputService.JumpRequest:Connect(function()
		local h = humanoid()
		if h and player:GetAttribute("GlideFall") and h:GetState() == Enum.HumanoidStateType.Freefall then
			gliding = true
		end
	end)
	RunService.Heartbeat:Connect(function()
		if not gliding then
			return
		end
		local h = humanoid()
		local fall = player:GetAttribute("GlideFall")
		local root = h and h.RootPart
		if not (h and root and type(fall) == "number") or h:GetState() ~= Enum.HumanoidStateType.Freefall then
			gliding = false
			return
		end
		local v = root.AssemblyLinearVelocity
		if v.Y < fall then
			root.AssemblyLinearVelocity = Vector3.new(v.X, fall, v.Z)
		end
	end)
end

return GlideController

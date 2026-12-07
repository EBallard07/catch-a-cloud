--!strict
-- Arriving home (D21). The server moves the character home after each spawn
-- and after a fall, then sends SentHome. The client owns its character's
-- physics, so it repeats the move here and turns the camera to sit behind the
-- player, facing the starter cloud. Without that, the camera keeps its angle
-- from the shared spawn and ends up inside the home island's tree. After a
-- fall it also fades the screen and closes any open minigame: no death.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local MinigameUI = require(Controllers:WaitForChild("MinigameUI"))

local SpawnController = {}

local player = Players.LocalPlayer
local fade: Frame
local arriveToken = 0

local CAMERA_BACK = 12 -- studs behind the player
local CAMERA_UP = 5 -- studs above the player
local LOOK_AHEAD = 16 -- the starter cloud's distance (CatchConfig.StarterCloudOffset)
local LOOK_UP = 6 -- the starter floats about 5 studs above the player; aim level with it
local FADE_TIME = 0.25

local function tweenFade(transparency: number)
	local tween =
		TweenService:Create(fade, TweenInfo.new(FADE_TIME), { BackgroundTransparency = transparency })
	tween:Play()
	tween.Completed:Wait()
end

-- Waits (up to 2 s) until the default camera follows this character, so the
-- angle set below is not replaced when the camera picks up a new character.
local function waitForCamera(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 2)
	local deadline = os.clock() + 2
	while Workspace.CurrentCamera.CameraSubject ~= humanoid and os.clock() < deadline do
		RunService.RenderStepped:Wait()
	end
	RunService.RenderStepped:Wait()
end

local function onSentHome(target: any, fell: any)
	if typeof(target) ~= "CFrame" then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) then
		return
	end
	arriveToken += 1
	local token = arriveToken

	if fell == true then
		MinigameUI.cancel()
		tweenFade(0)
		if token ~= arriveToken or player.Character ~= character then
			return
		end
	end

	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(target)

	waitForCamera(character)
	if token ~= arriveToken then
		return
	end
	local pos = target.Position
	local look = target.LookVector
	local camera = Workspace.CurrentCamera
	-- aim at where the starter cloud floats (16 studs ahead, a little up), so it
	-- sits mid-screen and not behind the top of the HUD
	camera.CFrame = CFrame.lookAt(
		pos - look * CAMERA_BACK + Vector3.yAxis * CAMERA_UP,
		pos + look * LOOK_AHEAD + Vector3.yAxis * LOOK_UP
	)

	-- always end clear, even if an earlier fall's fade was cut short by a respawn
	if fade.BackgroundTransparency < 1 then
		tweenFade(1)
	end
end

function SpawnController.init()
	-- its own ScreenGui, so the HUD's UIScale can't shrink it and it covers the
	-- whole screen, top bar included
	local gui = Instance.new("ScreenGui")
	gui.Name = "FallFade"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100
	fade = Instance.new("Frame")
	fade.Name = "Fade"
	fade.Size = UDim2.fromScale(1, 1)
	fade.BackgroundColor3 = Color3.fromRGB(255, 250, 238)
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.Active = false
	fade.Parent = gui
	gui.Parent = HudController.getGui().Parent
end

function SpawnController.start()
	local event = Remotes.get("SentHome") :: RemoteEvent
	event.OnClientEvent:Connect(onSentHome)
end

return SpawnController

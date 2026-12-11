--!strict
-- D36: home islands come and go with their owners. A home that was just
-- shown fades in with a sparkle; a home whose owner left fades out before the
-- server takes it away. Display only, on this client; the server decides.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local Controllers = script.Parent
local EffectsController = require(Controllers:WaitForChild("EffectsController"))

local HomeFadeController = {}

local cfg = WorldConfig :: any
local APPEAR_WINDOW = 3 -- seconds after ShownAt that still count as "just shown"
local APPEAR_TIME = 0.8

-- each part's own transparency, kept so a fade can be undone
local original: { [BasePart]: number } = {}

local function eachPart(home: Model, fn: (BasePart) -> ())
	for _, d in home:GetDescendants() do
		-- visible parts, and parts we already faded (their original is kept)
		if d:IsA("BasePart") and (d.Transparency < 1 or original[d] ~= nil) then
			fn(d)
		end
	end
end

local function fadeOut(home: Model)
	local info = TweenInfo.new(cfg.HomeFadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	eachPart(home, function(part)
		if original[part] == nil then
			original[part] = part.Transparency
		end
		TweenService:Create(part, info, { Transparency = 1 }):Play()
	end)
end

local function restore(home: Model)
	for _, d in home:GetDescendants() do
		if d:IsA("BasePart") and original[d] ~= nil then
			d.Transparency = original[d]
			original[d] = nil
		end
	end
end

local function fadeIn(home: Model)
	local info = TweenInfo.new(APPEAR_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, d in home:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			local target = d.Transparency
			d.Transparency = 1
			TweenService:Create(d, info, { Transparency = target }):Play()
		end
	end
	local pivot = home:GetPivot().Position
	EffectsController.burst(pivot + Vector3.new(0, 6, 0), UiKit.Colors.Sun, 40)
end

local function watch(home: Instance)
	if not home:IsA("Model") then
		return
	end
	local shownAt = home:GetAttribute("ShownAt")
	if type(shownAt) == "number" and Workspace:GetServerTimeNow() - shownAt < APPEAR_WINDOW then
		task.defer(fadeIn, home) -- let its parts arrive first
	end
	if home:GetAttribute("Fading") == true then
		fadeOut(home)
	end
	home:GetAttributeChangedSignal("Fading"):Connect(function()
		if home:GetAttribute("Fading") == true then
			fadeOut(home)
		else
			restore(home) -- the owner came straight back
		end
	end)
end

function HomeFadeController.start()
	local homes = Workspace:WaitForChild("World"):WaitForChild("Homes")
	homes.ChildAdded:Connect(watch)
	homes.ChildRemoved:Connect(function(home)
		for _, d in home:GetDescendants() do
			if d:IsA("BasePart") then
				original[d] = nil
			end
		end
	end)
	for _, home in homes:GetChildren() do
		watch(home)
	end
end

return HomeFadeController

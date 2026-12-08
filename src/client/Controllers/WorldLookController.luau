--!strict
-- Each Sky World's own sky (D25, PLAN.md section 20): soft pink candy light in
-- Candy Sky, a starry night in Starry Night, the usual Meadow day everywhere
-- else. Client only, a look and nothing more. It follows the player's "World"
-- attribute, which the server sets on every trip.
--
-- StormController dims Lighting.Brightness, Atmosphere.Density and the base
-- ColorCorrectionEffect and later puts its saved values back, so this never
-- touches those: it uses other properties and its own tint effect, and the two
-- can never undo each other.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local WorldLookController = {}

local SHIFT = TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

type Look = {
	lighting: { [string]: any },
	atmosphere: { [string]: any },
	tint: Color3,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- the Meadow look is read from the place at start, so default.project.json stays its one home
local LOOKS: { [string]: Look } = {
	CandySky = {
		lighting = {
			ClockTime = 16.8,
			Ambient = rgb(150, 116, 140),
			OutdoorAmbient = rgb(176, 136, 168),
			ColorShift_Top = rgb(255, 205, 230),
		},
		atmosphere = { Color = rgb(255, 210, 234), Decay = rgb(255, 186, 220), Haze = 1.6 },
		tint = rgb(255, 232, 244),
	},
	StarryNight = {
		lighting = {
			ClockTime = 0.2, -- after midnight: the built-in sky shows its stars and moon
			Ambient = rgb(96, 102, 150),
			OutdoorAmbient = rgb(118, 124, 178),
			ColorShift_Top = rgb(180, 196, 255),
		},
		atmosphere = { Color = rgb(110, 122, 196), Decay = rgb(84, 92, 170), Haze = 0.6 },
		tint = rgb(232, 236, 255),
	},
}

local base: Look
local tint: ColorCorrectionEffect
local current = ""

local function readBase(atmosphere: Atmosphere?): Look
	local look: Look = { lighting = {}, atmosphere = {}, tint = Color3.new(1, 1, 1) }
	for key in LOOKS.CandySky.lighting do
		look.lighting[key] = (Lighting :: any)[key]
	end
	if atmosphere then
		for key in LOOKS.CandySky.atmosphere do
			look.atmosphere[key] = (atmosphere :: any)[key]
		end
	end
	return look
end

local function apply(worldId: string, instant: boolean)
	if worldId == current then
		return
	end
	current = worldId
	local look = LOOKS[worldId] or base
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local goals: { [Instance]: { [string]: any } } = {
		[Lighting] = look.lighting,
		[tint] = { TintColor = look.tint },
	}
	if atmosphere and next(base.atmosphere) then
		goals[atmosphere] = look.atmosphere
	end
	for inst, props in goals do
		if instant then
			for key, value in props do
				(inst :: any)[key] = value
			end
		else
			TweenService:Create(inst, SHIFT, props):Play()
		end
	end
end

function WorldLookController.start()
	base = readBase(Lighting:FindFirstChildOfClass("Atmosphere"))
	tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "WorldTint"
	tint.TintColor = Color3.new(1, 1, 1)
	tint.Parent = Lighting

	local player = Players.LocalPlayer
	local function follow(instant: boolean)
		local here = player:GetAttribute("World")
		apply(if type(here) == "string" then here else WorldConfig.Hub, instant)
	end
	current = WorldConfig.Hub
	follow(true)
	player:GetAttributeChangedSignal("World"):Connect(function()
		follow(false)
	end)
end

return WorldLookController

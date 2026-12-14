--!strict
-- The rarity reveal (D31 S1, PLAN.md section 26). After a catch, a card pops
-- up with the tier in its colour and a star per rank: "LEGENDARY" over
-- "Golden Candy Cloud". Epic and up get the long card with spinning rays and
-- a fanfare. Mythic and Secret catches by anyone are called out to everyone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rarity = require(Shared:WaitForChild("Rarity"))
local HudConfig = require(Shared.Config:WaitForChild("HudConfig"))
local RarityConfig = require(Shared.Config:WaitForChild("RarityConfig"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local SoundController = require(Controllers:WaitForChild("SoundController"))

local RevealUI = {}

local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local token = 0

local INK = Color3.fromRGB(40, 36, 60)
local WHITE = Color3.new(1, 1, 1)

local function ensureGui(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local g = Instance.new("ScreenGui")
	g.Name = "RarityReveal"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.DisplayOrder = 20
	g.Parent = player:WaitForChild("PlayerGui")
	gui = g
	return g
end

local function label(parent: Instance, text: string, color: Color3, y: number, h: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Position = UDim2.fromScale(0.5, y)
	l.Size = UDim2.fromScale(0.92, h)
	l.Font = UiKit.Font
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.TextStrokeColor3 = INK
	l.TextStrokeTransparency = 0.2
	l.Parent = parent
	return l
end

-- "Golden Candy Cloud" from a type id and variant.
local function kindName(cloudType: string, variant: string?): string
	local def = (CloudTypes :: any)[cloudType]
	local base = if def then def.displayName else "Cloud"
	return if variant then variant .. " " .. base else base
end

-- Shows the card for a catch: `name` is what was caught ("Puffy the Golden
-- Sunny Cloud"), `tier` its rarity.
function RevealUI.show(name: string, tier: string?)
	local id = Rarity.of(RarityConfig :: any, tier)
	local def = (RarityConfig :: any).Tiers[id]
	local rank = Rarity.rank(RarityConfig :: any, id)
	local big = def.bigReveal == true
	local color: Color3 = def.color or WHITE
	-- small tiers say it in the side toast, not mid-screen (2026-12-14)
	if not big and HudConfig.SmallRevealAsToast then
		if rank >= 3 then
			SoundController.play("star")
		end
		HudController.showFeedback(
			string.format("%s %s: %s", string.rep("★", rank), string.upper(def.displayName), name),
			color,
			2.2
		)
		return
	end
	token += 1
	local mine = token
	local root = ensureGui()
	local old = root:FindFirstChild("Card")
	if old then
		old:Destroy()
	end

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.3)
	card.Size = UDim2.fromOffset(0, 0)
	card.BackgroundColor3 = if id == "Secret"
		then Color3.fromRGB(20, 18, 30)
		else Color3.fromRGB(255, 252, 245)
	card.Parent = root
	UiKit.corner(card, UDim.new(0, 18))
	UiKit.stroke(card, color, if big then 6 else 4)

	if big then
		-- a spinning star burst behind the card: two squares, 45 degrees apart
		for i = 0, 1 do
			local ray = Instance.new("Frame")
			ray.Name = "Ray"
			ray.AnchorPoint = Vector2.new(0.5, 0.5)
			ray.Position = UDim2.fromScale(0.5, 0.5)
			ray.SizeConstraint = Enum.SizeConstraint.RelativeXX
			ray.Size = UDim2.fromScale(0.9, 0.9)
			ray.BackgroundColor3 = color
			ray.BackgroundTransparency = 0.45
			ray.BorderSizePixel = 0
			ray.Rotation = i * 45
			ray.ZIndex = 0
			ray.Parent = card
			TweenService
				:Create(ray, TweenInfo.new(5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), {
					Rotation = i * 45 + 360,
				})
				:Play()
		end
	end

	local textColor = if id == "Secret" then WHITE else INK
	label(card, string.upper(def.displayName), color, 0.06, 0.42)
	label(card, name, textColor, 0.5, 0.26)
	label(card, string.rep("★", rank), color, 0.76, 0.2)

	local size = if big then UDim2.fromOffset(380, 170) else UDim2.fromOffset(300, 130)
	TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = size,
	}):Play()
	if big then
		SoundController.play("levelUp")
	elseif rank >= 3 then
		SoundController.play("star")
	end

	task.delay(if big then 3 else 1.8, function()
		if mine ~= token or not card.Parent then
			return
		end
		local out = TweenService:Create(
			card,
			TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Size = UDim2.fromOffset(0, 0) }
		)
		out:Play()
		out.Completed:Wait()
		card:Destroy()
	end)
end

function RevealUI.start()
	-- someone else's Mythic or Secret: tell everyone (PLAN.md section 26)
	local feed = Remotes.get("CatchFeed") :: RemoteEvent
	feed.OnClientEvent:Connect(function(userId: any, _cloudId: any, cloudType: any, variant: any, tier: any)
		if userId == player.UserId or type(cloudType) ~= "string" then
			return
		end
		local def = Rarity.isTier(RarityConfig :: any, tier) and (RarityConfig :: any).Tiers[tier]
		if not def or not def.callout then
			return
		end
		local who = Players:GetPlayerByUserId(userId)
		local name = if who then who.DisplayName else "Someone"
		HudController.showFeedback(
			string.format(
				"%s caught a %s %s!",
				name,
				string.upper(def.displayName),
				kindName(cloudType, if type(variant) == "string" then variant else nil)
			),
			def.color,
			4
		)
		SoundController.play("star")
	end)
end

return RevealUI

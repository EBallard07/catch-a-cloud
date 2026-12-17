--!strict
-- Turns player input into catch attempts: press Catch (or E / gamepad X) to
-- target the nearest cloud in range, or tap a cloud directly. Runs the Track
-- minigame (D27: the only style), submits the input, and shows the verdict.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchConfig = require(Shared.Config:WaitForChild("CatchConfig"))
local HudConfig = require(Shared.Config:WaitForChild("HudConfig"))
local CloudNames = require(Shared:WaitForChild("CloudNames"))
local Sizes = require(Shared:WaitForChild("Sizes"))
local SizeConfig = require(Shared.Config:WaitForChild("SizeConfig"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local CloudVisualController = require(Controllers:WaitForChild("CloudVisualController"))
local MinigameUI = require(Controllers:WaitForChild("MinigameUI"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))
local SoundController = require(Controllers:WaitForChild("SoundController"))
local RevealUI = require(Controllers:WaitForChild("RevealUI"))

local CatchController = {}

local player = Players.LocalPlayer
local busy = false
local caughtOnce = false

local GOOD = Color3.fromRGB(255, 226, 120)
local SOFT = Color3.fromRGB(220, 230, 255)

local REASON_TEXT = {
	out_of_range = "Get a little closer!",
	not_ready = "Loading your save, one moment...",
	recently_caught = "You just caught that one!",
	not_yours = "That Nursery cloud is waiting for its island's owner.",
	cooldown = "One moment...",
	no_cloud = "That cloud drifted away.",
	missed = "So close! Try again.",
	timing = "Too slow, try again!",
	timeout = "The cloud got bored. Try again!",
	stunned = "⚡ Zapped! Wait a moment.",
}

local function rootPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function nearestCloud(): (string?, number)
	local pos = rootPosition()
	if not pos then
		return nil, math.huge
	end
	local bestId, bestDist = nil, math.huge
	for _, id in CloudVisualController.ids() do
		if CloudVisualController.isVisible(id) then
			local cloudPos = CloudVisualController.positionOf(id)
			if cloudPos then
				local d = (cloudPos - pos).Magnitude
				if d < bestDist then
					bestId, bestDist = id, d
				end
			end
		end
	end
	return bestId, bestDist
end

local function cloudModel(id: string): Model?
	local model = CloudVisualController.modelOf(id)
	if model then
		return model
	end
	local folder = Workspace:FindFirstChild("Clouds")
	local found = folder and folder:FindFirstChild("Cloud_" .. id)
	return if found and found:IsA("Model") then found else nil
end

-- "Mo the Golden Moon Cloud" (D27 S3): every player sees the same name for the
-- same cloud, because it comes from the cloud's seed.
local function cloudName(model: Model?, variant: string?): string
	local typeId = model and model:GetAttribute("CloudType")
	local def = if type(typeId) == "string" then CloudTypes[typeId] else nil
	local typeName = if def then def.displayName else "Cloud"
	-- D52: "Giant Sunny Cloud" (Little clouds keep their plain name)
	typeName = Sizes.label(SizeConfig :: any, model and model:GetAttribute("Size"), typeName)
	if variant then
		typeName = variant .. " " .. typeName
	end
	return CloudNames.full(model and model:GetAttribute("Seed"), typeName)
end

local function attempt(cloudId: string)
	if busy then
		return
	end
	busy = true
	HudController.setBusy(true)
	HudController.setHint(nil)

	local begin = Remotes.get("BeginCatch") :: RemoteFunction
	local ok, challenge, reason = pcall(function()
		return begin:InvokeServer(cloudId)
	end)
	if not ok or not challenge then
		HudController.showFeedback(REASON_TEXT[reason or ""] or "Couldn't catch that one.", SOFT)
		busy = false
		HudController.setBusy(false)
		return
	end

	-- the cloud may poof away mid-catch (D27), so its picture and name are taken now
	local model = cloudModel(cloudId)
	local liveVariant = model and model:GetAttribute("Variant")
	local name = cloudName(model, if type(liveVariant) == "string" then liveVariant else nil)
	local result
	local samples, cancelled = MinigameUI.playTrack(challenge, model, name)
	if not cancelled then
		local submit = Remotes.get("SubmitTrack") :: RemoteFunction
		local okSubmit, res = pcall(function()
			return submit:InvokeServer(challenge.id, samples)
		end)
		result = if okSubmit then res else nil
	end

	-- the player fell off an island mid-minigame: the server already dropped the
	-- challenge, so there is nothing to submit and nothing to say
	if cancelled then
		busy = false
		HudController.setBusy(false)
		return
	end

	if type(result) == "table" and result.success then
		EffectsController.celebrateOwn(cloudId, result.fluff) -- before the cloud hides (D22)
		CloudVisualController.onCaught(cloudId, CatchConfig.RecatchCooldown)
		local caughtName = cloudName(model, if type(result.variant) == "string" then result.variant else nil)
		MinigameUI.showResult(model, true, caughtName)
		RevealUI.show(caughtName, if type(result.tier) == "string" then result.tier else nil) -- D31
		local text = "You caught " .. caughtName .. "!"
		local fluff = result.fluff
		if type(fluff) == "number" and fluff > 0 then
			text ..= string.format(" +%d fluff", fluff)
		end
		if not caughtOnce then
			caughtOnce = true
			text ..= " It will follow you home."
		end
		if HudConfig.CatchToast then
			HudController.showFeedback(text, GOOD, 2.5)
		end
		-- Cloud Book (D23): a new entry gets its own line once the catch line has been read
		local bonus = result.bookBonus
		if result.newEntry == true then
			local page = type(result.bookPage) == "string" and WorldConfig.Worlds[result.bookPage]
			local line = if result.bookComplete == true
				then (if page then page.displayName .. " page complete!" else "Cloud Book page complete!")
				else "New in your Cloud Book!"
			if type(bonus) == "number" and bonus > 0 then
				line ..= string.format(" +%d Sunbeams", bonus)
			end
			task.delay(2.6, function()
				SoundController.play(if result.bookComplete == true then "levelUp" else "star")
				HudController.showFeedback(line, Color3.fromRGB(255, 200, 235), 3)
			end)
		end
	else
		local why = if type(result) == "table" then result.reason else nil
		MinigameUI.showResult(model, false, name)
		HudController.showFeedback(REASON_TEXT[why or ""] or "So close! Try again.", SOFT)
	end
	busy = false
	HudController.setBusy(false)
end

local function onCatchPressed()
	local id, dist = nearestCloud()
	if id and dist <= CatchConfig.CatchRange then
		attempt(id)
	elseif id then
		HudController.showFeedback("Walk closer!", SOFT)
	end
end

-- Tapping or clicking a cloud in the world targets it directly.
local function onWorldTap(input: InputObject, processed: boolean)
	if processed or busy then
		return
	end
	if
		input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch
	then
		return
	end
	local camera = Workspace.CurrentCamera
	local ray = camera:ViewportPointToRay(input.Position.X, input.Position.Y)
	local params = RaycastParams.new()
	local clouds = Workspace:FindFirstChild("Clouds")
	if not clouds then
		return
	end
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { clouds }
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	local id = hit and CloudVisualController.idFromPart(hit.Instance)
	if not id or not CloudVisualController.isVisible(id) then
		return
	end
	local pos = rootPosition()
	local cloudPos = CloudVisualController.positionOf(id)
	if pos and cloudPos and (cloudPos - pos).Magnitude <= CatchConfig.CatchRange then
		attempt(id)
	else
		HudController.showFeedback("Walk closer!", SOFT)
	end
end

function CatchController.start()
	HudController.onCatchPressed(onCatchPressed)
	UserInputService.InputBegan:Connect(onWorldTap)

	-- gentle hint when a cloud is in range
	while true do
		if not busy then
			local id, dist = nearestCloud()
			-- few, short words for young readers (D21)
			local inReach = id ~= nil and dist <= CatchConfig.CatchRange
			HudController.setCatchReady(inReach) -- the CATCH button breathes (D27 S2b)
			-- 2026-12-17 phone playtest: the in-reach hint was distracting. It only
			-- teaches the first catch now; after that the breathing CATCH button says it.
			if inReach and not caughtOnce then
				HudController.setHint("Tap the cloud!")
			elseif
				not caughtOnce and (player:GetAttribute("World") or WorldConfig.Hub) == WorldConfig.Hub
			then
				-- the guide light only runs to Meadow starter clouds (D25)
				HudController.setHint("Follow the light to a cloud!")
			else
				HudController.setHint(nil)
			end
		end
		task.wait(0.25)
	end
end

return CatchController

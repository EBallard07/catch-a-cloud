--!strict
-- Turns player input into catch attempts: press Catch (or E / gamepad X) to
-- target the nearest cloud in range, or tap a cloud directly. Runs the chosen
-- minigame, submits the input, and shows the server's verdict.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchConfig = require(Shared.Config:WaitForChild("CatchConfig"))
local CloudTypes = require(Shared.Config:WaitForChild("CloudTypes"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local CloudVisualController = require(Controllers:WaitForChild("CloudVisualController"))
local MinigameUI = require(Controllers:WaitForChild("MinigameUI"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))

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
	cooldown = "One moment...",
	no_cloud = "That cloud drifted away.",
	missed = "So close! Try again.",
	timing = "Too slow, try again!",
	timeout = "The cloud got bored. Try again!",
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

local function cloudName(id: string): string
	local folder = Workspace:FindFirstChild("Clouds")
	local model = folder and folder:FindFirstChild("Cloud_" .. id)
	local typeId = model and model:GetAttribute("CloudType")
	local def = if type(typeId) == "string" then CloudTypes[typeId] else nil
	return if def then def.displayName else "cloud"
end

local function attempt(cloudId: string)
	if busy then
		return
	end
	busy = true
	HudController.setBusy(true)
	HudController.setHint(nil)

	local style = HudController.getStyle()
	local begin = Remotes.get("BeginCatch") :: RemoteFunction
	local ok, challenge, reason = pcall(function()
		return begin:InvokeServer(cloudId, style)
	end)
	if not ok or not challenge then
		HudController.showFeedback(REASON_TEXT[reason or ""] or "Couldn't catch that one.", SOFT)
		busy = false
		HudController.setBusy(false)
		return
	end

	local result
	local cancelled = false
	if challenge.style == "Ring" then
		local tapTime
		tapTime, cancelled = MinigameUI.playRing(challenge)
		if cancelled then
			result = nil
		elseif tapTime then
			local submit = Remotes.get("SubmitRing") :: RemoteFunction
			local okSubmit, res = pcall(function()
				return submit:InvokeServer(challenge.id, tapTime)
			end)
			result = if okSubmit then res else nil
		else
			result = { success = false, reason = "timeout" }
		end
	else
		local samples
		samples, cancelled = MinigameUI.playTrack(challenge)
		if not cancelled then
			local submit = Remotes.get("SubmitTrack") :: RemoteFunction
			local okSubmit, res = pcall(function()
				return submit:InvokeServer(challenge.id, samples)
			end)
			result = if okSubmit then res else nil
		end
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
		local variant = if type(result.variant) == "string" then result.variant .. " " else ""
		local text = "You caught a " .. variant .. cloudName(cloudId) .. "!"
		local fluff = result.fluff
		if type(fluff) == "number" and fluff > 0 then
			text ..= string.format(" +%d fluff", fluff)
		end
		if not caughtOnce then
			caughtOnce = true
			text ..= " It will follow you home."
		end
		HudController.showFeedback(text, GOOD, 2.5)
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
				HudController.showFeedback(line, Color3.fromRGB(255, 200, 235), 3)
			end)
		end
	else
		local why = if type(result) == "table" then result.reason else nil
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
			if id and dist <= CatchConfig.CatchRange then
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

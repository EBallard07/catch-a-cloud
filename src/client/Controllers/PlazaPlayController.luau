--!strict
-- D42 Plaza play on this client: the Sunbeam Dash and Fluff Toss prompts, the
-- swinging toss ring (moved from the server clock, so it matches what the
-- server judges), orbs hidden as you collect them, and short messages for the
-- obby, Puddle Hop, Easter eggs and the stage rainbow. The server counts and
-- pays everything (PlazaService).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlazaPlay = require(Shared:WaitForChild("PlazaPlay"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local PlazaConfig = require(Shared.Config:WaitForChild("PlazaConfig"))

local HudController = require(script.Parent:WaitForChild("HudController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local PlazaPlayController = {}

local C = UiKit.Colors
local cfg: any = PlazaConfig
local player = Players.LocalPlayer
local busy = false
local dashOn = false
local collected: { [BasePart]: boolean } = {}
local ring: BasePart? = nil

local function act(action: string, arg: any?): any
	if busy then
		return nil
	end
	busy = true
	local remote = Remotes.get("PlazaAct") :: RemoteFunction
	local ok, result = pcall(remote.InvokeServer, remote, action, arg)
	busy = false
	return if ok and type(result) == "table" then result else nil
end

local function prompt(part: BasePart, text: string, onTrigger: () -> ())
	if part:FindFirstChild("PlayPrompt") then
		return
	end
	local p = Instance.new("ProximityPrompt")
	p.Name = "PlayPrompt"
	p.ActionText = text
	p.HoldDuration = 0
	p.MaxActivationDistance = 10
	p.RequiresLineOfSight = false
	p.Parent = part
	p.Triggered:Connect(onTrigger)
end

local function showOrbs()
	for orb in collected do
		orb.LocalTransparencyModifier = 0
	end
	table.clear(collected)
end

local function endDash()
	if not dashOn then
		return
	end
	dashOn = false
	local result = act("dashEnd")
	showOrbs()
	if result and result.ok then
		HudController.showFeedback(
			string.format("Sunbeam Dash: %d orbs! +%d fluff", result.score or 0, result.fluff or 0),
			C.Sun,
			4
		)
	end
end

local function startDash()
	if dashOn then
		return
	end
	local result = act("dashStart")
	if not (result and result.ok) then
		HudController.showFeedback("Stand on the Dash start pad!", C.Sky)
		return
	end
	dashOn = true
	showOrbs()
	local best = result.best
	HudController.showFeedback(
		if best
			then string.format("Go! Grab the sun orbs. Best today: %s, %d", best.name, best.score)
			else "Go! Grab as many sun orbs as you can in 60 seconds!",
		C.Sun,
		4
	)
	task.delay(cfg.Dash.seconds, endDash)
end

local function hookOrb(orb: BasePart)
	orb.Touched:Connect(function(hit)
		local character = player.Character
		if not (dashOn and character and hit:IsDescendantOf(character)) or collected[orb] then
			return
		end
		collected[orb] = true
		orb.LocalTransparencyModifier = 1
		SoundController.play("coin")
		task.spawn(function()
			-- not through act(): orbs come fast and must never be dropped as busy
			local remote = Remotes.get("PlazaAct") :: RemoteFunction
			pcall(remote.InvokeServer, remote, "dashOrb", orb:GetAttribute("OrbId"))
		end)
	end)
end

local function toss()
	local result = act("toss")
	if not result then
		return
	end
	if not result.ok then
		HudController.showFeedback(
			if result.reason == "cooldown" then "One moment..." else "Step onto the stand!"
		)
	elseif result.hit then
		SoundController.play("coin")
		HudController.showFeedback(
			string.format("Swish! Right through the ring. +%d fluff", result.fluff or 0),
			C.Mint
		)
	else
		HudController.showFeedback("So close! Toss when the ring is in the middle.", C.Sky)
	end
end

local function rainbowAt(at: Vector3)
	for i = 1, 6 do
		local arc = Instance.new("Part")
		arc.Anchored = true
		arc.CanCollide = false
		arc.CanQuery = false
		arc.CastShadow = false
		arc.Shape = Enum.PartType.Cylinder
		arc.Material = Enum.Material.Neon
		arc.Transparency = 0.35
		arc.Color = Color3.fromHSV((i - 1) / 6, 0.6, 1)
		arc.Size = Vector3.new(1, 30 - i * 2, 30 - i * 2)
		arc.CFrame = CFrame.new(at + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.rad(90), 0)
		arc.Parent = Workspace
		Debris:AddItem(arc, 8)
	end
end

local function onFeed(kind: any, a: any, b: any, c: any, d: any, e: any)
	if kind == "checkpoint" then
		HudController.showFeedback(string.format("Checkpoint %d!", a), C.Mint, 2)
	elseif kind == "obby" then
		local text = "You cleared the Sky Obby!"
		if (b or 0) > 0 then
			text ..= string.format(" +%d fluff", b)
		end
		if c then
			text ..= " You got the Obby Star Trail!"
		end
		SoundController.play("levelUp")
		HudController.showFeedback(text, C.Sun, 5)
	elseif kind == "dashEnd" then
		if dashOn then
			dashOn = false
			showOrbs()
			HudController.showFeedback(string.format("Time! %d orbs, +%d fluff", a or 0, b or 0), C.Sun, 4)
		end
	elseif kind == "obbyBest" then
		HudController.showFeedback(
			string.format("New Sky Obby best: %s in %.1f s!", tostring(a), tonumber(b) or 0),
			C.Sun,
			3
		)
	elseif kind == "dashBest" then
		HudController.showFeedback(
			string.format("New Sunbeam Dash best: %s with %d!", tostring(a), b or 0),
			C.Sun,
			3
		)
	elseif kind == "puddleCall" then
		HudController.showFeedback(
			string.format("Puddle Hop starts in %d seconds! Hop onto the arena.", a or 20),
			C.Sky,
			5
		)
	elseif kind == "puddleNoGame" then
		HudController.showFeedback(string.format("Puddle Hop needs %d players. Next time!", a or 2), C.Sky)
	elseif kind == "puddleStart" then
		local text = if a == true
			then string.format("Solo Puddle Hop! Stay on for %d seconds!", b or 45)
			else "Puddle Hop! Keep away from the popping puddles!"
		HudController.showFeedback(text, C.Sky, 3)
	elseif kind == "puddleOut" then
		HudController.showFeedback("Splash! You're out this round.", C.Sky)
	elseif kind == "puddleWin" then
		SoundController.play("levelUp")
		HudController.showFeedback(string.format("You won Puddle Hop! +%d fluff", a or 0), C.Sun, 4)
	elseif kind == "egg" then
		SoundController.play("levelUp")
		local text = string.format("You found a secret! (%d of %d)", b or 0, c or 10)
		if d then
			text = "You found all ten secrets! You're a Sky Explorer"
				.. if e then ", and the Explorer Hat is yours!" else "!"
		end
		HudController.showFeedback(text, C.Sun, 5)
	elseif kind == "eggAgain" then
		HudController.showFeedback("You found this one already. Keep looking!", C.Sky)
	elseif kind == "rainbow" and typeof(a) == "Vector3" then
		rainbowAt(a)
	end
end

local function hookZones(zones: Instance)
	for _, d in zones:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name == "DashStart" then
				prompt(d, "Start Sunbeam Dash", startDash)
			elseif d.Name == "DashOrb" then
				hookOrb(d)
			elseif d.Name == "TossStand" then
				prompt(d, "Toss fluff", toss)
			elseif d.Name == "TossRing" then
				ring = d
			end
		end
	end
end

function PlazaPlayController.start()
	local feed = Remotes.get("PlazaFeed") :: RemoteEvent
	feed.OnClientEvent:Connect(onFeed)
	task.spawn(function()
		local world = Workspace:WaitForChild("World", 60)
		local zones = world and world:WaitForChild("PlazaZones", 60)
		if not zones then
			return
		end
		hookZones(zones)
		zones.DescendantAdded:Connect(function(d)
			if d:IsA("BasePart") then
				task.defer(function()
					if d.Name == "DashStart" then
						prompt(d, "Start Sunbeam Dash", startDash)
					elseif d.Name == "DashOrb" then
						hookOrb(d)
					elseif d.Name == "TossStand" then
						prompt(d, "Toss fluff", toss)
					elseif d.Name == "TossRing" then
						ring = d
					end
				end)
			end
		end)
	end)
	-- the toss ring swings from the server clock (StreamingEnabled may drop it)
	RunService.RenderStepped:Connect(function()
		local r = ring
		if not (r and r.Parent) then
			return
		end
		local home = r:GetAttribute("Home")
		local across = r:GetAttribute("Across")
		local swing = r:GetAttribute("Swing")
		if typeof(home) ~= "Vector3" or typeof(across) ~= "Vector3" or type(swing) ~= "number" then
			return
		end
		local pos = home + across * swing * PlazaPlay.ringAt(Workspace:GetServerTimeNow(), cfg)
		r.CFrame = CFrame.new(pos) * (r.CFrame - r.CFrame.Position)
	end)
end

return PlazaPlayController

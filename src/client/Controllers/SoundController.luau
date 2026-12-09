--!strict
-- Sound (D27 S3): short effects for catches, misses, coins, taps and level-ups,
-- and soft music for each world that cross-fades when the player changes world.
-- The dock button cycles all on, effects only, off; the server saves the choice
-- in `settings.sound` (SettingsService). Client only. A sound that fails to load
-- is skipped quietly.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SoundConfig = require(Shared.Config:WaitForChild("SoundConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))
local CloudVisualController = require(Controllers:WaitForChild("CloudVisualController"))

local SoundController = {}

local player = Players.LocalPlayer
local mode = SoundConfig.ALL
local heardSave = false -- music waits for the saved setting, so "off" never blips on
local templates: { [string]: Sound } = {}
local lastPlayed: { [string]: number } = {}
local effectsGroup: SoundGroup
local musicGroup: SoundGroup
local current: Sound? = nil
local currentId = 0
local button: TextButton? = nil

local MIN_GAP = 0.06 -- the same effect at most this often, so a burst never stacks into noise

local function group(name: string, volume: number): SoundGroup
	local g = SoundService:FindFirstChild(name)
	if not (g and g:IsA("SoundGroup")) then
		local made = Instance.new("SoundGroup")
		made.Name = name
		made.Parent = SoundService
		g = made
	end
	local sg = g :: SoundGroup
	sg.Volume = volume
	return sg
end

-- Plays a named effect from SoundConfig.Effects, a little higher or lower each time.
-- A sound at a fixed pitch (D30: the jelly cube notes): no wobble, and each
-- pitch has its own gap, so two notes close together both sound.
function SoundController.playNote(name: string, speed: number, volumeScale: number?)
	if not SoundConfig.effectsOn(mode) then
		return
	end
	local template = templates[name]
	if not template then
		return
	end
	local key = name .. "@" .. speed
	local now = os.clock()
	if now - (lastPlayed[key] or 0) < MIN_GAP then
		return
	end
	lastPlayed[key] = now
	local s = template:Clone()
	s.PlaybackSpeed = speed
	s.Volume = template.Volume * (volumeScale or 1)
	s.Parent = SoundService
	s.Ended:Once(function()
		s:Destroy()
	end)
	s:Play()
	task.delay(8, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

function SoundController.play(name: string, volumeScale: number?)
	if not SoundConfig.effectsOn(mode) then
		return
	end
	local template = templates[name]
	if not template then
		return
	end
	local now = os.clock()
	if now - (lastPlayed[name] or 0) < MIN_GAP then
		return
	end
	lastPlayed[name] = now
	local s = template:Clone()
	local wobble = SoundConfig.PitchWobble
	s.PlaybackSpeed = 1 + (math.random() * 2 - 1) * wobble
	s.Volume = template.Volume * (volumeScale or 1)
	s.Parent = SoundService
	s.Ended:Once(function()
		s:Destroy()
	end)
	s:Play()
	task.delay(8, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

local function fadeOut(s: Sound)
	local t = TweenService:Create(s, TweenInfo.new(SoundConfig.MusicFade), { Volume = 0 })
	t.Completed:Once(function()
		s:Destroy()
	end)
	t:Play()
end

-- Starts the right track for where the player is, or stops music if it is off.
local function updateMusic()
	if not heardSave then
		return
	end
	local here = player:GetAttribute("World")
	local track = SoundConfig.musicFor(if type(here) == "string" then here else WorldConfig.Hub)
	if not SoundConfig.musicOn(mode) then
		if current then
			fadeOut(current)
			current, currentId = nil, 0
		end
		return
	end
	if current and currentId == track.id then
		return
	end
	if current then
		fadeOut(current)
	end
	local s = Instance.new("Sound")
	s.Name = "WorldMusic"
	s.SoundId = "rbxassetid://" .. track.id
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = musicGroup
	s.Parent = SoundService
	s:Play()
	TweenService:Create(s, TweenInfo.new(SoundConfig.MusicFade), { Volume = track.volume }):Play()
	current, currentId = s, track.id
end

local function showMode()
	local b = button
	if not b then
		return
	end
	local icon, words = SoundConfig.label(mode)
	b.Text = words
	local bubble = b:FindFirstChild("Icon")
	if bubble and bubble:IsA("TextLabel") then
		bubble.Text = icon
	end
end

local function setMode(m: number)
	mode = SoundConfig.clean(m)
	showMode()
	updateMusic()
end

local function buildButton()
	local b = Instance.new("TextButton")
	b.Name = "SoundButton"
	b.Text = "Sound: On"
	HudController.addMenuButton(b, "🔊", UiKit.Colors.Lilac, 5)
	button = b
	showMode()
	b.Activated:Connect(function()
		local before = mode
		local nextMode = SoundConfig.nextMode(mode)
		setMode(nextMode) -- feel it at once; the server only stores it
		local setSound = Remotes.get("SetSound") :: RemoteFunction
		task.spawn(function()
			local ok, res = pcall(function()
				return setSound:InvokeServer(nextMode)
			end)
			if not ok or type(res) ~= "table" or res.ok ~= true then
				if mode == nextMode then
					setMode(before)
				end
			end
		end)
	end)
end

function SoundController.init()
	effectsGroup = group("Effects", 1)
	musicGroup = group("Music", 1)
	local shelf = Instance.new("Folder")
	shelf.Name = "EffectTemplates"
	shelf.Parent = SoundService
	for name, def in SoundConfig.Effects do
		local s = Instance.new("Sound")
		s.Name = name
		s.SoundId = "rbxassetid://" .. def.id
		s.Volume = def.volume
		s.SoundGroup = effectsGroup
		s.Parent = shelf
		templates[name] = s
	end
	UiKit.onTap = function()
		SoundController.play("tap")
	end
	buildButton()
end

function SoundController.start()
	local lastCurrency, lastFluff = nil :: number?, nil :: number?
	local dataChanged = Remotes.get("DataChanged") :: RemoteEvent
	dataChanged.OnClientEvent:Connect(function(view)
		if type(view) ~= "table" then
			return
		end
		local settings = view.settings
		local saved = if type(settings) == "table" then settings.sound else nil
		local first = not heardSave
		heardSave = true
		if first or saved ~= mode then
			setMode(SoundConfig.clean(saved))
		end
		-- a coin tick when Sunbeams or fluff go up (not for the first view)
		local c, f = view.currency, view.fluff
		if type(c) == "number" and type(f) == "number" then
			if lastCurrency and lastFluff and (c > lastCurrency or f > lastFluff) then
				SoundController.play("coin")
			end
			lastCurrency, lastFluff = c, f
		end
	end)
	-- a slow save never keeps the music off: after a while play with the default
	task.delay(6, function()
		if not heardSave then
			heardSave = true
			updateMusic()
		end
	end)
	player:GetAttributeChangedSignal("World"):Connect(updateMusic)
	local questDone = Remotes.get("QuestDone") :: RemoteEvent
	questDone.OnClientEvent:Connect(function()
		SoundController.play("levelUp")
	end)
	local stormFeed = Remotes.get("StormFeed") :: RemoteEvent
	stormFeed.OnClientEvent:Connect(function(kind)
		if kind == "cleared" then
			SoundController.play("levelUp")
		end
	end)
	CloudVisualController.onLeft(function()
		SoundController.play("poof", 0.8)
	end)
end

return SoundController

--!strict
-- Tow it home (D31 S4, PLAN.md section 26). A caught cloud is saved in the
-- collection at once; it also floats behind its catcher on a rope until they
-- reach their home island, where it docks in the first empty pen and starts
-- earning. The towed model is made here so other players see it (S5 lets
-- them snatch it). The tow list lives only in memory: leaving the game just
-- leaves the clouds in the collection, so nothing is ever lost.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tow = require(Shared:WaitForChild("Tow"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local TowConfig = require(Shared.Config:WaitForChild("TowConfig"))
local RarityConfig = require(Shared.Config:WaitForChild("RarityConfig"))
local UpgradeConfig = require(Shared.Config:WaitForChild("UpgradeConfig"))
local Economy = require(Shared:WaitForChild("Economy"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))
local PenService = require(script.Parent:WaitForChild("PenService"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local TowService = {}

-- a borrowed cloud (D31 S5): the borrower tows a copy of the owner's entry
type Borrowed = { entry: any, owner: number, model: Model? }
type State = { list: { string }, models: { [string]: Model }, borrowed: Borrowed? }
local states: { [Player]: State } = {}
local folder: Folder

local SNAP_DISTANCE = 60 -- a portal or respawn moves the cloud with you at once
local ROPE_COLOUR = Color3.fromRGB(255, 250, 235)
local BORROWED_COLOUR = Color3.fromRGB(255, 140, 190)
local borrowedHome: ((Player) -> ())? = nil

local function feed(player: Player, ...: any)
	(Remotes.get("TowFeed") :: RemoteEvent):FireClient(player, ...)
end

local function stateOf(player: Player): State
	local s = states[player]
	if not s then
		s = { list = {}, models = {} }
		states[player] = s
	end
	return s
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Where tow `i` floats, relative to the root (+Z is behind a character).
local BORROWED = -1 -- offset() index of the borrowed cloud's spot

local function offset(i: number): CFrame
	local spot = if i == BORROWED
		then (TowConfig :: any).BorrowedSpot
		else TowConfig.Spots[i] or TowConfig.Spots[#TowConfig.Spots]
	return CFrame.new(spot[1], spot[2], spot[3])
end

-- D53 Tow Rope: how many clouds this player can tow at once.
local function maxTows(player: Player): number
	local data = DataService.read(player)
	local extra = Economy.upgradeEffect(UpgradeConfig.tow, data and data.upgrades.tow, 0)
	return TowConfig.Max + math.clamp(math.floor(extra), 0, (TowConfig :: any).MaxExtra)
end

local function clearModels(s: State)
	for _, m in s.models do
		m:Destroy()
	end
	table.clear(s.models)
	if s.borrowed and s.borrowed.model then
		s.borrowed.model:Destroy()
		s.borrowed.model = nil
	end
end

local function setSpeed(player: Player, s: State)
	local data = DataService.read(player)
	local factor = if data then Tow.speed(TowConfig :: any, RarityConfig :: any, data, s.list) else 1
	if player:GetAttribute("TowSpeed") ~= factor then
		player:SetAttribute("TowSpeed", factor)
		ShopService.applySpeed(player)
	end
end

-- Builds the floating cloud for tow `i`: welded, unanchored, pulled to a spot
-- behind the root, with a rope. The owner's client runs its physics.
local function buildOne(player: Player, root: BasePart, entry: any, i: number, rope: Color3?): Model
	local model = PenService.cloudModel(entry, TowConfig.Size)
	model.Name = "Tow_" .. player.UserId .. "_" .. i
	local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true) :: BasePart
	model.PrimaryPart = primary
	model:PivotTo(root.CFrame * offset(i))
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			if d ~= primary then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = primary
				weld.Part1 = d
				weld.Parent = d
			end
		end
	end
	local target = Instance.new("Attachment")
	target.Name = "TowTarget_" .. i
	target.CFrame = offset(i)
	target.Parent = root
	local hook = Instance.new("Attachment")
	hook.Name = "TowHook"
	hook.Parent = primary
	local align = Instance.new("AlignPosition")
	align.Attachment0 = hook
	align.Attachment1 = target
	align.Responsiveness = 18
	align.MaxForce = math.huge
	align.Parent = primary
	local turn = Instance.new("AlignOrientation")
	turn.Attachment0 = hook
	turn.Attachment1 = target
	turn.Responsiveness = 12
	turn.MaxTorque = math.huge
	turn.Parent = primary
	local ropeColour = rope or ROPE_COLOUR
	local beam = Instance.new("Beam")
	beam.Attachment0 = target
	beam.Attachment1 = hook
	beam.Color = ColorSequence.new(ropeColour)
	beam.Width0, beam.Width1 = 0.12, 0.12
	beam.FaceCamera = true
	beam.Segments = 12
	beam.CurveSize0 = -1.5 -- a little slack
	beam.LightEmission = 0.3
	beam.Parent = primary
	model:SetAttribute("Owner", player.UserId)
	model:SetAttribute("Tier", entry.tier or "Common")
	model:SetAttribute("Size", entry.size or "Little") -- D52
	-- the attachments on the root go when the model does
	model.Destroying:Connect(function()
		target:Destroy()
	end)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
		end
	end
	model.Parent = folder
	pcall(function()
		primary:SetNetworkOwner(player)
	end)
	return model
end

-- Redraws every towed cloud for the player's current character.
local function rebuild(player: Player)
	local s = stateOf(player)
	clearModels(s)
	local root = rootOf(player)
	local data = DataService.read(player)
	if not (root and data) then
		return
	end
	for i, uid in s.list do
		local entry = data.clouds[uid]
		if entry then
			s.models[uid] = buildOne(player, root, entry, i)
		end
	end
	local b = s.borrowed
	if b then
		local m = buildOne(player, root, b.entry, BORROWED, BORROWED_COLOUR)
		m.Name = "Borrowed_" .. player.UserId
		m:SetAttribute("Owner", nil)
		m:SetAttribute("BorrowedFrom", b.owner)
		m:SetAttribute("Borrower", player.UserId)
		local glow = Instance.new("Highlight")
		glow.FillTransparency = 1
		glow.OutlineColor = BORROWED_COLOUR
		glow.Parent = m
		b.model = m
	end
end

-- The tow list (S5 reads it to let others snatch a towed cloud).
function TowService.list(player: Player): { string }
	return table.clone(stateOf(player).list)
end

-- Ends one tow without docking (S5: snatched). Returns whether it was towed.
function TowService.drop(player: Player, uid: string): boolean
	local s = stateOf(player)
	local i = table.find(s.list, uid)
	if not i then
		return false
	end
	table.remove(s.list, i)
	rebuild(player)
	setSpeed(player, s)
	feed(player, "count", #s.list)
	return true
end

-- The borrower starts towing a snatched cloud (D31 S5): `entry` is a copy of
-- the owner's cloud. One at a time.
function TowService.beginBorrowed(player: Player, entry: any, owner: number)
	local s = stateOf(player)
	s.borrowed = { entry = entry, owner = owner, model = nil }
	rebuild(player)
end

-- Ends the borrowed tow (it arrived, timed out, or was taken back).
function TowService.endBorrowed(player: Player)
	local s = states[player]
	if s and s.borrowed then
		if s.borrowed.model then
			s.borrowed.model:Destroy()
		end
		s.borrowed = nil
	end
end

-- Where the borrower is (SnatchService checks the owner's take back range).
function TowService.borrowedPosition(player: Player): Vector3?
	local s = states[player]
	local m = s and s.borrowed and s.borrowed.model
	return m and m.PrimaryPart and m.PrimaryPart.Position
end

-- SnatchService listens: the borrower reached home with the borrowed cloud.
function TowService.onBorrowedHome(callback: (Player) -> ())
	borrowedHome = callback
end

-- Called after a catch with the new cloud's uid. Starts the tow if there's
-- room; otherwise the cloud just waits at home, unpenned.
function TowService.begin(player: Player, uid: string?, cloud: any)
	local s = stateOf(player)
	local max = maxTows(player)
	if uid and Tow.add(TowConfig :: any, s.list, uid, max) then
		rebuild(player)
		setSpeed(player, s)
		feed(player, "start", cloud.cloudType, cloud.variant, cloud.tier, #s.list, max, cloud.size)
		Telemetry.event(player, "TowStart", #s.list)
	else
		feed(player, "waiting", cloud.cloudType, cloud.variant, cloud.tier, nil, nil, cloud.size)
	end
end

local function check(player: Player, s: State)
	local data = DataService.read(player)
	if not data then
		return
	end
	if Tow.prune(data, s.list) then
		rebuild(player)
		setSpeed(player, s)
		feed(player, "count", #s.list)
	end
	if #s.list == 0 and not s.borrowed then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	local home = WorldService.getHome(player)
	local atHome = home ~= nil and Tow.atHome(TowConfig :: any, home.center, root.Position)
	local b = s.borrowed
	if b and b.model and b.model.PrimaryPart then
		if (b.model.PrimaryPart.Position - root.Position).Magnitude > SNAP_DISTANCE then
			b.model:PivotTo(root.CFrame * offset(BORROWED))
		end
	end
	if b and atHome and borrowedHome then
		borrowedHome(player) -- it ends the borrowed tow
	end
	if #s.list == 0 then
		return
	end
	-- a portal or respawn: bring the clouds along at once
	for uid, m in s.models do
		local i = table.find(s.list, uid)
		if i and m.PrimaryPart and (m.PrimaryPart.Position - root.Position).Magnitude > SNAP_DISTANCE then
			m:PivotTo(root.CFrame * offset(i))
		end
	end
	if atHome then
		local docked, left = PenService.dock(player, s.list)
		local slots = {}
		for _, slot in docked do
			table.insert(slots, tonumber(slot))
		end
		table.sort(slots)
		table.clear(s.list)
		clearModels(s)
		setSpeed(player, s)
		feed(player, "dock", slots, left)
	end
end

function TowService.start()
	folder = Instance.new("Folder")
	folder.Name = "Tows"
	folder.Parent = Workspace

	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart", 10)
			local s = stateOf(player)
			if player.Parent and (#s.list > 0 or s.borrowed) then
				rebuild(player) -- respawn keeps the tow
			end
		end)
		player.CharacterRemoving:Connect(function()
			local s = states[player]
			if s then
				clearModels(s)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		-- the clouds are already in the collection; only the models go
		local s = states[player]
		if s then
			clearModels(s)
		end
		states[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(TowConfig.CheckEvery)
			for player, s in states do
				if player.Parent and (#s.list > 0 or s.borrowed) then
					local ok, err = pcall(check, player, s)
					if not ok then
						warn("[TowService] " .. tostring(err))
					end
				end
			end
		end
	end)
end

return TowService

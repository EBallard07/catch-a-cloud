--!strict
-- "What's next" (Emile, 2026-12-16: "It's hard to see where the next islands
-- are and what the next upgrade for islands is"). Two tappable lines under
-- the Sky Quests list: the next island level and what it builds (opens the
-- Grow tab), and the next Sky World with its goals (opens its goal card).
-- A soft light beam and a sign stand over the nearest gate to that next
-- world, seen from across the island, so players know where to go. Display
-- only: the server decides levels and opens worlds.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiKit = require(Shared:WaitForChild("UiKit"))
local NextUp = require(Shared:WaitForChild("NextUp"))
local Intro = require(Shared:WaitForChild("Intro"))
local IslandConfig = require(Shared.Config:WaitForChild("IslandConfig"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))
local HudConfig = require(Shared.Config:WaitForChild("HudConfig"))

local Controllers = script.Parent
local ViewStore = require(Controllers:WaitForChild("ViewStore"))
local HudController = require(Controllers:WaitForChild("HudController"))
local IslandUI = require(Controllers:WaitForChild("IslandUI"))
local PortalController = require(Controllers:WaitForChild("PortalController"))

local NextUpController = {}

local INK = Color3.fromRGB(60, 64, 90)
local CREAM = Color3.fromRGB(255, 250, 238)
local MINT = Color3.fromRGB(196, 242, 214)

local BEAM_HEIGHT = 90 -- studs of light above the gate
local BEAM_WIDTH = 4
local SIGN_ABOVE_GATE = 24 -- studs over the gate's top (the gate's own sign sits at 9)
local SIGN_DISTANCE = 900 -- studs the sign shows from (the island is ~490 across)
local NEAR_ENOUGH = 1200 -- a gate further than this is not "the one by you"

local cfg = WorldConfig :: any
local player = Players.LocalPlayer
local view: any = nil
local islandRow: TextButton
local worldRow: TextButton
local worldId: string? = nil
local beam: Part
local sign: BillboardGui

local function row(parent: Instance, name: string, order: number): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.LayoutOrder = order
	b.Size = UDim2.new(1, 0, 0, 40)
	b.BackgroundColor3 = CREAM
	b.AutoButtonColor = true
	b.Font = Enum.Font.FredokaOne
	b.TextScaled = true
	b.TextWrapped = true
	b.TextXAlignment = Enum.TextXAlignment.Left
	b.TextColor3 = INK
	b.Text = ""
	UiKit.corner(b, UDim.new(0, 10))
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.PaddingTop = UDim.new(0, 3)
	pad.PaddingBottom = UDim.new(0, 3)
	pad.Parent = b
	b.Parent = parent
	return b
end

-- The gate to `id` nearest the player (every home ring has one), or nil.
local function nearestGate(id: string): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return nil
	end
	local best, bestDistance = nil, NEAR_ENOUGH
	for _, gate in CollectionService:GetTagged("Portal") do
		if gate:IsA("BasePart") and gate:GetAttribute("Portal") == id then
			local d = (gate.Position - root.Position).Magnitude
			if d < bestDistance then
				best, bestDistance = gate, d
			end
		end
	end
	return best
end

local function hideBeacon()
	beam.Parent = nil
	sign.Enabled = false
end

local guided = false

local function placeBeacon()
	local id = if guided then nil else worldId
	local gate = id and nearestGate(id)
	if not (id and gate) then
		hideBeacon()
		return
	end
	local def = cfg.Worlds[id]
	local colour = (def and def.accent) or UiKit.Colors.Sun
	local top = gate.Position + Vector3.new(0, gate.Size.Y / 2, 0)
	beam.Color = colour
	-- a cylinder lies along X: turn it upright
	beam.CFrame = CFrame.new(top + Vector3.new(0, BEAM_HEIGHT / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	beam.Parent = Workspace
	-- close by, the gate's own sign (goals and all) takes over
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local near = root and root:IsA("BasePart") and (root.Position - gate.Position).Magnitude
	sign.Enabled = not (near and near < HudConfig.PortalSignDistance)
end

local function draw()
	if not view then
		return
	end
	-- the guided opening keeps the first minutes simple: no extra lines yet
	-- in Studio only, the Workspace attribute `ShowNextUp` shows them anyway, for tests
	local forced = RunService:IsStudio() and Workspace:GetAttribute("ShowNextUp") == true
	guided = Intro.current(view.intro) ~= nil and not forced
	-- the Sky Quests close button hides these lines with the quests
	local closed = islandRow.Parent ~= nil and (islandRow.Parent :: Instance):GetAttribute("Closed") == true
	islandRow.Visible = not guided and not closed
	worldRow.Visible = not guided and not closed
	local island = NextUp.island(IslandConfig, view)
	islandRow.Text = NextUp.islandText(island)
	islandRow.BackgroundColor3 = if island and island.ready then MINT else CREAM
	local world = NextUp.world(cfg, view)
	worldRow.Text = NextUp.worldText(world)
	worldRow.BackgroundColor3 = if world and world.ready then MINT else CREAM
	worldId = if world then world.id else nil
	if world then
		UiKit.setTag(sign, string.format("⬇ %s\n%d/%d goals", world.name, world.done, world.total))
	end
	placeBeacon()
end

local function build(list: Instance)
	islandRow = row(list, "NextLevel", 90)
	islandRow.Activated:Connect(function()
		IslandUI.openGrow()
	end)
	worldRow = row(list, "NextIsland", 91)
	worldRow.Activated:Connect(function()
		if worldId then
			PortalController.showWorldCard(worldId)
		end
	end)

	beam = Instance.new("Part")
	beam.Name = "NextIslandBeam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Shape = Enum.PartType.Cylinder
	beam.Size = Vector3.new(BEAM_HEIGHT, BEAM_WIDTH, BEAM_WIDTH)
	beam.Transparency = 0.55
	-- the sign stands on the beam, above the gate's own sign
	sign = UiKit.nameTag(beam, "", {
		name = "NextIslandSign",
		width = 210,
		height = 64,
		offset = Vector3.new(0, SIGN_ABOVE_GATE - BEAM_HEIGHT / 2, 0),
		maxDistance = SIGN_DISTANCE,
		color = UiKit.Colors.Sun,
	})
	sign.Enabled = false
	-- it stands high in open sky; drawn in the world, it reads like part of the scene
	sign.AlwaysOnTop = false
end

function NextUpController.start()
	local gui = HudController.getGui()
	local list = gui:WaitForChild("QuestList", 30)
	if not list then
		return
	end
	build(list)
	list:GetAttributeChangedSignal("Closed"):Connect(draw)
	ViewStore.onChanged(function(newView: any)
		if type(newView) == "table" then
			view = newView
			draw()
		end
	end)
	while true do
		task.wait(1)
		draw() -- follows the player from gate to gate (cheap: a few lines and one part)
	end
end

return NextUpController

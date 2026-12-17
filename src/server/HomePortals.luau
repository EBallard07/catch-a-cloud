--!strict
-- D36 (revised): the ring of small portal islands round every home, one for
-- the plaza, one for each Sky World and one for "My Island", each joined to
-- the home by a short bridge. Built by the server into <home>/PortalRing, so
-- a hidden home hides its ring too. Each portal is a copy of the plaza's own
-- portal art (World/Portals/<id>), so a change to that art shows here too.
-- Stand-in islands and bridges until Codex makes art for them.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared:WaitForChild("Worlds"))
local WorldConfig = require(Shared.Config:WaitForChild("WorldConfig"))

local HomePortals = {}

export type Gate = { gate: BasePart, portal: string }

local cfg = WorldConfig :: any
local GRASS = Color3.fromRGB(150, 228, 140)
local LIP = Color3.fromRGB(112, 200, 118)
local ROCK = Color3.fromRGB(176, 150, 128)
local WOOD = Color3.fromRGB(205, 160, 112)
-- the arch colour of the two portals that are not Sky Worlds
local ARCH = {
	Plaza = Color3.fromRGB(255, 236, 160),
}

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

-- a flat round top whose upper face is at `top`
local function disc(
	centre: Vector3,
	top: number,
	radius: number,
	height: number,
	color: Color3,
	parent: Instance
)
	return part({
		Name = "Ground",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(centre.X, top - height / 2, centre.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
	}, parent)
end

local function flatYaw(v: Vector3): number
	return math.atan2(v.Z, v.X)
end

-- A copy of `template` (a plaza portal) standing at `at` with its gate facing
-- `faceTo`. Returns the model and its Gate part.
function HomePortals.copyPortal(
	template: Model,
	at: Vector3,
	faceTo: Vector3,
	portal: string
): (Model?, BasePart?)
	local templateGate = template:FindFirstChild("Gate")
	if not (templateGate and templateGate:IsA("BasePart")) then
		return nil, nil
	end
	local model = template:Clone()
	model.Name = "Portal_" .. portal
	-- turn the copy about Y so the gate's face points at `faceTo` (a horizontal
	-- vector at angle a becomes a - phi after CFrame.Angles(0, phi, 0))
	local from = flatYaw(templateGate.CFrame.LookVector)
	local want = flatYaw(faceTo - at)
	local pivot = template:GetPivot()
	model:PivotTo(CFrame.new(at.X, pivot.Y, at.Z) * CFrame.Angles(0, from - want, 0) * pivot.Rotation)
	local gate = model:FindFirstChild("Gate") :: BasePart
	gate:SetAttribute("Portal", portal)
	CollectionService:AddTag(gate, "Portal")
	local tint = ARCH[portal]
	if tint then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d.Name ~= "Pad" then
				d.Color = tint
			end
		end
	end
	return model, gate
end

-- The name a home's signpost shows for `portal`.
local function signName(portal: string): string
	if portal == "Plaza" then
		return cfg.PlazaName
	end
	local def = cfg.Worlds[portal]
	return if def then def.displayName else portal
end

-- 2026-12-17 phone playtest: "the portals do not indicate which island is
-- which". A wooden signpost at the home end of each bridge names where it
-- goes, drawn in the world (no screen label) and read from across the home.
-- `foot` is the ground point, `toward` where the sign's front faces.
local function signpost(foot: Vector3, toward: Vector3, text: string, colour: Color3, parent: Instance)
	local up = Vector3.new(0, 1, 0)
	part({
		Name = "SignPost",
		Size = Vector3.new(1, 9, 1),
		CFrame = CFrame.new(foot + up * 4.5),
		Color = WOOD,
	}, parent)
	local at = foot + up * 8
	local face = Vector3.new(toward.X, at.Y, toward.Z)
	local board = part({
		Name = "SignBoard",
		Size = Vector3.new(14, 3.6, 0.6),
		CFrame = CFrame.lookAt(at, face),
		Color = colour,
		CanCollide = false,
	}, parent)
	for _, side in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = side
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 30
		gui.LightInfluence = 0
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.3
		label.Text = text
		label.Parent = gui
		gui.Parent = board
	end
end

-- Builds the ring round one home. `centre` is the home's top centre, `front`
-- the flat unit vector its spawn faces, `radius` its top's half width.
-- `templates` finds a plaza portal by world id (nil if missing).
function HomePortals.build(
	model: Model,
	centre: Vector3,
	front: Vector3,
	radius: number,
	templates: (string) -> Model?
): { Gate }
	local old = model:FindFirstChild("PortalRing")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "PortalRing"
	local hp = cfg.HomePortals
	local right = Vector3.new(-front.Z, 0, front.X)
	local gates: { Gate } = {}
	for _, slot in hp.slots do
		local f, r = Worlds.portalOffset(slot.angle, hp.ring)
		local dir = (front * f + right * r).Unit
		local at = centre + front * f + right * r
		local isle = Instance.new("Model")
		isle.Name = "Isle_" .. slot.portal
		disc(at, centre.Y, hp.islandRadius, 3, GRASS, isle)
		disc(at, centre.Y - 2.6, hp.islandRadius + 0.8, 2, LIP, isle)
		part({
			Name = "Rock",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * hp.islandRadius * 1.5,
			CFrame = CFrame.new(at.X, centre.Y - hp.islandRadius * 0.7, at.Z),
			Color = ROCK,
			CanCollide = false,
			CastShadow = false,
		}, isle)
		-- the bridge runs from just inside the home's edge to just inside the isle's
		local from = radius - 2
		local to = hp.ring - hp.islandRadius + 2
		local mid = centre + dir * ((from + to) / 2)
		part({
			Name = "Bridge",
			Size = Vector3.new(hp.bridgeWidth, 1, to - from),
			CFrame = CFrame.lookAt(
				Vector3.new(mid.X, centre.Y - 0.55, mid.Z),
				Vector3.new(at.X, centre.Y - 0.55, at.Z)
			),
			Color = WOOD,
		}, isle)
		local world = cfg.Worlds[slot.portal]
		local sideways = Vector3.new(-dir.Z, 0, dir.X) * (hp.bridgeWidth / 2 + 2.5)
		signpost(
			Vector3.new(centre.X, centre.Y, centre.Z) + dir * (from - 3) + sideways,
			centre,
			signName(slot.portal),
			(world and world.accent) or ARCH.Plaza,
			isle
		)
		local template = templates(if cfg.Worlds[slot.portal] then slot.portal else "CandySky")
		if template then
			local portal, gate = HomePortals.copyPortal(template, at, centre, slot.portal)
			if portal and gate then
				portal.Parent = isle
				table.insert(gates, { gate = gate, portal = slot.portal })
			end
		else
			warn("[HomePortals] no plaza portal to copy for " .. slot.portal)
		end
		isle.Parent = folder
	end
	folder.Parent = model
	return gates
end

return HomePortals

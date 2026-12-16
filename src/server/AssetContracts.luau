--!nocheck
-- What the scripts rely on in the hand-placed world and the template shelf
-- (D12, D18), and the one check both the game (Assets.check at server start)
-- and the Lune test (tests/Assets.spec) run. Uses only instance and CFrame
-- calls that Lune's roblox library also has, so the same rules run in both.
-- (nocheck: Lune's instances and Roblox's are different types to the checker.)

local AssetContracts = {}

-- pivot rules, relative to the model's PrimaryPart:
--   centre = the PrimaryPart's centre, top = its top-surface centre,
--   bottom = its bottom-surface centre
AssetContracts.shared = { names = { "Spawn" }, pivot = "centre" }
AssetContracts.home = {
	names = {
		"SpawnPad",
		"Plots/Plot_1",
		"Plots/Plot_2",
		"Plots/Plot_3",
		"Plots/Plot_4",
		"Plots/Plot_5",
		"Plots/Plot_6",
	},
	pivot = "top",
	inside = {
		"SpawnPad",
		"Plots/Plot_1",
		"Plots/Plot_2",
		"Plots/Plot_3",
		"Plots/Plot_4",
		"Plots/Plot_5",
		"Plots/Plot_6",
	},
}
-- Sky World cloud templates come from the cloud type list the caller passes
-- to checkTemplates (D26), so a new world's clouds need no change here.
AssetContracts.templates = {
	["Clouds/Sunny"] = "centre",
	["Clouds/Rainy"] = "centre",
	["Clouds/Windy"] = "centre",
	["Plants/SunMelon"] = "bottom",
	["Plants/RainLily"] = "bottom",
	["Plants/BreezeBerry"] = "bottom",
}
-- Sky Worlds (D25): World/Worlds/<id> islands, pivot at the top-surface
-- centre, with a Spawn on the island and a portal home; World/Portals/<id>
-- holds each hub portal. A portal's trigger is its part named Gate.
AssetContracts.skyWorld = { names = { "Spawn", "PortalHome/Gate" }, pivot = "top" }
AssetContracts.ownerLabel = "OwnerLabel"
AssetContracts.fallReset = "FallReset"

local TOLERANCE = 0.5 -- studs

function AssetContracts.find(root, path: string)
	local node = root
	for name in string.gmatch(path, "[^/]+") do
		node = node and node:FindFirstChild(name)
	end
	return node
end

-- half the part's extent along a world direction
local function halfExtent(part, dir: Vector3): number
	local cf = part.CFrame
	local s = part.Size
	return (
		math.abs(cf.RightVector:Dot(dir)) * s.X
		+ math.abs(cf.UpVector:Dot(dir)) * s.Y
		+ math.abs(cf.LookVector:Dot(dir)) * s.Z
	) / 2
end

local function pivotOf(model)
	local pp = model.PrimaryPart
	return pp.CFrame * pp.PivotOffset
end

-- Problems with one model: its class, PrimaryPart, pivot rule and names.
local function checkModel(problems: { string }, label: string, model, pivotRule: string, names: { string }?)
	if not model then
		table.insert(problems, "missing " .. label)
		return
	end
	if model.ClassName ~= "Model" then
		table.insert(problems, label .. " is a " .. model.ClassName .. ", not a Model")
		return
	end
	local pp = model.PrimaryPart
	if not pp then
		table.insert(problems, label .. " has no PrimaryPart")
		return
	end
	local pivot = pivotOf(model)
	local up = pivot.UpVector
	local offset = ({ centre = 0, top = 1, bottom = -1 })[pivotRule] * halfExtent(pp, up)
	local expected = pp.CFrame.Position + up * offset
	local miss = (pivot.Position - expected).Magnitude
	if miss > TOLERANCE then
		table.insert(
			problems,
			string.format("%s pivot is %.2f studs off its PrimaryPart's %s", label, miss, pivotRule)
		)
	end
	for _, name in names or {} do
		if not AssetContracts.find(model, name) then
			table.insert(problems, label .. " is missing " .. name)
		end
	end
end

-- Every broken rule in the placed world, one line each.
function AssetContracts.checkWorld(world, homeCount: number): { string }
	local problems = {}
	if not world then
		return { "missing Workspace/World" }
	end
	checkModel(
		problems,
		"World/Shared",
		world:FindFirstChild("Shared"),
		"centre",
		AssetContracts.shared.names
	)
	local shared = world:FindFirstChild("Shared")
	local spawn = shared and shared:FindFirstChild("Spawn")
	if spawn and spawn.ClassName ~= "SpawnLocation" then
		table.insert(problems, "World/Shared/Spawn is a " .. spawn.ClassName .. ", not a SpawnLocation")
	end

	local fall = world:FindFirstChild(AssetContracts.fallReset)
	if not (fall and fall:IsA("BasePart")) then
		table.insert(problems, "World/" .. AssetContracts.fallReset .. " is missing or not a part")
	end

	local homes = world:FindFirstChild("Homes")
	if not homes then
		table.insert(problems, "missing World/Homes")
		return problems
	end
	local seen = {}
	for _, child in homes:GetChildren() do
		local index = tonumber(string.match(child.Name, "^Home_(%d+)$"))
		if not index then
			table.insert(problems, "World/Homes/" .. child.Name .. " is not named Home_<number>")
		elseif seen[index] then
			table.insert(problems, "two homes are named Home_" .. index)
		else
			seen[index] = true
		end
	end
	for i = 1, homeCount do
		local label = "World/Homes/Home_" .. i
		local home = homes:FindFirstChild("Home_" .. i)
		checkModel(problems, label, home, "top", AssetContracts.home.names)
		if home and home.PrimaryPart then
			local label2 = home:FindFirstChild(AssetContracts.ownerLabel, true)
			if not (label2 and label2:IsA("TextLabel")) then
				table.insert(problems, label .. " is missing a TextLabel named " .. AssetContracts.ownerLabel)
			end
			-- spawn pad and plots must sit on the island's top part
			local pivot = pivotOf(home)
			local pp = home.PrimaryPart
			local rx = halfExtent(pp, pivot.RightVector) + TOLERANCE
			local rz = halfExtent(pp, pivot.LookVector) + TOLERANCE
			for _, name in AssetContracts.home.inside do
				local part = AssetContracts.find(home, name)
				if part and part:IsA("BasePart") then
					local p = pivot:Inverse() * part.CFrame
					if math.abs(p.Position.X) > rx or math.abs(p.Position.Z) > rz then
						table.insert(problems, label .. "/" .. name .. " is off the island")
					end
				elseif part then
					table.insert(problems, label .. "/" .. name .. " is not a part")
				end
			end
		end
	end
	for index in seen do
		if index > homeCount then
			table.insert(
				problems,
				string.format("Home_%d exists but IslandConfig.HomeCount is %d", index, homeCount)
			)
		end
	end
	table.sort(problems)
	return problems
end

export type WorldRules = {
	maxParts: number, -- parts under World/Worlds/<id>, portal and spawn included
	reach: number, -- every part lies within this many flat studs of the pivot
	centers: { [string]: Vector3 }, -- where each world's pivot must be (its ring slot)
}

-- The D26 rules for one placed world (Codex review): the part budget, the
-- reach that keeps worlds streaming apart, the slot position and the small
-- islands' PrimaryParts.
local function checkBigWorld(problems, label: string, model, id: string, rules: WorldRules)
	-- plain numbers: Lune has no global Vector3
	local pivot = pivotOf(model).Position
	local want = rules.centers[id]
	if
		want
		and (math.sqrt((pivot.X - want.X) ^ 2 + (pivot.Z - want.Z) ^ 2) > 1 or math.abs(pivot.Y - want.Y) > 1)
	then
		table.insert(
			problems,
			string.format(
				"%s pivot is at (%.0f, %.0f, %.0f), its slot is (%.0f, %.0f, %.0f)",
				label,
				pivot.X,
				pivot.Y,
				pivot.Z,
				want.X,
				want.Y,
				want.Z
			)
		)
	end
	local parts, far = 0, 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			local cf, s = d.CFrame, d.Size
			-- half the part's footprint along world X and Z
			local hx = (
				math.abs(cf.RightVector.X) * s.X
				+ math.abs(cf.UpVector.X) * s.Y
				+ math.abs(cf.LookVector.X) * s.Z
			) / 2
			local hz = (
				math.abs(cf.RightVector.Z) * s.X
				+ math.abs(cf.UpVector.Z) * s.Y
				+ math.abs(cf.LookVector.Z) * s.Z
			) / 2
			local out = math.sqrt((cf.Position.X - pivot.X) ^ 2 + (cf.Position.Z - pivot.Z) ^ 2)
				+ math.max(hx, hz)
			far = math.max(far, out)
		end
	end
	if parts > rules.maxParts then
		table.insert(problems, string.format("%s has %d parts (most %d)", label, parts, rules.maxParts))
	end
	if far > rules.reach + TOLERANCE then
		table.insert(
			problems,
			string.format("%s reaches %.0f studs from its centre (most %d)", label, far, rules.reach)
		)
	end
	for _, child in model:GetChildren() do
		if
			string.match(child.Name, "^Isle_%d+$") and not (child.ClassName == "Model" and child.PrimaryPart)
		then
			table.insert(problems, label .. "/" .. child.Name .. " must be a Model with a PrimaryPart")
		end
	end
end

-- Every broken rule in the placed Sky Worlds and their hub portals (D25).
-- With `rules` (D26), also each world's budget, reach and slot position.
function AssetContracts.checkSkyWorlds(world, ids: { string }, rules: WorldRules?): { string }
	local problems = {}
	if not world then
		return { "missing Workspace/World" }
	end
	local worlds = world:FindFirstChild("Worlds")
	local portals = world:FindFirstChild("Portals")
	for _, id in ids do
		local label = "World/Worlds/" .. id
		local model = worlds and worlds:FindFirstChild(id)
		checkModel(problems, label, model, AssetContracts.skyWorld.pivot, AssetContracts.skyWorld.names)
		if model and model.ClassName == "Model" and model.PrimaryPart then
			local spawn = model:FindFirstChild("Spawn")
			if spawn and spawn.ClassName == "SpawnLocation" then
				table.insert(problems, label .. "/Spawn must be a Part, not a SpawnLocation")
			elseif spawn and spawn:IsA("BasePart") then
				local pivot = pivotOf(model)
				local pp = model.PrimaryPart
				local p = pivot:Inverse() * spawn.CFrame
				if
					math.abs(p.Position.X) > halfExtent(pp, pivot.RightVector) + TOLERANCE
					or math.abs(p.Position.Z) > halfExtent(pp, pivot.LookVector) + TOLERANCE
				then
					table.insert(problems, label .. "/Spawn is off the island")
				end
			end
			local gate = AssetContracts.find(model, "PortalHome/Gate")
			if gate and not gate:IsA("BasePart") then
				table.insert(problems, label .. "/PortalHome/Gate is not a part")
			end
			if rules then
				checkBigWorld(problems, label, model, id, rules)
			end
		end
		local portal = portals and portals:FindFirstChild(id)
		local gate = portal and portal:FindFirstChild("Gate")
		if not (gate and gate:IsA("BasePart")) then
			table.insert(problems, "World/Portals/" .. id .. " is missing or has no part named Gate")
		end
	end
	table.sort(problems)
	return problems
end

-- 2026-12-16: a cloud type with no model of its own yet borrows another
-- type's (`looks` maps the new id to the type it borrows from). Copies go on
-- the shelf under the new id before the shelf is painted, so each copy wears
-- its own type's colours. A model already on the shelf is never replaced.
-- Returns the ids that got a copy, sorted.
function AssetContracts.borrowLooks(templates, looks: { [string]: string }): { string }
	local made = {}
	local clouds = templates and templates:FindFirstChild("Clouds")
	if not clouds then
		return made
	end
	for id, from in looks do
		local source = clouds:FindFirstChild(from)
		if not clouds:FindFirstChild(id) and source and source:IsA("Model") then
			local copy = source:Clone()
			copy.Name = id
			copy.Parent = clouds
			table.insert(made, id)
		end
	end
	table.sort(made)
	return made
end

-- Every broken rule on the template shelf (Clouds and Plants folders). Each
-- id in `cloudIds` (the enabled cloud types) needs a cloud template too.
function AssetContracts.checkTemplates(templates, cloudIds: { string }?): { string }
	local problems = {}
	if not templates then
		return { "missing Templates" }
	end
	local rules = table.clone(AssetContracts.templates)
	for _, id in cloudIds or {} do
		rules["Clouds/" .. id] = "centre"
	end
	for path, pivotRule in rules do
		checkModel(problems, "Templates/" .. path, AssetContracts.find(templates, path), pivotRule)
	end
	table.sort(problems)
	return problems
end

-- Optional slots (D29, PLAN.md section 24): the code draws a stand-in until
-- Codex puts a model here, so a missing one is fine, but one that is present
-- must keep its contract. Kinds each client draws are copied to
-- ReplicatedStorage/ClientTemplates at start (the shelf itself moves to
-- ServerStorage, which clients cannot see).
AssetContracts.optional = {
	Nimbus = { pivot = "centre", names = { "EyeL", "EyeR" } },
	["Clouds/StormCloud"] = { pivot = "centre" },
	["Storm/StormKing"] = { pivot = "centre" },
}
AssetContracts.clientKinds = { "Nimbus", "Pets" }

export type OptionalIds = { pets: { string }, decor: { string }, hats: { string }, play: { string }? }

-- widest span of the model's parts along its pivot's X and Z (studs)
local function footprint(model): number
	local pivot = pivotOf(model)
	local widest = 0
	for _, axis in { pivot.RightVector, pivot.LookVector } do
		local low, high = math.huge, -math.huge
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				local at = (d.CFrame.Position - pivot.Position):Dot(axis)
				local half = halfExtent(d, axis)
				low = math.min(low, at - half)
				high = math.max(high, at + half)
			end
		end
		if high > low then
			widest = math.max(widest, high - low)
		end
	end
	return widest
end

-- checks every child of Templates/<kind>: a known id, a Model, its pivot
local function checkFolder(problems, templates, kind: string, known: { string }, pivotRule: string)
	local folder = templates:FindFirstChild(kind)
	if not folder then
		return
	end
	for _, child in folder:GetChildren() do
		local label = "Templates/" .. kind .. "/" .. child.Name
		if not table.find(known, child.Name) then
			table.insert(problems, label .. " is not a known id (check the spelling)")
		else
			checkModel(problems, label, child, pivotRule)
		end
	end
end

-- Every broken rule among the optional templates that are present.
function AssetContracts.checkOptional(templates, ids: OptionalIds, decorMaxWidth: number): { string }
	local problems = {}
	if not templates then
		return problems
	end
	for path, rule in AssetContracts.optional do
		local model = AssetContracts.find(templates, path)
		if model then
			checkModel(problems, "Templates/" .. path, model, rule.pivot, rule.names)
		end
	end
	local king = AssetContracts.find(templates, "Storm/StormKing")
	if king and king:FindFirstChild("FaceSad") and not king:FindFirstChild("Face") then
		table.insert(problems, "Templates/Storm/StormKing has FaceSad but no Face to swap it with")
	end
	checkFolder(problems, templates, "Pets", ids.pets, "centre")
	checkFolder(problems, templates, "Decor", ids.decor, "bottom")
	checkFolder(problems, templates, "Play", ids.play or {}, "bottom")
	local decor = templates:FindFirstChild("Decor")
	for _, child in if decor then decor:GetChildren() else {} do
		if child.ClassName == "Model" and child.PrimaryPart then
			local width = footprint(child)
			if width > decorMaxWidth + TOLERANCE then
				table.insert(
					problems,
					string.format(
						"Templates/Decor/%s is %.1f studs across (at most %d)",
						child.Name,
						width,
						decorMaxWidth
					)
				)
			end
		end
	end
	for _, id in ids.hats do
		local hat = AssetContracts.find(templates, "Collectables/" .. id)
		if hat then
			checkModel(problems, "Templates/Collectables/" .. id, hat, "bottom")
		end
	end
	table.sort(problems)
	return problems
end

-- Every enabled SpawnLocation under `root` (Workspace) other than
-- World/Shared/Spawn. Roblox picks randomly among enabled spawns, so a stray
-- one (like Studio's default plate) sends players to the wrong place.
function AssetContracts.checkSpawns(root): { string }
	local problems = {}
	local world = root and root:FindFirstChild("World")
	local shared = world and world:FindFirstChild("Shared")
	local allowed = shared and shared:FindFirstChild("Spawn")
	for _, d in root:GetDescendants() do
		if d.ClassName == "SpawnLocation" and d ~= allowed and d.Enabled then
			table.insert(
				problems,
				d:GetFullName() .. " is an extra enabled SpawnLocation (only World/Shared/Spawn)"
			)
		end
	end
	table.sort(problems)
	return problems
end

-- The hidden critters (D25 slice B): one model per critter id, under
-- World/Critters/<its world>, with a PrimaryPart, its CritterId attribute and
-- at most `maxParts` parts (a phone budget).
function AssetContracts.checkCritters(
	world,
	list: { { id: string, world: string } },
	maxParts: number
): { string }
	local problems = {}
	local root = world and world:FindFirstChild("Critters")
	if not root then
		return { "missing World/Critters" }
	end
	for _, def in list do
		local label = "World/Critters/" .. def.world .. "/" .. def.id
		local folder = root:FindFirstChild(def.world)
		local model = folder and folder:FindFirstChild(def.id)
		if not model then
			table.insert(problems, "missing " .. label)
		elseif model.ClassName ~= "Model" or not model.PrimaryPart then
			table.insert(problems, label .. " must be a Model with a PrimaryPart")
		else
			if model:GetAttribute("CritterId") ~= def.id then
				table.insert(problems, label .. " needs the attribute CritterId = " .. def.id)
			end
			local parts = 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
				end
			end
			if parts > maxParts then
				table.insert(problems, string.format("%s has %d parts (most %d)", label, parts, maxParts))
			end
		end
	end
	table.sort(problems)
	return problems
end

return AssetContracts

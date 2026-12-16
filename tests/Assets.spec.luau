-- Checks the snapshot of the hand-placed world and the template shelf in
-- assets/ (D12, D18) with the same rules the game runs at startup
-- (src/server/AssetContracts), and that those rules catch broken models.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local AssetContracts = require("../src/server/AssetContracts")
local IslandConfig = require("../src/shared/Config/IslandConfig")
local CritterConfig = require("../src/shared/Config/CritterConfig")
local CloudTypes = require("../src/shared/Config/CloudTypes")
local WorldConfig = require("../src/shared/Config/WorldConfig")
local Worlds = require("../src/shared/Worlds")
local DecorConfig = require("../src/shared/Config/DecorConfig")
local CollectableConfig = require("../src/shared/Config/CollectableConfig")
local PlayConfig = require("../src/shared/Config/PlayConfig")

local Instance, CFrame, Vector3 = roblox.Instance, roblox.CFrame, roblox.Vector3

local tests = {}

-- WorldConfig.Order without the hub
local SKY_IDS = {}
for _, id in WorldConfig.Order do
	if id ~= WorldConfig.Hub then
		table.insert(SKY_IDS, id)
	end
end

-- the enabled cloud types, each of which needs a template (D26)
local CLOUD_IDS = {}
for id, def in CloudTypes do
	if def.enabled then
		table.insert(CLOUD_IDS, id)
	end
end

local function load(path: string): any
	local file = "assets/" .. path .. ".rbxm"
	assert(fs.isFile(file), "missing snapshot " .. file .. " (see assets/README.md)")
	local roots = roblox.deserializeModel(fs.readFile(file))
	assert(#roots == 1, file .. " should hold exactly one instance")
	return roots[1]
end

local function folder(name: string, parent: any?): any
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- World as the place holds it, rebuilt from the snapshot files
local function loadWorld(): any
	local world = folder("World")
	load("World/Shared").Parent = world
	load("World/FallReset").Parent = world
	-- Sky Worlds and their hub portals (D25)
	for _, kind in { "Worlds", "Portals", "Critters" } do
		local f = folder(kind, world)
		if fs.isDir("assets/World/" .. kind) then
			for _, name in fs.readDir("assets/World/" .. kind) do
				local id = string.match(name, "^(.+)%.rbxm$")
				if id then
					load("World/" .. kind .. "/" .. id).Parent = f
				end
			end
		end
	end
	local homes = folder("Homes", world)
	for _, name in fs.readDir("assets/World/Homes") do
		local home = string.match(name, "^(Home_%d+)%.rbxm$")
		if home then
			load("World/Homes/" .. home).Parent = homes
		end
	end
	return world
end

local function loadTemplates(): any
	local templates = folder("Templates")
	local borrowed = {}
	for id, def in CloudTypes do
		if def.enabled and def.lookFrom then
			borrowed[id] = def.lookFrom
		end
	end
	for _, kind in { "Clouds", "Plants" } do
		local f = folder(kind, templates)
		for _, name in fs.readDir("assets/Templates/" .. kind) do
			local model = string.match(name, "^(.+)%.rbxm$")
			if model then
				load("Templates/" .. kind .. "/" .. model).Parent = f
			end
		end
	end
	-- as Assets.init does at startup: new types borrow a model
	AssetContracts.borrowLooks(templates, borrowed)
	return templates
end

local function expectProblem(problems: { string }, needle: string)
	for _, p in problems do
		if string.find(p, needle, 1, true) then
			return
		end
	end
	error("expected a problem mentioning '" .. needle .. "', got: " .. table.concat(problems, "; "))
end

tests["Assets: the placed world meets every contract"] = function()
	local problems = AssetContracts.checkWorld(loadWorld(), IslandConfig.HomeCount)
	assert(#problems == 0, table.concat(problems, "\n"))
end

tests["Assets: the template shelf meets every contract"] = function()
	local problems = AssetContracts.checkTemplates(loadTemplates(), CLOUD_IDS)
	assert(#problems == 0, table.concat(problems, "\n"))
end

tests["Assets: the Sky Worlds and their portals meet every contract (D25)"] = function()
	local problems = AssetContracts.checkSkyWorlds(loadWorld(), SKY_IDS)
	assert(#problems == 0, table.concat(problems, "\n"))
end

tests["Assets: a Sky World without a Spawn or portal is reported"] = function()
	local world = loadWorld()
	world.Worlds.CandySky.Spawn:Destroy()
	world.Portals.StarryNight.Gate:Destroy()
	local problems = AssetContracts.checkSkyWorlds(world, SKY_IDS)
	expectProblem(problems, "World/Worlds/CandySky is missing Spawn")
	expectProblem(problems, "World/Portals/StarryNight is missing")
end

-- the D26 rules (PLAN.md section 21): budget, reach and slot position
local function worldRules(): any
	local centers = {}
	for id, def in WorldConfig.Worlds do
		if def.slot then
			local x, z = Worlds.slotCenter(WorldConfig :: any, def.slot)
			centers[id] = Vector3.new(x, WorldConfig.GroundY, z)
		end
	end
	return { maxParts = WorldConfig.MaxWorldParts, reach = WorldConfig.Reach, centers = centers }
end

tests["Assets: every Sky World fits its budget, reach and ring slot (D26)"] = function()
	local problems = AssetContracts.checkSkyWorlds(loadWorld(), SKY_IDS, worldRules())
	assert(#problems == 0, table.concat(problems, "\n"))
	-- and each has three small islands, a bounce cloud tagged Bounce, and bridges
	local world = loadWorld()
	for _, id in SKY_IDS do
		local model = world.Worlds[id]
		for n = 1, 3 do
			assert(model:FindFirstChild("Isle_" .. n), id .. " has Isle_" .. n)
		end
		local pad = model:FindFirstChild("BounceCloud") and model.BounceCloud:FindFirstChild("Pad")
		assert(pad and pad:HasTag("Bounce"), id .. " has a tagged bounce pad")
		local h = pad:GetAttribute("BounceHeight")
		assert(type(h) == "number" and h > 0 and h <= WorldConfig.BounceMaxHeight, id .. " bounce height")
		assert(#model.Bridges:GetChildren() == 2, id .. " has two bridges")
	end
end

tests["Assets: a world moved off its slot, or too big, is reported (D26)"] = function()
	local world = loadWorld()
	local id = SKY_IDS[1]
	local top = world.Worlds[id].PrimaryPart -- the pivot follows the PrimaryPart (no PivotTo in Lune)
	top.CFrame = top.CFrame + Vector3.new(50, 0, 0)
	local rules = worldRules()
	rules.maxParts = 10
	rules.reach = 100
	local problems = AssetContracts.checkSkyWorlds(world, SKY_IDS, rules)
	expectProblem(problems, "World/Worlds/" .. id .. " pivot is at")
	expectProblem(problems, "parts (most 10)")
	expectProblem(problems, "studs from its centre (most 100)")
end

tests["Assets: every critter is placed and meets its contract (D25)"] = function()
	local problems =
		AssetContracts.checkCritters(loadWorld(), CritterConfig.List :: any, CritterConfig.MaxParts)
	assert(#problems == 0, table.concat(problems, "\n"))
end

tests["Assets: a missing or mislabelled critter is reported"] = function()
	local world = loadWorld()
	world.Critters.Meadow.Bunny:Destroy()
	world.Critters.StarryNight.Owl:SetAttribute("CritterId", "Wrong")
	local problems = AssetContracts.checkCritters(world, CritterConfig.List :: any, CritterConfig.MaxParts)
	expectProblem(problems, "missing World/Critters/Meadow/Bunny")
	expectProblem(problems, "World/Critters/StarryNight/Owl needs the attribute CritterId")
end

tests["Assets: there are exactly HomeCount homes"] = function()
	local homes = loadWorld():FindFirstChild("Homes"):GetChildren()
	assert(#homes == IslandConfig.HomeCount, #homes .. " homes, HomeCount is " .. IslandConfig.HomeCount)
end

tests["Assets: the check catches a missing plot"] = function()
	local world = loadWorld()
	world.Homes.Home_3.Plots.Plot_4.Parent = nil
	expectProblem(AssetContracts.checkWorld(world, IslandConfig.HomeCount), "Home_3 is missing Plots/Plot_4")
end

tests["Assets: the check catches a missing or extra home"] = function()
	local world = loadWorld()
	world.Homes.Home_8.Parent = nil
	expectProblem(AssetContracts.checkWorld(world, IslandConfig.HomeCount), "missing World/Homes/Home_8")
	local extra = world.Homes.Home_1:Clone()
	extra.Name = "Home_9"
	extra.Parent = world.Homes
	expectProblem(AssetContracts.checkWorld(world, IslandConfig.HomeCount), "Home_9 exists")
end

tests["Assets: the check catches a missing fall reset"] = function()
	local world = loadWorld()
	world.FallReset.Parent = nil
	expectProblem(AssetContracts.checkWorld(world, IslandConfig.HomeCount), "FallReset")
end

tests["Assets: the check catches a pivot off its rule"] = function()
	local world = loadWorld()
	local home = world.Homes.Home_2
	home.PrimaryPart.PivotOffset = CFrame.new(0, 5, 0)
	expectProblem(AssetContracts.checkWorld(world, IslandConfig.HomeCount), "Home_2 pivot is")
	local templates = loadTemplates()
	templates.Plants.SunMelon.PrimaryPart.PivotOffset = CFrame.new(0, 1, 0)
	expectProblem(AssetContracts.checkTemplates(templates, CLOUD_IDS), "SunMelon pivot is")
end

tests["Assets: the check catches a plot moved off its island"] = function()
	local world = loadWorld()
	local plot = world.Homes.Home_5.Plots.Plot_1
	plot.CFrame = plot.CFrame + Vector3.new(0, 0, 60)
	expectProblem(AssetContracts.checkWorld(world, IslandConfig.HomeCount), "Plot_1 is off the island")
end

tests["Assets: the check catches a missing template"] = function()
	local templates = loadTemplates()
	templates.Clouds.Windy.Parent = nil
	expectProblem(AssetContracts.checkTemplates(templates, CLOUD_IDS), "missing Templates/Clouds/Windy")
end

tests["Assets: every enabled cloud type needs a template (D26)"] = function()
	local templates = loadTemplates()
	templates.Clouds.StarPuff.Parent = nil
	expectProblem(AssetContracts.checkTemplates(templates, CLOUD_IDS), "missing Templates/Clouds/StarPuff")
	assert(#AssetContracts.checkTemplates(loadTemplates(), CLOUD_IDS) == 0, "the full shelf passes")
end

tests["Assets: a new cloud type borrows a model and never replaces its own"] = function()
	local templates = folder("Templates")
	local clouds = folder("Clouds", templates)
	local sunny = load("Templates/Clouds/Sunny")
	sunny.Parent = clouds
	local own = load("Templates/Clouds/Windy")
	own.Parent = clouds
	local made =
		AssetContracts.borrowLooks(templates, { SunbowCloud = "Sunny", Windy = "Sunny", Ghost = "Missing" })
	assert(#made == 1 and made[1] == "SunbowCloud", "only the type with no model gets a copy")
	assert(clouds.SunbowCloud ~= sunny and clouds.Sunny == sunny, "a copy, the original stays")
	assert(clouds.Windy == own, "an own model is never replaced")
	assert(clouds:FindFirstChild("Ghost") == nil, "nothing to borrow, nothing made")
	assert(#AssetContracts.borrowLooks(nil, { A = "Sunny" }) == 0, "no shelf is fine")
	-- every borrowed look names a real shelf model
	for id, def in CloudTypes do
		if def.lookFrom then
			assert(
				fs.isFile("assets/Templates/Clouds/" .. def.lookFrom .. ".rbxm"),
				id .. " borrows a missing model"
			)
		end
	end
end

-- Optional slots (D29): a stand-in shows until Codex adds the model, so only a
-- model that is present is checked.
local OPTIONAL_IDS = (function()
	local decor, hats = {}, {}
	for id in (DecorConfig :: any).Items do
		table.insert(decor, id)
	end
	for id, item in (CollectableConfig :: any).Items do
		if item.slot == "hat" then
			table.insert(hats, id)
		end
	end
	return { pets = CLOUD_IDS, decor = decor, hats = hats, play = (PlayConfig :: any).Pieces }
end)()
local DECOR_WIDTH = (DecorConfig :: any).MaxModelWidth

-- a one-part model of `size` studs, its pivot on the part's centre, top or bottom
local function dummy(name: string, size: Vector3, pivot: string, parent: any?): any
	local model = Instance.new("Model")
	model.Name = name
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = size
	body.Parent = model
	model.PrimaryPart = body
	local y = ({ centre = 0, top = 1, bottom = -1 })[pivot] * size.Y / 2
	body.PivotOffset = CFrame.new(0, y, 0)
	model.Parent = parent
	return model
end

local function withPart(model: any, name: string): any
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(0.3, 0.3, 0.3)
	p.Parent = model
	return model
end

-- a shelf holding a good model in every optional slot
local function fullOptionalShelf(): any
	local templates = loadTemplates()
	withPart(withPart(dummy("Nimbus", Vector3.new(2.5, 2.5, 2.5), "centre", templates), "EyeL"), "EyeR")
	dummy("StormCloud", Vector3.new(5, 4, 5), "centre", templates.Clouds)
	local storm = folder("Storm", templates)
	local king = dummy("StormKing", Vector3.new(30, 16, 20), "centre", storm)
	folder("Face", king)
	folder("FaceSad", king)
	dummy("Sunny", Vector3.new(2.5, 2.5, 2.5), "centre", folder("Pets", templates))
	dummy("Lamp", Vector3.new(2, 5, 2), "bottom", folder("Decor", templates))
	dummy("CloudHat", Vector3.new(2, 2, 2), "bottom", folder("Collectables", templates))
	dummy("JellyCube", Vector3.new(7, 5, 7), "bottom", folder("Play", templates))
	return templates
end

tests["Assets: optional slots are fine empty and pass when filled well (D29)"] = function()
	local empty = AssetContracts.checkOptional(loadTemplates(), OPTIONAL_IDS, DECOR_WIDTH)
	assert(#empty == 0, "today's shelf: " .. table.concat(empty, "; "))
	local full = AssetContracts.checkOptional(fullOptionalShelf(), OPTIONAL_IDS, DECOR_WIDTH)
	assert(#full == 0, "a good full shelf: " .. table.concat(full, "; "))
	assert(table.find(AssetContracts.clientKinds, "Nimbus"), "clients draw Nimbus")
	assert(table.find(AssetContracts.clientKinds, "Pets"), "clients draw pets")
end

tests["Assets: a broken optional model is reported (D29)"] = function()
	local function problems(mutate: (any) -> ()): { string }
		local templates = fullOptionalShelf()
		mutate(templates)
		return AssetContracts.checkOptional(templates, OPTIONAL_IDS, DECOR_WIDTH)
	end
	expectProblem(
		problems(function(t)
			t.Nimbus.EyeR.Parent = nil
		end),
		"Templates/Nimbus is missing EyeR"
	)
	expectProblem(
		problems(function(t)
			t.Pets.Sunny.Name = "Sunnny"
		end),
		"Pets/Sunnny is not a known id"
	)
	expectProblem(
		problems(function(t)
			t.Decor.Lamp.PrimaryPart.PivotOffset = CFrame.new()
		end),
		"Decor/Lamp pivot is"
	)
	expectProblem(
		problems(function(t)
			t.Decor.Lamp.PrimaryPart.Size = Vector3.new(18, 5, 2)
			t.Decor.Lamp.PrimaryPart.PivotOffset = CFrame.new(0, -2.5, 0)
		end),
		"Decor/Lamp is 18.0 studs across"
	)
	expectProblem(
		problems(function(t)
			t.Storm.StormKing.Face.Parent = nil
		end),
		"FaceSad but no Face"
	)
	expectProblem(
		problems(function(t)
			t.Collectables.CloudHat.PrimaryPart.PivotOffset = CFrame.new()
		end),
		"Collectables/CloudHat pivot is"
	)
	expectProblem(
		problems(function(t)
			t.Play.JellyCube.Name = "JelyCube"
		end),
		"Play/JelyCube is not a known id"
	)
	expectProblem(
		problems(function(t)
			t.Clouds.StormCloud.PrimaryPart = nil
		end),
		"StormCloud has no PrimaryPart"
	)
end

-- Players must only ever spawn on the shared island: any other enabled
-- SpawnLocation (like a stray default one under the island) is a problem.
tests["Assets: an extra enabled SpawnLocation is reported"] = function()
	local root = folder("Workspace")
	local world = loadWorld()
	world.Parent = root
	assert(#AssetContracts.checkSpawns(root) == 0, "the placed world alone should have one spawn")

	local stray = Instance.new("SpawnLocation")
	stray.Name = "SpawnLocation"
	stray.Parent = root
	expectProblem(AssetContracts.checkSpawns(root), "SpawnLocation")

	stray.Enabled = false
	assert(#AssetContracts.checkSpawns(root) == 0, "a disabled SpawnLocation is harmless")
end

return tests

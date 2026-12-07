-- ArtChoice keeps exactly one art folder on a cloud clone (D20).
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local ArtChoice = require("../src/server/ArtChoice")

local Instance = roblox.Instance

local tests = {}

local function cloud(withMesh: boolean, withParts: boolean): any
	local model = Instance.new("Model")
	model.Name = "Sunny"
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Parent = model
	for _, pair in { { withMesh, "MeshArt" }, { withParts, "PartArt" } } do
		if pair[1] then
			local f = Instance.new("Folder")
			f.Name = pair[2]
			f.Parent = model
		end
	end
	return model
end

local function has(model: any, name: string): boolean
	return model:FindFirstChild(name) ~= nil
end

tests["ArtChoice: Mesh keeps MeshArt only"] = function()
	local m = cloud(true, true)
	assert(ArtChoice.apply(m, "Mesh") == nil, "no warning expected")
	assert(has(m, "MeshArt") and not has(m, "PartArt"), "should keep only MeshArt")
	assert(has(m, "Body"), "Body (the PrimaryPart) must stay")
end

tests["ArtChoice: Parts keeps PartArt only"] = function()
	local m = cloud(true, true)
	assert(ArtChoice.apply(m, "Parts") == nil, "no warning expected")
	assert(has(m, "PartArt") and not has(m, "MeshArt"), "should keep only PartArt")
end

tests["ArtChoice: a template without art folders is untouched"] = function()
	local m = cloud(false, false)
	assert(ArtChoice.apply(m, "Mesh") == nil, "no warning expected")
	assert(#m:GetChildren() == 1, "only Body should remain, untouched")
end

tests["ArtChoice: a missing choice falls back to the other folder, with a warning"] = function()
	local m = cloud(false, true)
	local warning = ArtChoice.apply(m, "Mesh")
	assert(
		type(warning) == "string" and string.find(warning, "Sunny", 1, true),
		"warning should name the model"
	)
	assert(has(m, "PartArt"), "should fall back to PartArt")
end

tests["ArtChoice: an unknown choice uses Parts, with a warning"] = function()
	local m = cloud(true, true)
	local warning = ArtChoice.apply(m, "mesh")
	assert(
		type(warning) == "string" and string.find(warning, "unknown", 1, true),
		"warning should say unknown"
	)
	assert(has(m, "PartArt") and not has(m, "MeshArt"), "a typo should fall back to PartArt")
end

-- the real Sunny snapshot (D20): both looks present, and each choice leaves one
tests["ArtChoice: the Sunny snapshot switches between its two looks"] = function()
	local function load(): any
		return roblox.deserializeModel(fs.readFile("assets/Templates/Clouds/Sunny.rbxm"))[1]
	end
	local mesh = load()
	assert(ArtChoice.apply(mesh, "Mesh") == nil, "no warning expected for Mesh")
	local meshPart = mesh:FindFirstChild("MeshArt") and mesh.MeshArt:FindFirstChildWhichIsA("MeshPart")
	assert(meshPart and not has(mesh, "PartArt"), "Mesh should keep MeshArt with its MeshPart")
	assert(mesh.PrimaryPart == mesh:FindFirstChild("Body"), "Body stays the PrimaryPart")

	local parts = load()
	assert(ArtChoice.apply(parts, "Parts") == nil, "no warning expected for Parts")
	assert(parts.PartArt:FindFirstChild("BodyVisual"), "the Part look needs its visible body ball")
	assert(not has(parts, "MeshArt"), "Parts should drop MeshArt")
end

return tests

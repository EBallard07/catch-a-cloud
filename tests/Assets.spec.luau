-- Checks the snapshot of the Studio-built models in assets/ (D12) against the
-- same contracts the game checks at startup (src/server/AssetContracts).
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local AssetContracts = require("../src/server/AssetContracts")

local tests = {}

local function load(path: string): any
	local file = "assets/" .. path .. ".rbxm"
	assert(fs.isFile(file), "missing snapshot " .. file .. " (see assets/README.md)")
	local roots = roblox.deserializeModel(fs.readFile(file))
	assert(#roots == 1, file .. " should hold exactly one model")
	return roots[1]
end

local function find(root: any, path: string): any
	local node = root
	for name in string.gmatch(path, "[^/]+") do
		node = node and node:FindFirstChild(name)
	end
	return node
end

for path, names in AssetContracts.templates do
	tests["Assets: " .. path .. " meets its contract"] = function()
		local model = load(path)
		assert(model.ClassName == "Model", path .. " is a " .. model.ClassName)
		assert(model.PrimaryPart, path .. " has no PrimaryPart")
		for _, name in names do
			assert(find(model, name), path .. " is missing " .. name)
		end
	end

	-- scripts place templates by pivot, which must sit at the template's origin
	-- (with a PrimaryPart, the pivot is PrimaryPart.CFrame * PivotOffset)
	tests["Assets: " .. path .. " pivots at its origin"] = function()
		local model = load(path)
		local pp = model.PrimaryPart
		local pivot = (pp.CFrame * pp.PivotOffset).Position
		assert(pivot.Magnitude < 1e-3, string.format("%s pivot is off origin by %.3f", path, pivot.Magnitude))
	end
end

tests["Assets: the home island has a TextLabel owner sign"] = function()
	local label = load("Islands/Home"):FindFirstChild(AssetContracts.ownerLabel, true)
	assert(label and label.ClassName == "TextLabel", "no TextLabel named " .. AssetContracts.ownerLabel)
end

return tests

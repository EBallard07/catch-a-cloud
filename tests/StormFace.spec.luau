--!strict
-- The Storm King's dizzy face (D29): hidden at first, swapped in when driven off.
local roblox = require("@lune/roblox")
local StormFace = require("../src/server/StormFace")

local Instance = roblox.Instance
local tests = {}

local function king(): any
	local model = Instance.new("Model")
	local face = Instance.new("Folder")
	face.Name = "Face"
	face.Parent = model
	local eye = Instance.new("Part")
	eye.Transparency = 0.2 -- the artist's own see-through, kept
	eye.Parent = face
	local sad = Instance.new("Part")
	sad.Name = "FaceSad"
	sad.Parent = model
	local decal = Instance.new("Decal")
	decal.Parent = sad
	return model
end

tests["StormFace: the dizzy face hides at start and swaps in when driven off"] = function()
	local m = king()
	local eye = m.Face:GetChildren()[1]
	StormFace.set(m, false)
	assert(math.abs(eye.Transparency - 0.2) < 1e-6, "normal face keeps its own look")
	assert(m.FaceSad.Transparency == 1 and m.FaceSad.Decal.Transparency == 1, "dizzy face hidden")
	StormFace.set(m, true)
	assert(eye.Transparency == 1, "normal face hidden when driven off")
	assert(m.FaceSad.Transparency == 0 and m.FaceSad.Decal.Transparency == 0, "dizzy face shown")
	StormFace.set(m, false)
	assert(math.abs(eye.Transparency - 0.2) < 1e-6, "restored to the artist's own transparency")
end

tests["StormFace: a King without FaceSad is left alone"] = function()
	local m = Instance.new("Model")
	local face = Instance.new("Part")
	face.Name = "Face"
	face.Parent = m
	StormFace.set(m, true)
	assert(face.Transparency == 0, "stand-in untouched")
	StormFace.set(nil, true) -- no King: nothing happens
end

return tests

--!nocheck
-- Keeps one of a template's art folders, PartArt or MeshArt, on a fresh clone
-- (D20, ArtConfig.CloudArt). Uses only instance calls Lune also has, so
-- tests/ArtChoice.spec runs the same code.
-- (nocheck: Lune's instances and Roblox's are different types to the checker.)

local ArtChoice = {}

ArtChoice.folders = { Mesh = "MeshArt", Parts = "PartArt" }

-- Applies `choice` ("Mesh" or "Parts") to `model`, removing the art folder
-- that was not chosen. Returns a warning message when the result differs from
-- what was asked for, otherwise nil. A model with neither folder is untouched.
function ArtChoice.apply(model, choice: string): string?
	local mesh = model:FindFirstChild(ArtChoice.folders.Mesh)
	local parts = model:FindFirstChild(ArtChoice.folders.Parts)
	if not mesh and not parts then
		return nil
	end

	-- An unknown choice (a typo in ArtConfig) falls back to Parts, the look
	-- that has always been playtested, and says so.
	local warning = nil
	if choice ~= "Mesh" and choice ~= "Parts" then
		warning = string.format("%s: unknown CloudArt %q, using Parts", model.Name, tostring(choice))
		choice = "Parts"
	end

	local keep, drop = mesh, parts
	if choice == "Parts" then
		keep, drop = parts, mesh
	end
	if not keep then
		-- the chosen look is missing: show the other one rather than nothing
		warning = string.format("%s has no %s, using %s", model.Name, ArtChoice.folders[choice], drop.Name)
		drop = nil
	end
	if drop then
		drop:Destroy()
	end
	return warning
end

return ArtChoice

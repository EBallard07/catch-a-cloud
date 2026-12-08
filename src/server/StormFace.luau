--!nocheck
-- The Storm King's faces (D29, PLAN.md section 24). Codex's StormKing may hold
-- a dizzy `FaceSad` beside its `Face`: the sad one stays hidden until the King
-- is driven off. Each part's own transparency is kept in an attribute, so
-- showing it again restores it. Models without FaceSad (the stand-in) are left
-- alone. Uses only calls Lune's roblox library also has (tests/StormFace.spec).
-- (nocheck: Lune's instances and Roblox's are different types to the checker.)

local StormFace = {}

local function setShown(group, shown: boolean)
	if not group then
		return
	end
	local parts = group:GetDescendants()
	table.insert(parts, group)
	for _, d in parts do
		if d:IsA("BasePart") or d:IsA("Decal") then
			local own = d:GetAttribute("ArtTransparency")
			if own == nil then
				own = d.Transparency
				d:SetAttribute("ArtTransparency", own)
			end
			d.Transparency = if shown then own else 1
		end
	end
end

-- Shows the dizzy face (and hides the normal one) when `dizzy`, else the reverse.
function StormFace.set(model, dizzy: boolean)
	if model and model:FindFirstChild("FaceSad") then
		setShown(model:FindFirstChild("Face"), not dizzy)
		setShown(model:FindFirstChild("FaceSad"), dizzy)
	end
end

return StormFace

--!strict
-- Paints a home island in its owner's island theme (D7), or back to its own
-- colours. Each part remembers its own colour and material the first time it
-- is themed (BaseColor, BaseMaterial attributes), so "Plain island" and a
-- freed island go back exactly. Only the island's ground, edge, rocks, fence
-- and grown land change: plots, pens, decor and floating clouds keep theirs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local IslandTheme = require(Shared:WaitForChild("IslandTheme"))

local IslandPaint = {}

-- the folders whose parts can be themed; anything else on the island is left alone
local THEMED = { Fence = true, IslandGrowth = true }

local function themedParts(model: Model): { BasePart }
	local out = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(out, child)
		elseif THEMED[child.Name] then
			for _, d in child:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(out, d)
				end
			end
		end
	end
	return out
end

-- `worldId`: the theme's Sky World, or nil for the island's own colours.
function IslandPaint.apply(model: Model, worldId: string?)
	for _, p in themedParts(model) do
		local role = IslandTheme.roleOf(p.Name, p:GetAttribute("ThemeRole"))
		if role then
			if p:GetAttribute("BaseColor") == nil then
				p:SetAttribute("BaseColor", p.Color)
				p:SetAttribute("BaseMaterial", p.Material.Name)
			end
			local paint = IslandTheme.paint(worldId, role)
			if paint then
				p.Color = Color3.fromRGB(paint.color[1], paint.color[2], paint.color[3])
				local ok, material = pcall(function()
					return (Enum.Material :: any)[paint.material]
				end)
				p.Material = if ok and material then material else Enum.Material.SmoothPlastic
			else
				p.Color = p:GetAttribute("BaseColor") :: Color3
				local ok, material = pcall(function()
					return (Enum.Material :: any)[p:GetAttribute("BaseMaterial")]
				end)
				if ok and material then
					p.Material = material
				end
			end
		end
	end
	model:SetAttribute("IslandTheme", worldId)
end

return IslandPaint

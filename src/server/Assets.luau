--!strict
-- The world's models (D12): real Models built in Roblox Studio and kept in
-- ServerStorage/Assets in the place (not in the Rojo project, so `rojo serve`
-- never touches them). Scripts clone and place them; they never build parts.
--
-- Each template's pivot is its origin: islands at the top-surface centre,
-- clouds at the body centre, plants at the base. Islands face -Z toward the
-- shared island. `check` lists every name the scripts rely on (PLAN.md 13).

local ServerStorage = game:GetService("ServerStorage")

local Assets = {}

-- The names each template must contain, as paths below the template.
local CONTRACTS: { [string]: { string } } = {
	["Islands/Shared"] = { "Spawn" },
	["Islands/Home"] = {
		"SpawnPad",
		"Plots/Plot_1",
		"Plots/Plot_2",
		"Plots/Plot_3",
		"Plots/Plot_4",
		"Plots/Plot_5",
		"Plots/Plot_6",
	},
	["Clouds/Sunny"] = {},
	["Clouds/Rainy"] = {},
	["Clouds/Windy"] = {},
	["Plants/SunMelon"] = {},
	["Plants/RainLily"] = {},
	["Plants/BreezeBerry"] = {},
}

local function find(root: Instance?, path: string): Instance?
	local node = root
	for name in string.gmatch(path, "[^/]+") do
		node = node and node:FindFirstChild(name)
	end
	return node
end

-- The template at `path` (for example "Clouds/Sunny"), or nil.
function Assets.template(path: string): Model?
	local node = find(ServerStorage:FindFirstChild("Assets"), path)
	return if node and node:IsA("Model") then node else nil
end

-- A fresh copy of the template at `path`, or nil with a warning naming it.
function Assets.clone(path: string): Model?
	local template = Assets.template(path)
	if not template then
		warn("[Assets] missing model ServerStorage/Assets/" .. path)
		return nil
	end
	return template:Clone()
end

-- Every broken contract, one line each; empty when all is well.
function Assets.check(): { string }
	local problems = {}
	for path, names in CONTRACTS do
		local template = Assets.template(path)
		if not template then
			table.insert(problems, "missing model " .. path)
		else
			if not template.PrimaryPart then
				table.insert(problems, path .. " has no PrimaryPart")
			end
			for _, name in names do
				if not find(template, name) then
					table.insert(problems, path .. " is missing " .. name)
				end
			end
		end
	end
	local home = Assets.template("Islands/Home")
	if home and not home:FindFirstChild("OwnerLabel", true) then
		table.insert(problems, "Islands/Home is missing a TextLabel named OwnerLabel")
	end
	table.sort(problems)
	return problems
end

return Assets

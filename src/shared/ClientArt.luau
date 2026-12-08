--!strict
-- Codex's models that each client draws itself (D29, PLAN.md section 24): the
-- server copies Templates/Nimbus and Templates/Pets to
-- ReplicatedStorage/ClientTemplates at start. `clone` returns a fresh copy of
-- the model at `path` (for example "Pets/Sunny"), or nil, and the caller keeps
-- its own stand-in.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientArt = {}

local shelf: Instance? = nil
local looked = false

function ClientArt.clone(path: string): Model?
	if not looked then
		looked = true -- wait once only; without the shelf, stand-ins it is
		shelf = ReplicatedStorage:WaitForChild("ClientTemplates", 5)
	end
	local node: Instance? = shelf
	for name in string.gmatch(path, "[^/]+") do
		node = if node then node:FindFirstChild(name) else nil
	end
	if node and node:IsA("Model") and node.PrimaryPart then
		return node:Clone()
	end
	return nil
end

return ClientArt

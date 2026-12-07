-- Copies Home_1 onto every other home island (D18), keeping each home's
-- position, rotation and name. Paste into Studio's command bar (View >
-- Command Bar) in Edit mode and press Enter. Ctrl+Z undoes it.
--
-- It replaces Home_2 and up, so any change made only on those homes is lost.
-- Edit Home_1, then run this to make all homes match.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local homes = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("Homes")
local source = homes and homes:FindFirstChild("Home_1")
assert(source and source:IsA("Model"), "Workspace/World/Homes/Home_1 not found")

local recording = ChangeHistoryService:TryBeginRecording("Copy Home_1 to all homes")
local copied = {}
for _, target in homes:GetChildren() do
	if target ~= source and target:IsA("Model") and string.match(target.Name, "^Home_%d+$") then
		local pivot = target:GetPivot()
		local copy = source:Clone()
		copy.Name = target.Name
		copy:PivotTo(pivot)
		target:Destroy()
		copy.Parent = homes
		table.insert(copied, copy.Name)
	end
end
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
table.sort(copied)
print("[CopyHome] copied Home_1 onto " .. #copied .. " homes: " .. table.concat(copied, ", "))

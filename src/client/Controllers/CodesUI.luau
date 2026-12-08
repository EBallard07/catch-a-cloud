--!strict
-- The Codes window (D28b): type a limited-time code and tap Redeem. The server
-- decides everything (CodeService); this only shows the answer in words a
-- young player understands. Plain on purpose: Codex designs the UI look.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))
local CollectableConfig = require(Shared.Config:WaitForChild("CollectableConfig"))
local DecorConfig = require(Shared.Config:WaitForChild("DecorConfig"))

local Controllers = script.Parent
local HudController = require(Controllers:WaitForChild("HudController"))

local CodesUI = {}

local C = UiKit.Colors

local REASONS = {
	unknown = "That code doesn't exist. Check the spelling!",
	not_yet = "That code isn't ready yet. Try again soon!",
	expired = "That code has ended. Watch for new ones!",
	used = "You already used that code.",
	too_high = "That code is for newer islands. Yours has grown past it!",
	full = "You've used a lot of codes! This one can't be saved.",
	cooldown = "Slow down a little, then try again.",
	not_ready = "Still loading. Try again in a moment.",
}

-- "100 ☀️ + 1 Sun Lamp" from a reward table.
local function describe(r: any): string
	local parts = {}
	if type(r) ~= "table" then
		return "a gift"
	end
	if (r.sunbeams or 0) > 0 then
		table.insert(parts, string.format("%d %s", r.sunbeams, UiKit.Icons.Sunbeams))
	end
	if (r.fluff or 0) > 0 then
		table.insert(parts, string.format("%d %s", r.fluff, UiKit.Icons.Fluff))
	end
	for id, count in r.decor or {} do
		local item = DecorConfig.Items[id]
		if item and count > 0 then
			table.insert(parts, string.format("%d %s", count, item.displayName))
		end
	end
	for id, count in r.items or {} do
		local item = (CollectableConfig :: any).Items[id]
		if item and count > 0 then
			table.insert(parts, string.format("%d %s", count, item.displayName))
		end
	end
	return if #parts > 0 then table.concat(parts, " + ") else "a gift"
end

function CodesUI.start()
	local gui = HudController.getGui()
	local open = Instance.new("TextButton")
	open.Name = "CodesButton"
	open.Text = "Codes"
	HudController.addMenuButton(open, UiKit.Icons.Codes, C.Sun, 6)

	local panel = Instance.new("Frame")
	panel.Name = "CodesPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.9, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = C.Cream
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(380, math.huge)
	limit.Parent = panel
	local pad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[side] = UDim.new(0, 14)
	end
	pad.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 32)
	title.TextScaled = true
	title.Text = "Codes " .. UiKit.Icons.Codes
	title.LayoutOrder = 0
	title.Parent = panel
	UiKit.styleText(title, C.Ink)
	UiKit.skinPanel(panel, C.Sun, title)

	local box = Instance.new("TextBox")
	box.Name = "CodeBox"
	box.LayoutOrder = 1
	box.Size = UDim2.new(1, 0, 0, 48)
	box.BackgroundColor3 = C.White
	box.PlaceholderText = "Type a code"
	box.Text = ""
	box.ClearTextOnFocus = false
	box.TextSize = 22
	box.Font = UiKit.Font
	box.TextColor3 = C.Ink
	box.Parent = panel
	UiKit.corner(box, UDim.new(0, 12))

	local result = Instance.new("TextLabel")
	result.Name = "Result"
	result.BackgroundTransparency = 1
	result.LayoutOrder = 3
	result.Size = UDim2.fromScale(1, 0)
	result.AutomaticSize = Enum.AutomaticSize.Y
	result.TextWrapped = true
	result.TextSize = 18
	result.Text = "Find codes on our game page and updates!"
	result.Parent = panel
	UiKit.styleText(result, C.Ink)

	local busy = false
	local redeem = Instance.new("TextButton")
	redeem.Name = "RedeemButton"
	redeem.LayoutOrder = 2
	redeem.Size = UDim2.new(1, 0, 0, 48)
	redeem.TextSize = 22
	redeem.Text = "Redeem"
	redeem.Parent = panel
	UiKit.skinButton(redeem, C.Mint)
	local function submit()
		if busy or box.Text == "" then
			return
		end
		busy = true
		redeem.Text = "..."
		local remote = Remotes.get("RedeemCode") :: RemoteFunction
		local ok, answer = pcall(remote.InvokeServer, remote, box.Text)
		if ok and type(answer) == "table" and answer.ok and answer.dev then
			result.Text = "Developer tools unlocked! Look for the Dev button."
			HudController.showFeedback("Developer tools unlocked", C.Mint)
			box.Text = ""
		elseif ok and type(answer) == "table" and answer.ok then
			local got = describe(answer.reward)
			result.Text = "You got " .. got .. "!"
			HudController.showFeedback("Code redeemed: " .. got, C.Mint)
			box.Text = ""
		else
			local why = if ok and type(answer) == "table" then answer.reason else nil
			result.Text = REASONS[why or ""] or "That didn't work. Try again."
		end
		redeem.Text = "Redeem"
		busy = false
	end
	redeem.Activated:Connect(submit)
	box.FocusLost:Connect(function(enter)
		if enter then
			submit()
		end
	end)

	local close = Instance.new("TextButton")
	close.LayoutOrder = 4
	close.Size = UDim2.new(1, 0, 0, 40)
	close.TextSize = 18
	close.Text = "Close"
	close.Parent = panel
	UiKit.skinButton(close, C.Pink)
	close.Activated:Connect(function()
		panel.Visible = false
	end)

	open.Activated:Connect(function()
		for _, other in gui:GetChildren() do
			if other ~= panel and other:IsA("Frame") and other.Name:match("Panel$") then
				other.Visible = false
			end
		end
		panel.Visible = not panel.Visible
	end)
end

return CodesUI

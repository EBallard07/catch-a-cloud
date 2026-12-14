--!strict
-- D54 (Emile approved 2026-12-14): the Sky Boutique shelf, drawn inside the
-- Inventory's Boutique tab (InventoryUI) and opened from the plaza stall.
-- Real Roblox Marketplace accessories: try them on, then buy through Roblox's
-- own prompt. The prompt opens only when the player taps Buy. No timers, no
-- "only today", no pop-ups. Looks only: no gameplay effect. The server lists
-- the items, checks every id and changes the avatar.

local CollectionService = game:GetService("CollectionService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boutique = require(Shared:WaitForChild("Boutique"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiKit = require(Shared:WaitForChild("UiKit"))

local HudController = require(script.Parent:WaitForChild("HudController"))

local BoutiqueUI = {}

local C = UiKit.Colors
local player = Players.LocalPlayer
local EMPTY = "The Sky Boutique opens soon: real Roblox items you can wear everywhere."
local STALE_SECONDS = 20
local REASONS = {
	cooldown = "One moment...",
	too_many = "Take one off first.",
	unavailable = "That one isn't available right now.",
	no_character = "Try again in a moment.",
}

type Entry = { assetId: number, name: string, price: number, typeName: string, owned: boolean, worn: boolean }

local entries: { Entry } = {}
local loaded = false
local fetchedAt = 0
local fetching = false
local body: Frame? = nil

local function text(parent: Instance, name: string, size: UDim2, at: UDim2, str: string, color: Color3)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = at
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = str
	l.Parent = parent
	UiKit.styleText(l, color)
	return l
end

local function act(remoteName: string, assetId: number, after: () -> ())
	local remote = Remotes.get(remoteName) :: RemoteFunction
	local ok, answer = pcall(remote.InvokeServer, remote, assetId)
	if ok and type(answer) == "table" and answer.ok then
		local ids: { number } = if type(answer.worn) == "table" then answer.worn else {}
		for _, e in entries do
			e.worn = table.find(ids, e.assetId) ~= nil
		end
	else
		local why = if ok and type(answer) == "table" then answer.reason else nil
		HudController.showFeedback(REASONS[why or ""] or "That didn't work. Try again.", C.Pink)
	end
	after()
end

local render: () -> ()

local function card(parent: Instance, e: Entry, order: number)
	local f = Instance.new("Frame")
	f.Name = "Item" .. e.assetId
	f.LayoutOrder = order
	f.BackgroundColor3 = if e.worn then C.Mint else C.White
	f.BackgroundTransparency = if e.worn then 0.35 else 0.2
	f.Parent = parent
	UiKit.corner(f, UDim.new(0, 14))
	local thumb = Instance.new("ImageLabel")
	thumb.Name = "Thumb"
	thumb.BackgroundColor3 = C.Sky
	thumb.BackgroundTransparency = 0.5
	thumb.Position = UDim2.fromOffset(6, 6)
	thumb.Size = UDim2.fromOffset(72, 72)
	thumb.Image = string.format("rbxthumb://type=Asset&id=%d&w=150&h=150", e.assetId)
	thumb.Parent = f
	UiKit.corner(thumb, UDim.new(0, 10))
	text(f, "Name", UDim2.new(1, -90, 0, 24), UDim2.fromOffset(84, 6), e.name, C.Ink)
	text(f, "Price", UDim2.new(1, -90, 0, 20), UDim2.fromOffset(84, 34), Boutique.priceText(e.price), C.Ink)
	text(
		f,
		"Kind",
		UDim2.new(1, -90, 0, 16),
		UDim2.fromOffset(84, 56),
		e.typeName,
		Color3.fromRGB(120, 110, 150)
	)

	local try = Instance.new("TextButton")
	try.Name = "TryOn"
	try.Position = UDim2.new(0, 6, 1, -50)
	try.Size = UDim2.new(0.5, -9, 0, 44)
	try.TextScaled = true
	try.Text = if e.worn then "Take off" else (if e.owned then "Wear" else "Try on")
	try.Parent = f
	UiKit.skinButton(try, if e.worn then C.Pink else C.Mint)
	try.Activated:Connect(function()
		act(if e.worn then "BoutiqueTakeOff" else "BoutiqueTryOn", e.assetId, render)
	end)

	if e.owned then
		local own = Instance.new("TextLabel")
		own.Name = "Owned"
		own.BackgroundTransparency = 1
		own.Position = UDim2.new(0.5, 3, 1, -50)
		own.Size = UDim2.new(0.5, -9, 0, 44)
		own.TextScaled = true
		own.Text = "Owned"
		own.Parent = f
		UiKit.styleText(own, C.Ink)
	else
		local buy = Instance.new("TextButton")
		buy.Name = "Buy"
		buy.Position = UDim2.new(0.5, 3, 1, -50)
		buy.Size = UDim2.new(0.5, -9, 0, 44)
		buy.TextScaled = true
		buy.Text = "Buy"
		buy.Parent = f
		UiKit.skinButton(buy, C.Sun)
		buy.Activated:Connect(function()
			-- Roblox's own prompt, only because the player tapped this button
			pcall(function()
				MarketplaceService:PromptPurchase(player, e.assetId)
			end)
		end)
	end
end

function render()
	local frame = body
	if not frame or not frame.Parent then
		return
	end
	for _, child in frame:GetChildren() do
		child:Destroy()
	end
	if #entries == 0 then
		local msg = text(frame, "Empty", UDim2.new(1, -12, 0, 80), UDim2.new(), EMPTY, C.Ink)
		msg.TextScaled = false
		msg.TextSize = 18
		msg.TextWrapped = true
		return
	end
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.5, -6, 0, 132)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = frame
	for i, e in entries do
		card(frame, e, i)
	end
end

local function fetch()
	if fetching then
		return
	end
	fetching = true
	task.spawn(function()
		local remote = Remotes.get("BoutiqueList") :: RemoteFunction
		local ok, answer = pcall(remote.InvokeServer, remote)
		fetching = false
		if ok and type(answer) == "table" and type(answer.items) == "table" and not answer.reason then
			entries = answer.items
			loaded = true
			fetchedAt = os.clock()
			render()
		end
	end)
end

-- Fills `page` with the boutique shelf. Safe to call on every redraw: it shows
-- the last list at once and asks the server again only when it is a bit old.
function BoutiqueUI.fill(page: GuiObject)
	local frame = Instance.new("Frame")
	frame.Name = "BoutiqueBody"
	frame.LayoutOrder = 1
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, -12, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Parent = page
	body = frame
	render()
	if not loaded or os.clock() - fetchedAt > STALE_SECONDS then
		fetch()
	end
end

-- A prompt on the plaza's Sky Boutique stall, made on this client only. It
-- opens the Inventory on the Boutique tab when the player triggers it.
local function stall(part: Instance)
	if not part:IsA("BasePart") or part:FindFirstChild("BoutiquePrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BoutiquePrompt"
	prompt.ActionText = "Look"
	prompt.ObjectText = "Sky Boutique"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function()
		-- required here: InventoryUI requires this module
		local InventoryUI = require(script.Parent:WaitForChild("InventoryUI")) :: any
		InventoryUI.open("Boutique")
	end)
end

function BoutiqueUI.start()
	for _, part in CollectionService:GetTagged("BoutiqueStall") do
		stall(part)
	end
	CollectionService:GetInstanceAddedSignal("BoutiqueStall"):Connect(stall)
	-- after Roblox's prompt closes, ask again so "Owned" shows
	MarketplaceService.PromptPurchaseFinished:Connect(function()
		fetchedAt = 0
		task.delay(1, fetch)
	end)
end

return BoutiqueUI

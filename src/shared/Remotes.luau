--!strict
-- Creates (server) or finds (client) the remotes used by the catch prototype.
-- Remotes carry intent only ("I tried to catch cloud X"); the server decides results.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

local DEFINITIONS = {
	BeginCatch = "RemoteFunction", -- client -> server: (cloudId) -> Track challenge | nil, reason (D27)
	SubmitTrack = "RemoteFunction", -- client -> server: (challengeId, samples) -> result
	CatchFeed = "RemoteEvent", -- server -> clients: someone caught a cloud (for effects)
	DataChanged = "RemoteEvent", -- server -> one client: trimmed view of their save, display only
	PlacePen = "RemoteFunction", -- client -> server: (slot, "Type:Variant:Tier") -> { ok, reason, paid } (D31)
	ClearPen = "RemoteFunction", -- client -> server: (slot) -> { ok, reason, paid } (D31)
	CollectPen = "RemoteFunction", -- client -> server: (slot) -> { ok, reason, paid } (D31)
	PlantSeed = "RemoteFunction", -- client -> server: (plotIndex, plantId) -> { ok, reason? }
	AssignCloud = "RemoteFunction", -- client -> server: (plotIndex, assign: boolean) -> { ok, reason? }
	Harvest = "RemoteFunction", -- client -> server: (plotIndex) -> { ok, reason?, reward? }
	BuyUpgrade = "RemoteFunction", -- client -> server: (upgradeId) -> { ok, reason? }
	SentHome = "RemoteEvent", -- server -> one client: (target CFrame, fell) after spawn or a fall (D21)
	QuestDone = "RemoteEvent", -- server -> one client: (questId, reward) a Sky Quest was finished (D24)
	GetDrops = "RemoteFunction", -- client -> server: () -> { [dropId]: Vector3 } this player's Sun Drops
	DropFeed = "RemoteEvent", -- server -> one client: ("set", id, position) or ("hide", id)
	CollectDrop = "RemoteEvent", -- client -> server: (dropId) "I walked into this Sun Drop"
	StormFeed = "RemoteEvent", -- server -> clients: ("start" | "cleared" | "ended", reward?) (D24)
	UsePortal = "RemoteFunction", -- client -> server: (portal: worldId | "Home") -> { ok, reason?, world?, price? } (D25)
	UnlockWorld = "RemoteFunction", -- client -> server: (worldId) -> { ok, reason?, price? } (D25)
	SetPet = "RemoteFunction", -- client -> server: (kind "Type:Variant" | nil) -> { ok, reason? } (D25)
	FindCritter = "RemoteFunction", -- client -> server: (critterId) -> { ok, reason?, reward?, islandDone? } (D25)
	SetSound = "RemoteFunction", -- client -> server: (mode 0 | 1 | 2) -> { ok, reason?, mode? } (D27 S3)
	WaterPlant = "RemoteFunction", -- client -> server: (plotIndex) -> { ok, reason? } tap a growing plant (D27 S4b)
	GardenBoost = "RemoteEvent", -- server -> one client: ({ plotIndex }) a catch grew these plots (D27 S4b)
	IntroStep = "RemoteEvent", -- server -> one client: (stepId, reward, nextText?) an intro step is done (D27 S4b)
	GrowIsland = "RemoteFunction", -- client -> server: () -> { ok, reason?, level? } grow the sky island (D27 S5)
	BuyDecor = "RemoteFunction", -- client -> server: (itemId) -> { ok, reason? } buy island decor with Sunbeams (D27 S5c)
	PlaceDecor = "RemoteFunction", -- client -> server: (slot, itemId?) -> { ok, reason? } place decor, nil clears (D27 S5c)
	VisitIsland = "RemoteFunction", -- client -> server: (ownerUserId) -> { ok, reason? } go to someone's island, or home (D27 S6)
	WaterFriend = "RemoteFunction", -- client -> server: (ownerUserId, plot) -> { ok, reason?, reward? } water a friend's plot (D27 S6)
	GiveHeart = "RemoteFunction", -- client -> server: (ownerUserId) -> { ok, reason? } one Heart a day per island (D27 S6)
	SocialFeed = "RemoteEvent", -- server -> client: (kind, fromName, detail?) someone watered or hearted your island (D27 S6)
	DevCommand = "RemoteFunction", -- client -> server: (name, arg?) -> { ok, reason?, message? } developer tools, server-checked (D28a)
	RedeemCode = "RemoteFunction", -- client -> server: (typed) -> { ok, reason?, reward? } limited-time codes (D28b)
	BuyItem = "RemoteFunction", -- client -> server: (itemId) -> { ok, reason? } shop collectables for Sunbeams (D28c)
	EquipItem = "RemoteFunction", -- client -> server: (itemId | { unequip = slot }) -> { ok, reason? } (D28c)
	GiftSend = "RemoteFunction", -- client -> server: (targetUserId, offer) -> { ok, reason? } (D28d)
	GiftAnswer = "RemoteFunction", -- client -> server: (giftId, accept) -> { ok, reason? } (D28d)
	TradeAction = "RemoteFunction", -- client -> server: (action, arg) -> { ok, reason? } plaza trades (D28d)
	TradeEvent = "RemoteEvent", -- server -> client: (kind, payload) gift offers, trade state, arrivals (D28d)
	BubbleRide = "RemoteEvent", -- client -> server: (riding) "I boarded / left the Bubble Bay bubble" (D30)
	SeenTip = "RemoteEvent", -- client -> server: (tipId) Nimbus said this tip, never say it again (D27 S4)
}

local Remotes = {}

local function getFolder(): Folder
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Parent = ReplicatedStorage
		end
		for name, className in DEFINITIONS do
			if not folder:FindFirstChild(name) then
				local remote = Instance.new(className)
				remote.Name = name
				remote.Parent = folder
			end
		end
		return folder :: Folder
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

function Remotes.get(name: string): Instance
	assert(DEFINITIONS[name], "Unknown remote " .. name)
	local folder = getFolder()
	return folder:WaitForChild(name)
end

return Remotes

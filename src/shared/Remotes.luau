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
	TowFeed = "RemoteEvent", -- server -> one client: ("start", type, variant, tier, count) | ("waiting", type, variant, tier) | ("dock", { slot }, left) | ("count", n) tow it home (D31 S4)
	Snatch = "RemoteFunction", -- client -> server: ("tow" | "pen", ownerUserId, towIndex | penSlot) -> { ok, reason? } (D31 S5)
	TakeBack = "RemoteFunction", -- client -> server: (borrowerUserId) -> { ok, reason? } the owner grabs a borrowed cloud back
	LockPens = "RemoteFunction", -- client -> server: () -> { ok, reason?, untilT?, readyAt? }
	SnatchHold = "RemoteEvent", -- client -> server: ("tow" | "pen", ownerUserId, towIndex | penSlot) began holding a Snatch prompt; the server times the hold
	SetSnatch = "RemoteFunction", -- client -> server: (on: boolean) -> { ok, on } the "Let others snatch" setting
	SnatchFeed = "RemoteEvent", -- server -> one client: (kind, ...) loan news for the owner and the borrower
	FuseClouds = "RemoteFunction", -- client -> server: ("Type:Variant:Tier") -> { ok, reason?, type?, variant?, tier? } three into the next tier (D31 S6)
	ClearPen = "RemoteFunction", -- client -> server: (slot) -> { ok, reason, paid } (D31)
	CollectPen = "RemoteFunction", -- client -> server: (slot) -> { ok, reason, paid } (D31)
	BuyUpgrade = "RemoteFunction", -- client -> server: (upgradeId) -> { ok, reason? }
	SentHome = "RemoteEvent", -- server -> one client: (target CFrame, fell) after spawn or a fall (D21)
	QuestDone = "RemoteEvent", -- server -> one client: (questId, reward) a Sky Quest was finished (D24)
	GetDrops = "RemoteFunction", -- client -> server: () -> { [dropId]: Vector3 } this player's Sun Drops
	DropFeed = "RemoteEvent", -- server -> one client: ("set", id, position) or ("hide", id)
	CollectDrop = "RemoteEvent", -- client -> server: (dropId) "I walked into this Sun Drop"
	StormFeed = "RemoteEvent", -- server -> clients: ("start" | "cleared" | "ended", reward?) (D24)
	UsePortal = "RemoteFunction", -- client -> server: (portal: worldId | "Home") -> { ok, reason?, world?, price? } (D25)
	TravelToWorld = "RemoteFunction", -- client -> server: (worldId) -> { ok, reason?, world? } W4 Travel button to an opened Sky World
	UnlockWorld = "RemoteFunction", -- client -> server: (worldId) -> { ok, reason? } open a world whose goals are done (D40)
	WorldFeed = "RemoteEvent", -- server -> one client: ("opened", worldId) a world's goals were finished (D40)
	SetPet = "RemoteFunction", -- client -> server: (kind "Type:Variant" | nil) -> { ok, reason? } (D25)
	FindCritter = "RemoteFunction", -- client -> server: (critterId) -> { ok, reason?, reward?, islandDone? } (D25)
	SetSound = "RemoteFunction", -- client -> server: (mode 0 | 1 | 2) -> { ok, reason?, mode? } (D27 S3)
	IntroStep = "RemoteEvent", -- server -> one client: (stepId, reward, nextText?) an intro step is done (D27 S4b)
	GrowIsland = "RemoteFunction", -- client -> server: () -> { ok, reason?, level? } grow the sky island (D27 S5)
	BuyDecor = "RemoteFunction", -- client -> server: (itemId) -> { ok, reason? } buy island decor with Sunbeams (D27 S5c)
	PlaceDecor = "RemoteFunction", -- client -> server: (slot, itemId?) -> { ok, reason? } place decor, nil clears (D27 S5c)
	VisitIsland = "RemoteFunction", -- client -> server: (ownerUserId) -> { ok, reason? } go to someone's island, or home (D27 S6)
	PlazaAct = "RemoteFunction", -- client -> server: (action "dashStart"|"dashOrb"|"dashEnd"|"toss", arg?) -> result (D42)
	PlazaFeed = "RemoteEvent", -- server -> clients: plaza play news (obby, dash, puddle, eggs, rainbow) (D42)
	SetCompanion = "RemoteFunction", -- client -> server: (companion id or nil) -> result (D43)
	CompanionFeed = "RemoteEvent", -- server -> client: ("earned", id) when a companion pet is earned (D43)
	GoHome = "RemoteFunction", -- client -> server: () -> { ok, reason? } teleport to your own island (D41)
	VisitPlaza = "RemoteFunction", -- client -> server: () -> { ok, reason? } go to the plaza spawn (D36)
	CheerPen = "RemoteFunction", -- client -> server: (ownerUserId, penSlot) -> { ok, reason?, reward? } cheer a friend's pen (D31, was watering)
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
	KingdomAct = "RemoteFunction", -- client -> server: ("style", pieceId, styleId) | ("all", styleId) | ("buy", styleId) | ("colour", "wall"|"roof"|"trim", index) -> { ok, reason? } the Cloud Kingdom (D47, D48)
	CollectPond = "RemoteFunction", -- client -> server: () -> { ok, reason?, fluff? } tap your Fluff Pond (D37)
	IslandFeed = "RemoteEvent", -- server -> one client: (kind, ...) island building news: ("bridge", paid) | ("pond", fluff) | ("palace", { sunbeams, fluff }) | ("nursery") | ("telescope", worldId, position, cloudType) | ("vane", seconds) (D37) | ("style", styleId) a castle style was earned by play (D48)
	BoutiqueList = "RemoteFunction", -- client -> server: () -> { enabled, items = { { assetId, name, price, typeName, owned, worn } } } the Sky Boutique shelf with live Marketplace info (D54)
	BoutiqueTryOn = "RemoteFunction", -- client -> server: (assetId) -> { ok, reason?, worn? } try on or wear a listed item, looks only (D54)
	BoutiqueTakeOff = "RemoteFunction", -- client -> server: (assetId) -> { ok, reason?, worn? } take a boutique item off (D54)
	BoostFeed = "RemoteEvent", -- server -> one client: ({ paidLuck, serverLuckUntil?, serverLuckBy?, owned, luckOffered } | { chest = { sunbeams, fluff } }) paid luck now, for the odds shown (D7)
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

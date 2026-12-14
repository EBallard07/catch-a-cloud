--!strict
-- D54 (Emile approved 2026-12-14): the Sky Boutique. Existing Roblox
-- Marketplace avatar accessories, listed in BoutiqueConfig, shown with live
-- Marketplace info, tried on through HumanoidDescription and bought only
-- through Roblox's own purchase prompt (which the client opens on a tap).
-- Looks only: no gameplay effect and nothing in the save data.
--
-- Off until BoutiqueConfig.Enabled is true (the owner approves the item list).
-- Remotes carry an asset id only; the id must be in the cleaned list.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boutique = require(Shared:WaitForChild("Boutique"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local BoutiqueConfig = require(Shared.Config:WaitForChild("BoutiqueConfig"))

local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local BoutiqueService = {}

local cfg = BoutiqueConfig :: any

type Info = { name: string, price: number, typeName: string, layered: boolean }
type Cached = { at: number, info: Info? }
type Worn = { base: HumanoidDescription, ids: { number }, busy: boolean }

local list: { Boutique.Item } = {}
local infoCache: { [number]: Cached } = {}
local worn: { [Player]: Worn } = {}
local listLimiter = RateLimiter.new(cfg.ListRate.rate, cfg.ListRate.burst)
local actLimiter = RateLimiter.new(cfg.ActRate.rate, cfg.ActRate.burst)

-- Live Marketplace info for one listed item, cached. nil when it is off sale,
-- not an accessory we can wear, or the lookup failed.
local function infoFor(assetId: number): Info?
	local now = os.clock()
	local cached = infoCache[assetId]
	if cached then
		local keep = if cached.info then cfg.InfoCacheSeconds else cfg.FailCacheSeconds
		if now - cached.at < keep then
			return cached.info
		end
	end
	local ok, raw = pcall(function()
		return MarketplaceService:GetProductInfoAsync(assetId, Enum.InfoType.Asset)
	end)
	local info: Info? = nil
	if ok and type(raw) == "table" then
		local acc = Boutique.accessoryFor(raw.AssetTypeId)
		if raw.IsForSale == true and acc and type(raw.Name) == "string" then
			local price = if type(raw.PriceInRobux) == "number" then raw.PriceInRobux else 0
			info = { name = raw.Name, price = price, typeName = acc.name, layered = acc.layered }
		end
	end
	infoCache[assetId] = { at = now, info = info }
	return info
end

local function owns(player: Player, assetId: number): boolean
	local ok, result = pcall(function()
		return MarketplaceService:PlayerOwnsAssetAsync(player, assetId)
	end)
	return ok and result == true
end

local function wornIds(player: Player): { number }
	local w = worn[player]
	return if w then table.clone(w.ids) else {}
end

-- Rebuilds the avatar from the remembered original plus the worn boutique ids.
local function apply(player: Player, w: Worn): boolean
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not humanoid then
		return false
	end
	local desc = w.base:Clone()
	local accessories = desc:GetAccessories(true)
	for _, id in w.ids do
		local info = infoFor(id)
		if info then
			table.insert(accessories, {
				-- Roblox only takes an Order on layered clothing; a rigid hat with one is dropped
				Order = if info.layered then #accessories + 1 else nil,
				AssetId = id,
				AccessoryType = (Enum.AccessoryType :: any)[info.typeName],
				IsLayered = info.layered,
				Puffiness = if info.layered then 1 else nil,
			})
		end
	end
	local ok = pcall(function()
		desc:SetAccessories(accessories, true)
		humanoid:ApplyDescription(desc)
	end)
	return ok
end

local function onTryOn(player: Player, assetId: any): any
	if not cfg.Enabled then
		return { ok = false, reason = "closed" }
	end
	if not actLimiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local current = wornIds(player)
	local ok, why = Boutique.canWear(list, assetId, current, cfg.MaxTryOns)
	if not ok then
		return { ok = false, reason = why }
	end
	if not infoFor(assetId) then
		return { ok = false, reason = "unavailable" }
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not humanoid then
		return { ok = false, reason = "no_character" }
	end
	local w = worn[player]
	if w and w.busy then
		return { ok = false, reason = "cooldown" }
	end
	if not w then
		local gotOk, base = pcall(function()
			return humanoid:GetAppliedDescription()
		end)
		if not (gotOk and base) then
			return { ok = false, reason = "unavailable" }
		end
		w = { base = base, ids = {}, busy = false }
		worn[player] = w
	end
	local state = w :: Worn
	state.busy = true
	local previous = state.ids
	state.ids = Boutique.withWorn(previous, assetId)
	local applied = apply(player, state)
	state.busy = false
	if not applied then
		state.ids = previous
		if #previous == 0 then
			worn[player] = nil
		end
		return { ok = false, reason = "unavailable" }
	end
	return { ok = true, worn = table.clone(state.ids) }
end

local function onTakeOff(player: Player, assetId: any): any
	if not cfg.Enabled then
		return { ok = false, reason = "closed" }
	end
	if not actLimiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	if not Boutique.listed(list, assetId) then
		return { ok = false, reason = "not_listed" }
	end
	local w = worn[player]
	if not w or not table.find(w.ids, assetId) then
		return { ok = true, worn = wornIds(player) }
	end
	if w.busy then
		return { ok = false, reason = "cooldown" }
	end
	w.busy = true
	local previous = w.ids
	w.ids = Boutique.withoutWorn(previous, assetId)
	-- with nothing left from the boutique this re-applies the remembered original
	local applied = apply(player, w)
	w.busy = false
	if not applied then
		w.ids = previous
		return { ok = false, reason = "unavailable" }
	end
	if #w.ids == 0 then
		worn[player] = nil
	end
	return { ok = true, worn = wornIds(player) }
end

local function onList(player: Player): any
	if not cfg.Enabled or #list == 0 then
		return { enabled = false, items = {} }
	end
	if not listLimiter:allow(player, os.clock()) then
		return { enabled = true, items = {}, reason = "cooldown" }
	end
	local current = wornIds(player)
	local items = {}
	for _, item in list do
		local info = infoFor(item.assetId)
		if info then
			table.insert(items, {
				assetId = item.assetId,
				name = info.name,
				price = info.price,
				typeName = info.typeName,
				owned = owns(player, item.assetId),
				worn = table.find(current, item.assetId) ~= nil,
			})
		end
	end
	return { enabled = true, items = items }
end

function BoutiqueService.init()
	list = Boutique.clean(cfg.Items, cfg.MaxItems)
	local listRemote = Remotes.get("BoutiqueList") :: RemoteFunction
	local tryRemote = Remotes.get("BoutiqueTryOn") :: RemoteFunction
	local offRemote = Remotes.get("BoutiqueTakeOff") :: RemoteFunction
	listRemote.OnServerInvoke = onList
	tryRemote.OnServerInvoke = onTryOn
	offRemote.OnServerInvoke = onTakeOff
end

function BoutiqueService.start()
	-- a new character is a fresh avatar: the try-ons are gone with the old one
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			worn[player] = nil
		end)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		worn[player] = nil
		listLimiter:forget(player)
		actLimiter:forget(player)
	end)
	-- Roblox's own prompt closed: telemetry only; the client refreshes its shelf
	MarketplaceService.PromptPurchaseFinished:Connect(
		function(player: Player, assetId: number, bought: boolean)
			if not Boutique.listed(list, assetId) then
				return
			end
			Telemetry.event(player, if bought then "BoutiqueBought" else "BoutiqueClosedPrompt", 1)
		end
	)
end

return BoutiqueService

--!strict
-- The plaza shop (D28c, PLAN.md section 23). Players buy collectables with
-- Sunbeams (and fluff for the best ones) and wear them: coils jump higher,
-- shoes walk faster, the glider falls slowly, trails, auras and hats are looks
-- only. Rules live in pure Collectables.luau; this service checks, writes the
-- save in one update and puts the effects on the character.
--
-- Robux: looks-only cosmetics with a developer product id in
-- CollectableConfig (0 = off). ProcessReceipt is only hooked once at least one
-- id is set, grants once per receipt, and reports PurchaseGranted only after
-- that save has landed.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Collectables = require(Shared:WaitForChild("Collectables"))
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CollectableConfig = require(Shared.Config:WaitForChild("CollectableConfig"))
local DataConfig = require(Shared.Config:WaitForChild("DataConfig"))
local RobuxConfig = require(Shared.Config:WaitForChild("RobuxConfig"))

local Assets = require(script.Parent.Parent:WaitForChild("Assets"))
local BoostService = require(script.Parent:WaitForChild("BoostService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local ShopService = {}

local cfg = CollectableConfig :: any
local limiter = RateLimiter.new(3, 6)
local LOOKS = "ShopLooks" -- folder in the character holding worn looks

type Result = { ok: boolean, reason: string? }

local function color(item: any): Color3
	local c = item.color or { 255, 255, 255 }
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- Codex's model if it exists (Templates/Collectables/<id>), else a stand-in.
-- D44: where a worn model sits on its anchor part (head or torso).
local function wearOffset(slot: string, anchor: BasePart): CFrame
	local size = anchor.Size
	if slot == "hat" then
		return CFrame.new(0, size.Y / 2, 0)
	elseif slot == "face" then
		return CFrame.new(0, size.Y * 0.1, -size.Z / 2)
	elseif slot == "neck" then
		return CFrame.new(0, -size.Y / 2, 0)
	elseif slot == "back" then
		return CFrame.new(0, size.Y * 0.15, size.Z / 2)
	end
	return CFrame.identity
end

-- Welds a stand-in part to `anchor` at `offset`.
local function standIn(
	item: any,
	anchor: BasePart,
	size: Vector3,
	offset: CFrame,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = item.id
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = color(item)
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CFrame = anchor.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part
	return part
end

local function lookFor(item: any, root: BasePart, head: BasePart?, torso: BasePart?): Instance?
	if Assets.template("Collectables/" .. item.id) then
		local model = Assets.clone("Collectables/" .. item.id) :: Model
		local anchor = if (item.slot == "hat" or item.slot == "face" or item.slot == "neck") and head
			then head
			else torso or root
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.Massless = true
			end
		end
		local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
		if primary then
			model:PivotTo(anchor.CFrame * wearOffset(item.slot, anchor))
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = anchor
			weld.Part1 = primary :: BasePart
			weld.Parent = model
		end
		return model
	end
	-- stand-ins (PLAN 23: Claude never settles a model)
	if item.slot == "trail" then
		local holder = Instance.new("Folder")
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.8, 0)
		a0.Parent = root
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.8, 0)
		a1.Parent = root
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.6
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 120, 160)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 240, 140)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(140, 200, 255)),
		})
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.Parent = holder
		-- the attachments live on the root; remember them so they go too
		a0.Name = LOOKS .. "_A0"
		a1.Name = LOOKS .. "_A1"
		return holder
	elseif item.slot == "aura" then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = LOOKS .. "_Aura"
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(color(item))
		emitter.Rate = 8
		emitter.Lifetime = NumberRange.new(0.8, 1.4)
		emitter.Speed = NumberRange.new(1, 2)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Size = NumberSequence.new(0.35, 0)
		emitter.LightEmission = 0.6
		emitter.Parent = root
		return nil
	elseif item.slot == "hat" and head then
		local hat = Instance.new("Part")
		hat.Name = "Hat"
		hat.Shape = Enum.PartType.Ball
		hat.Size = Vector3.new(1.6, 0.9, 1.6)
		hat.Color = color(item)
		hat.Material = Enum.Material.SmoothPlastic
		hat.CanCollide = false
		hat.CanQuery = false
		hat.Massless = true
		hat.CFrame = head.CFrame + Vector3.new(0, head.Size.Y / 2 + 0.3, 0)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = hat
		weld.Parent = hat
		return hat
	elseif item.slot == "face" and head then
		-- a thin band across the eyes until Codex's model exists
		return standIn(item, head, Vector3.new(head.Size.X * 0.9, 0.3, 0.12), wearOffset("face", head))
	elseif item.slot == "neck" and head then
		return standIn(
			item,
			head,
			Vector3.new(0.35, 1.3, 1.3),
			wearOffset("neck", head) * CFrame.Angles(0, 0, math.rad(90)),
			Enum.PartType.Cylinder
		)
	elseif item.slot == "back" then
		local anchor = torso or root
		return standIn(
			item,
			anchor,
			Vector3.new(1.6, 1.4, 0.4),
			wearOffset("back", anchor) * CFrame.new(0, 0, 0.25)
		)
	end
	return nil
end

-- Towing an Epic or better cloud home slows you a little (TowService, D31 S4).
local function towFactor(player: Player): number
	local f = player:GetAttribute("TowSpeed")
	return if type(f) == "number" and f > 0 and f <= 1 then f else 1
end

-- Sets only the walk speed (worn items x tow), without redrawing the looks.
function ShopService.applySpeed(player: Player)
	local data = DataService.read(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if data and humanoid then
		humanoid.WalkSpeed = Collectables.effects(data, cfg).walkSpeed * towFactor(player)
	end
end

-- Puts the save's worn items on the character: speed, jump, glide and looks.
function ShopService.apply(player: Player)
	local data = DataService.read(player)
	if data then
		-- D7 island theme: IslandService repaints the home island from this
		local themeItem = cfg.Items[data.shop.equipped.theme or ""]
		player:SetAttribute("IslandTheme", themeItem and themeItem.theme)
	end
	local character = player.Character
	if not (data and character) then
		return
	end
	local fx = Collectables.effects(data, cfg)
	player:SetAttribute("GlideFall", fx.glideFall)
	-- D7 cloud skin: every client recolours this player's pet from it
	local skinItem = cfg.Items[data.shop.equipped.skin or ""]
	local c = skinItem and skinItem.color
	player:SetAttribute("PetSkin", if c then Color3.fromRGB(c[1], c[2], c[3]) else nil)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = fx.walkSpeed * towFactor(player)
		if humanoid.UseJumpPower then
			-- jump height grows with the square of jump power
			humanoid.JumpPower = StarterPlayer.CharacterJumpPower * math.sqrt(1 + fx.jumpBoost)
		else
			humanoid.JumpHeight = StarterPlayer.CharacterJumpHeight * (1 + fx.jumpBoost)
		end
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local old = character:FindFirstChild(LOOKS)
	if old then
		old:Destroy()
	end
	for _, d in root:GetChildren() do
		if string.sub(d.Name, 1, #LOOKS + 1) == LOOKS .. "_" then
			d:Destroy()
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = LOOKS
	local head = character:FindFirstChild("Head") :: BasePart?
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	for _, slot in Collectables.LookSlots do
		local id = (fx :: any)[slot]
		local item = id and cfg.Items[id]
		if item then
			local look = lookFor(item, root, head, torso)
			if look then
				look.Parent = folder
			end
		end
	end
	folder.Parent = character
end

local function onBuy(player: Player, id: any): Result
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local data = DataService.read(player)
	local item = if type(id) == "string" then cfg.Items[id] else nil
	if not data then
		return { ok = false, reason = "not_ready" }
	end
	local ok, why =
		Collectables.canBuy(data, item, cfg, DataSchema.cloudCount(data), DataConfig.CollectionCap)
	if not ok then
		return { ok = false, reason = why }
	end
	local bought = false
	DataService.update(player, function(d)
		-- check again inside the update so nothing slips in between
		if Collectables.canBuy(d, item, cfg, DataSchema.cloudCount(d), DataConfig.CollectionCap) then
			bought = Collectables.buy(d, item, cfg, DataSchema.addCloud, os.time(), DataConfig.CollectionCap)
		end
	end)
	if not bought then
		return { ok = false, reason = "not_ready" }
	end
	local after = DataService.read(player)
	Telemetry.economy(
		player,
		"Sink",
		"Sunbeams",
		item.sunbeams,
		after and after.currency or 0,
		"Shop",
		item.id
	)
	Telemetry.economy(player, "Sink", "Fluff", item.fluff or 0, after and after.fluff or 0, "Shop", item.id)
	-- a first coil, shoe or look goes straight on
	if item.slot then
		local worn = after and after.shop.equipped[item.slot]
		if not worn then
			DataService.update(player, function(d)
				Collectables.equip(d, item.id, cfg)
			end)
			ShopService.apply(player)
		end
	end
	return { ok = true }
end

local function onEquip(player: Player, what: any): Result
	if not limiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	if not DataService.isLoaded(player) then
		return { ok = false, reason = "not_ready" }
	end
	local ok, why = false, nil
	DataService.update(player, function(d)
		if type(what) == "table" then
			ok = Collectables.unequip(d, what.unequip, cfg)
			why = if ok then nil else "unknown"
		else
			ok, why = Collectables.equip(d, what, cfg)
		end
	end)
	if ok then
		ShopService.apply(player)
	end
	return { ok = ok, reason = why }
end

local function productItems(): { [number]: any }
	local map = {}
	for _, item in cfg.Items do
		if (item.robuxProduct or 0) > 0 then
			map[item.robuxProduct] = item
		end
	end
	return map
end

-- D7: a boost product (Server Luck). The receipt is saved first, so a repeat
-- of the same receipt never starts the boost twice.
local function processBoost(receipt: any, productId: string): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not (player and DataService.isLoaded(player)) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local fresh = false
	local written = DataService.update(player, function(d)
		fresh = Collectables.recordReceipt(d, tostring(receipt.PurchaseId))
	end)
	if not written or not DataService.saveAndWait(player, 20) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if fresh and productId == "ServerLuck" then
		BoostService.addServerLuck(player.DisplayName)
		Telemetry.event(player, "Robux_" .. productId)
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local boost = BoostService.productFor(receipt.ProductId)
	if boost then
		return processBoost(receipt, boost)
	end
	local item = productItems()[receipt.ProductId]
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not (item and player and DataService.isLoaded(player)) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local granted = false
	local written = DataService.update(player, function(d)
		if Collectables.recordReceipt(d, tostring(receipt.PurchaseId)) then
			Collectables.grant(d, item, 1, cfg, DataSchema.addCloud, os.time(), DataConfig.CollectionCap)
		end
		granted = true -- new or already granted: either way the player has it
	end)
	if not (written and granted) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- only say "granted" once the receipt and the item are saved; if the save
	-- doesn't land, Roblox asks again and the saved receipt id stops a repeat
	if not DataService.saveAndWait(player, 20) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	Telemetry.event(player, "Robux_" .. item.id)
	ShopService.apply(player)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function ShopService.start()
	local buyRemote = Remotes.get("BuyItem") :: RemoteFunction
	buyRemote.OnServerInvoke = onBuy
	local equipRemote = Remotes.get("EquipItem") :: RemoteFunction
	equipRemote.OnServerInvoke = onEquip
	local anyBoost = false
	for _, product in (RobuxConfig :: any).Products do
		anyBoost = anyBoost or product.id > 0
	end
	if next(productItems()) or anyBoost then
		MarketplaceService.ProcessReceipt = processReceipt
	end
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart", 10)
			character:WaitForChild("Humanoid", 10)
			ShopService.apply(player)
		end)
		if player.Character then
			task.spawn(ShopService.apply, player)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	DataService.onLoaded(function(player)
		ShopService.apply(player)
	end)
	-- D7: the Supporter Pack's looks, given once its owner's save is loaded
	local function supporterLooks(player: Player)
		local pass = (RobuxConfig :: any).Passes.SupporterPack
		if not (pass and pass.id > 0 and BoostService.owned(player).SupporterPack) then
			return
		end
		if not DataService.isLoaded(player) then
			return
		end
		local gave = false
		DataService.update(player, function(d)
			for id, item in cfg.Items do
				if item.supporterOnly and (d.shop.owned[id] or 0) < 1 then
					d.shop.owned[id] = 1
					gave = true
				end
			end
		end)
		if gave then
			ShopService.apply(player)
		end
	end
	BoostService.onChanged(function(player)
		if player then
			supporterLooks(player)
		end
	end)
	DataService.onLoaded(function(player)
		supporterLooks(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return ShopService

--!strict
-- Gifts and plaza trades (D28d, PLAN.md sections 22 and 23).
--
-- Gift: pick a player (Visit list), choose up to 4 clouds, decor and shop
-- items, Send. They see it and tap Accept or No thanks (30 s). On Accept the
-- items leave the giver's save into its outbox, the save is written (we wait
-- for it), then the bundle is messaged to the receiver's profile. A declined
-- gift is never prepared.
-- Trade: both players stand in the plaza Trade Circle. Request, accept, each
-- side offers, any change clears Ready and locks Ready for 3 s, both Ready,
-- both Confirm. Then both saves are re-checked, both outboxes prepared and
-- saved, the record committed (TransferLog), both bundles messaged. Leaving
-- the circle, the server, or 90 s idle cancels.
-- Recovery: every time a save loads, its outbox entries are finished or
-- given back (Transfer.recovery). No Sunbeams, fluff or Robux items move.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local RateLimiter = require(Shared:WaitForChild("RateLimiter"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Boosts = require(Shared:WaitForChild("Boosts"))
local Transfer = require(Shared:WaitForChild("Transfer"))
local Loaned = require(script.Parent.Parent:WaitForChild("Loaned"))
local DataConfig = require(Shared.Config:WaitForChild("DataConfig"))
local SocialConfig = require(Shared.Config:WaitForChild("SocialConfig"))

local TransferLog = require(script.Parent.Parent:WaitForChild("TransferLog"))
local BoostService = require(script.Parent:WaitForChild("BoostService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local IslandService = require(script.Parent:WaitForChild("IslandService"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))
local Telemetry = require(script.Parent:WaitForChild("Telemetry"))

local TradeService = {}

local CAP = DataConfig.CollectionCap
local GIFT_SECONDS = 30
local REQUEST_SECONDS = 30
local IDLE_SECONDS = 90
local LOCK_SECONDS = 3
local SAVE_WAIT = 20
local NEAR_FALLBACK = 30 -- studs, used only if no TradeCircle exists (no hub to build one on)

type Result = { ok: boolean, reason: string?, message: string? }
type Gift = { id: string, from: Player, to: Player, offer: any, at: number }
type Trade = {
	a: Player,
	b: Player,
	offers: { [Player]: any },
	ready: { [Player]: boolean },
	confirmed: { [Player]: boolean },
	lockUntil: number,
	active: number,
	busy: boolean,
}

local event: RemoteEvent
local giftLimiter = RateLimiter.new(1 / 20, 1)
local actionLimiter = RateLimiter.new(4, 8)
local requestLimiter = RateLimiter.new(1 / 10, 2)
local gifts: { [string]: Gift } = {}
local requests: { [Player]: { from: Player, at: number } } = {}
local trades: { [Player]: Trade } = {}
local warnedNoCircle = false

local function cfg()
	return DataSchema.transferConfig()
end

local function tell(player: Player, kind: string, payload: any)
	if player.Parent == Players then
		event:FireClient(player, kind, payload)
	end
end

local function refresh(player: Player)
	IslandService.buildClouds(player, true)
	IslandService.refreshSign(player)
	ShopService.apply(player)
end

-- The clouds of a save that can't leave in this gift or trade: ones out on
-- loan, plus (D7) ones caught with paid luck when either player may not trade
-- paid items (Roblox PolicyService).
local function awayOf(data: any, giver: Player, receiver: Player?): { [string]: boolean }
	if receiver and BoostService.luckyMayMove(giver, receiver) then
		return Loaned.of(data)
	end
	return Boosts.union(Loaned.of(data), Boosts.luckyUids(data))
end

-- The offer a client sent ({ clouds = kinds, decor, items }) as uids, checked.
local function resolve(data: any, raw: any, giver: Player, receiver: Player?): (any?, string?)
	if type(raw) ~= "table" then
		return nil, "bad_offer"
	end
	local away = awayOf(data, giver, receiver)
	local uids, why = Transfer.pickClouds(data, raw.clouds or {}, away)
	if not uids then
		return nil, why
	end
	local offer = {
		clouds = uids,
		decor = if type(raw.decor) == "table" then raw.decor else {},
		items = if type(raw.items) == "table" then raw.items else {},
	}
	local ok, reason = Transfer.checkOffer(data, offer, cfg(), away)
	if not ok then
		return nil, reason
	end
	return offer, nil
end

-- What an offer looks like to the other side: clouds as kinds, plus counts.
local function describe(raw: any): any
	if type(raw) ~= "table" then
		return Transfer.emptyOffer()
	end
	return { clouds = raw.clouds or {}, decor = raw.decor or {}, items = raw.items or {} }
end

local function roomFor(data: any, giving: number, getting: number): boolean
	return DataSchema.cloudCount(data) - giving + getting <= CAP
end

-- Send step: message the bundle to the receiver, then clear the outbox entry.
-- Leaves the entry in place if the message couldn't be sent (recovery retries).
local function send(owner: Player?, ownerName: string, id: string, entry: any): boolean
	local sent = DataService.sendMessage(entry.to, {
		transfer = id,
		kind = entry.kind,
		from = ownerName,
		bundle = entry.bundle,
	})
	if sent and owner then
		DataService.update(owner, function(d)
			d.outbox[id] = nil
		end)
	end
	local receiver = Players:GetPlayerByUserId(entry.to)
	if sent and receiver then
		DataService.saveNow(receiver) -- picks the message up now, not at the next auto-save
	end
	return sent
end

local function refundHere(player: Player, id: string)
	DataService.update(player, function(d)
		Transfer.refund(d, id, cfg(), DataSchema.addCloud, os.time(), CAP)
	end)
	refresh(player)
end

-- Finishes or undoes everything waiting in this player's outbox.
local function recover(player: Player)
	local data = DataService.read(player)
	if not data then
		return
	end
	local ids = {}
	for id in data.outbox do
		table.insert(ids, id)
	end
	for _, id in ids do
		local entry = data.outbox[id]
		if entry then
			local record = if entry.kind == "trade" then TransferLog.get(id) else nil
			if entry.kind == "trade" and record == nil then
				continue -- store unreachable: leave it for the next load
			end
			local action = Transfer.recovery(entry, if record == "none" then nil else record)
			if action == "abort" then
				record = TransferLog.abort(id)
				action = if record then Transfer.recovery(entry, record) else "wait"
			end
			if action == "send" then
				send(player, player.DisplayName, id, entry)
			elseif action == "refund" then
				refundHere(player, id)
				tell(player, "notice", "A trade didn't finish, so your items came back.")
			end
		end
	end
end

-- An arriving gift or trade bundle (ProfileStore message).
local function onMessage(player: Player, message: any, processed: () -> ())
	if type(message) ~= "table" or type(message.transfer) ~= "string" or #message.transfer > 64 then
		processed() -- not ours, or broken: nothing to give
		return
	end
	local bundle = Transfer.cleanBundle(message.bundle, cfg())
	local fresh = false
	local written = DataService.update(player, function(d)
		if bundle then
			fresh = Transfer.receive(d, message.transfer, bundle, cfg(), DataSchema.addCloud, os.time(), CAP)
		end
	end)
	if not written then
		return -- left unprocessed: handled again next load
	end
	processed()
	if fresh and bundle then
		refresh(player)
		local from = if type(message.from) == "string" then string.sub(message.from, 1, 40) else "Someone"
		tell(player, "received", { from = from, kind = message.kind, bundle = bundle })
	end
end

-- Gifts ----------------------------------------------------------------------

local function onGiftSend(player: Player, targetId: any, raw: any): Result
	if not giftLimiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local target = if type(targetId) == "number" then Players:GetPlayerByUserId(targetId) else nil
	if not target or target == player or not DataService.isLoaded(target) then
		return { ok = false, reason = "gone" }
	end
	local data = DataService.read(player)
	if not data then
		return { ok = false, reason = "not_ready" }
	end
	local offer, why = resolve(data, raw, player, target)
	if not offer then
		return { ok = false, reason = why }
	end
	if Transfer.isEmpty(offer) then
		return { ok = false, reason = "empty" }
	end
	local id = HttpService:GenerateGUID(false)
	gifts[id] = { id = id, from = player, to = target, offer = describe(raw), at = os.clock() }
	tell(target, "gift_offer", { id = id, from = player.DisplayName, offer = describe(raw) })
	task.delay(GIFT_SECONDS, function()
		if gifts[id] then
			gifts[id] = nil
			tell(player, "notice", target.DisplayName .. " didn't answer, so your gift stayed with you.")
		end
	end)
	return { ok = true }
end

local function onGiftAnswer(player: Player, id: any, accept: any): Result
	local gift = if type(id) == "string" then gifts[id] else nil
	if not gift or gift.to ~= player then
		return { ok = false, reason = "gone" }
	end
	gifts[id] = nil
	local giver = gift.from
	if accept ~= true then
		tell(giver, "notice", player.DisplayName .. " said no thanks. Your gift stayed with you.")
		return { ok = true }
	end
	local giverData, receiverData = DataService.read(giver), DataService.read(player)
	if not (giverData and receiverData) then
		return { ok = false, reason = "gone" }
	end
	local offer, why = resolve(giverData, gift.offer, giver, player)
	if not offer then
		tell(giver, "notice", "Your gift couldn't be sent (" .. tostring(why) .. ").")
		return { ok = false, reason = "changed" }
	end
	if not roomFor(receiverData, 0, #offer.clouds) then
		return { ok = false, reason = "full" }
	end
	local fits, full = Transfer.fits(receiverData, Transfer.bundleOf(giverData, offer), nil, cfg())
	if not fits then
		tell(giver, "notice", player.DisplayName .. " can't carry any more of that.")
		return { ok = false, reason = full }
	end
	-- prepare
	local entry
	local written = DataService.update(giver, function(d)
		if Transfer.checkOffer(d, offer, cfg(), awayOf(d, giver, player)) then
			entry = Transfer.take(d, offer, id, player.UserId, "gift", os.time())
		end
	end)
	if not (written and entry) then
		return { ok = false, reason = "changed" }
	end
	refresh(giver)
	if not DataService.saveAndWait(giver, SAVE_WAIT) then
		-- nothing was sent, so giving it back is safe
		if DataService.isLoaded(giver) then
			refundHere(giver, id)
		end
		return { ok = false, reason = "busy" }
	end
	print(
		string.format(
			"[Gift] %s %s -> %s %s",
			id,
			giver.Name,
			player.Name,
			HttpService:JSONEncode(entry.bundle)
		)
	)
	Telemetry.event(giver, "GiftSent")
	if not send(giver, giver.DisplayName, id, entry) then
		task.delay(30, recover, giver) -- try again; next load retries too
	end
	return { ok = true }
end

-- Trades ---------------------------------------------------------------------

-- A stand-in Trade Circle on the shared island when the place has none, so trades
-- happen in one marked spot (D28d). Codex's plaza replaces it: any part already
-- tagged TradeCircle wins and nothing is built.
local function makeCircle()
	if #CollectionService:GetTagged("TradeCircle") > 0 then
		return
	end
	local world = workspace:FindFirstChild("World")
	local shared = world and world:FindFirstChild("Shared")
	if not shared then
		return -- no hub: the 30-stud fallback in together() still works
	end
	local radius = SocialConfig.TradeCircleRadius
	local at = SocialConfig.TradeCircleAt
	local ground = Vector3.new(at[1], at[2], at[3])
	local pad = Instance.new("Part")
	pad.Name = "TradeCircle"
	pad.Shape = Enum.PartType.Cylinder
	pad.Size = Vector3.new(0.4, radius * 2, radius * 2) -- X is the cylinder's height
	pad.CFrame = CFrame.new(ground + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	pad.Color = Color3.fromRGB(255, 214, 120)
	pad.Material = Enum.Material.SmoothPlastic
	pad.Transparency = 0.15
	pad.Anchored = true
	pad.CanCollide = false
	pad.CanTouch = false
	pad.CanQuery = false
	pad.CastShadow = false
	local label = Instance.new("BillboardGui")
	label.Size = UDim2.fromOffset(200, 50)
	label.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
	label.MaxDistance = 80
	label.LightInfluence = 0
	label.Parent = pad
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 255, 255)
	text.TextStrokeTransparency = 0.4
	text.Text = "Trade Circle"
	text.Parent = label
	CollectionService:AddTag(pad, "TradeCircle")
	pad.Parent = shared
end

local function inCircle(player: Player): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local circles = CollectionService:GetTagged("TradeCircle")
	for _, c in circles do
		if c:IsA("BasePart") then
			local offset = root.Position - c.Position
			local radius = math.max(c.Size.X, c.Size.Z) / 2 + 2
			if Vector3.new(offset.X, 0, offset.Z).Magnitude <= radius and math.abs(offset.Y) < 15 then
				return true
			end
		end
	end
	return #circles == 0 -- no circle placed yet: see nearTogether
end

local function together(a: Player, b: Player): boolean
	if #CollectionService:GetTagged("TradeCircle") > 0 then
		return inCircle(a) and inCircle(b)
	end
	if not warnedNoCircle then
		warnedNoCircle = true
		warn("[TradeService] no part tagged TradeCircle yet; trades need players within 30 studs")
	end
	local ra = a.Character and a.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local rb = b.Character and b.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return ra ~= nil and rb ~= nil and (ra.Position - rb.Position).Magnitude <= NEAR_FALLBACK
end

local function other(t: Trade, p: Player): Player
	return if t.a == p then t.b else t.a
end

local function push(t: Trade)
	for _, p in { t.a, t.b } do
		local q = other(t, p)
		tell(p, "state", {
			partner = q.DisplayName,
			mine = describe(t.offers[p]),
			theirs = describe(t.offers[q]),
			myReady = t.ready[p] == true,
			theirReady = t.ready[q] == true,
			myConfirm = t.confirmed[p] == true,
			theirConfirm = t.confirmed[q] == true,
			lock = math.max(0, t.lockUntil - os.clock()),
			busy = t.busy,
		})
	end
end

local function finish(t: Trade, message: string)
	for _, p in { t.a, t.b } do
		if trades[p] == t then
			trades[p] = nil
		end
		tell(p, "ended", message)
	end
end

local function execute(t: Trade)
	t.busy = true
	push(t)
	local a, b = t.a, t.b
	local da, db = DataService.read(a), DataService.read(b)
	local oa, ob, whyA, whyB = nil, nil, "gone", "gone"
	if da then
		oa, whyA = resolve(da, t.offers[a], a, b)
	end
	if db then
		ob, whyB = resolve(db, t.offers[b], b, a)
	end
	if not (oa and ob and da and db) then
		finish(
			t,
			"The trade stopped: something in it changed (" .. tostring(if oa then whyB else whyA) .. ")."
		)
		return
	end
	if not (roomFor(da, #oa.clouds, #ob.clouds) and roomFor(db, #ob.clouds, #oa.clouds)) then
		finish(t, "The trade stopped: a cloud collection would be too full.")
		return
	end
	if
		not Transfer.fits(da, Transfer.bundleOf(db, ob), oa, cfg())
		or not Transfer.fits(db, Transfer.bundleOf(da, oa), ob, cfg())
	then
		finish(t, "The trade stopped: one of you can't carry any more of something in it.")
		return
	end
	if not together(a, b) then
		finish(t, "The trade stopped: stay in the Trade Circle until it's done.")
		return
	end
	local id = HttpService:GenerateGUID(false)
	-- prepare both sides with no yield in between
	local ea, eb
	DataService.update(a, function(d)
		if Transfer.checkOffer(d, oa, cfg(), awayOf(d, a, b)) then
			ea = Transfer.take(d, oa, id, b.UserId, "trade", os.time())
		end
	end)
	if ea then
		DataService.update(b, function(d)
			if Transfer.checkOffer(d, ob, cfg(), awayOf(d, b, a)) then
				eb = Transfer.take(d, ob, id, a.UserId, "trade", os.time())
			end
		end)
	end
	if not (ea and eb) then
		if ea then
			refundHere(a, id) -- nothing saved or sent yet
		end
		finish(t, "The trade stopped: something in it changed.")
		return
	end
	refresh(a)
	refresh(b)
	-- both saves must land before the record commits
	local savedA, savedB = false, false
	local doneA, doneB = false, false
	task.spawn(function()
		savedA = DataService.saveAndWait(a, SAVE_WAIT)
		doneA = true
	end)
	task.spawn(function()
		savedB = DataService.saveAndWait(b, SAVE_WAIT)
		doneB = true
	end)
	while not (doneA and doneB) do
		task.wait(0.1)
	end
	local state = if savedA and savedB then TransferLog.commit(id) else TransferLog.abort(id)
	print(
		string.format(
			"[Trade] %s %s <-> %s state=%s A=%s B=%s",
			id,
			a.Name,
			b.Name,
			tostring(state),
			HttpService:JSONEncode(ea.bundle),
			HttpService:JSONEncode(eb.bundle)
		)
	)
	if state == "committed" then
		send(a, a.DisplayName, id, ea)
		send(b, b.DisplayName, id, eb)
		Telemetry.event(a, "TradeDone")
		Telemetry.event(b, "TradeDone")
		finish(t, "Trade done! " .. "Enjoy your new things.")
	elseif state == "aborted" then
		for _, p in { a, b } do
			if DataService.isLoaded(p) then
				refundHere(p, id)
			end
		end
		finish(t, "The trade couldn't save, so everything went back.")
	else
		-- record unreachable: items wait safely in the outboxes; retry soon
		task.delay(30, recover, a)
		task.delay(30, recover, b)
		finish(t, "The trade is taking a moment. It will finish soon.")
	end
end

local actions: { [string]: (Player, any) -> Result } = {}

actions.request = function(player, targetId)
	local target = if type(targetId) == "number" then Players:GetPlayerByUserId(targetId) else nil
	if not target or target == player or not DataService.isLoaded(target) then
		return { ok = false, reason = "gone" }
	end
	if trades[player] or trades[target] then
		return { ok = false, reason = "busy" }
	end
	if not requestLimiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	if not together(player, target) then
		return { ok = false, reason = "circle" }
	end
	requests[target] = { from = player, at = os.clock() }
	tell(target, "request", { from = player.DisplayName, fromId = player.UserId })
	return { ok = true }
end

actions.answer = function(player, accept)
	local r = requests[player]
	requests[player] = nil
	if not r or os.clock() - r.at > REQUEST_SECONDS or r.from.Parent ~= Players then
		return { ok = false, reason = "gone" }
	end
	if accept ~= true then
		tell(r.from, "notice", player.DisplayName .. " said no thanks.")
		return { ok = true }
	end
	if trades[player] or trades[r.from] then
		return { ok = false, reason = "busy" }
	end
	if not together(player, r.from) then
		return { ok = false, reason = "circle" }
	end
	local t: Trade = {
		a = r.from,
		b = player,
		offers = { [r.from] = Transfer.emptyOffer(), [player] = Transfer.emptyOffer() },
		ready = {},
		confirmed = {},
		lockUntil = 0,
		active = os.clock(),
		busy = false,
	}
	trades[r.from] = t
	trades[player] = t
	push(t)
	return { ok = true }
end

actions.offer = function(player, raw)
	local t = trades[player]
	local data = DataService.read(player)
	if not t or t.busy or not data then
		return { ok = false, reason = "gone" }
	end
	local offer, why = resolve(data, raw, player, other(t, player))
	if not offer then
		return { ok = false, reason = why }
	end
	t.offers[player] = describe(raw)
	t.ready, t.confirmed = {}, {}
	t.lockUntil = os.clock() + LOCK_SECONDS
	t.active = os.clock()
	push(t)
	return { ok = true }
end

actions.ready = function(player)
	local t = trades[player]
	if not t or t.busy then
		return { ok = false, reason = "gone" }
	end
	if os.clock() < t.lockUntil then
		return { ok = false, reason = "locked" }
	end
	t.ready[player] = true
	t.active = os.clock()
	push(t)
	return { ok = true }
end

actions.confirm = function(player)
	local t = trades[player]
	if not t or t.busy then
		return { ok = false, reason = "gone" }
	end
	if not (t.ready[t.a] and t.ready[t.b]) then
		return { ok = false, reason = "not_ready" }
	end
	t.confirmed[player] = true
	t.active = os.clock()
	if t.confirmed[t.a] and t.confirmed[t.b] then
		task.spawn(execute, t)
	else
		push(t)
	end
	return { ok = true }
end

actions.cancel = function(player)
	local t = trades[player]
	if t and not t.busy then
		finish(t, player.DisplayName .. " stopped the trade.")
	end
	return { ok = true }
end

local function onAction(player: Player, name: any, arg: any): Result
	if not actionLimiter:allow(player, os.clock()) then
		return { ok = false, reason = "cooldown" }
	end
	local fn = if type(name) == "string" then actions[name] else nil
	if not fn then
		return { ok = false, reason = "unknown" }
	end
	return fn(player, arg)
end

function TradeService.start()
	makeCircle()
	event = Remotes.get("TradeEvent") :: RemoteEvent
	local giftSend = Remotes.get("GiftSend") :: RemoteFunction
	giftSend.OnServerInvoke = onGiftSend
	local giftAnswer = Remotes.get("GiftAnswer") :: RemoteFunction
	giftAnswer.OnServerInvoke = onGiftAnswer
	local tradeAction = Remotes.get("TradeAction") :: RemoteFunction
	tradeAction.OnServerInvoke = onAction

	DataService.onMessage(onMessage)
	DataService.onLoaded(function(player)
		recover(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local t = trades[player]
		if t and not t.busy then
			finish(t, player.DisplayName .. " left, so the trade stopped.")
		end
		requests[player] = nil
		for id, g in gifts do
			if g.from == player or g.to == player then
				gifts[id] = nil
			end
		end
		giftLimiter:forget(player)
		actionLimiter:forget(player)
		requestLimiter:forget(player)
	end)
	-- leaving the circle or going idle ends a trade
	task.spawn(function()
		while true do
			task.wait(1)
			local seen = {}
			for _, t in trades do
				if not seen[t] and not t.busy then
					seen[t] = true
					if os.clock() - t.active > IDLE_SECONDS then
						finish(t, "The trade timed out.")
					elseif not together(t.a, t.b) then
						finish(t, "Someone left the Trade Circle, so the trade stopped.")
					end
				end
			end
		end
	end)
end

return TradeService

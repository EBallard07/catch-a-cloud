--!strict
-- The only code that touches saved player data (D5). Wraps ProfileStore:
-- one session-locked profile per player, loaded through DataSchema (migrate a
-- copy, validate, then use). Other services change data only through
-- DataService.update, which refuses once a session has ended, so no write can
-- race a session end.
--
-- Studio uses a separate DataStore name. Without Studio API access ProfileStore
-- falls back to mock mode on its own and nothing persists between play sessions.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataSchema = require(Shared:WaitForChild("DataSchema"))
local DataConfig = require(Shared.Config:WaitForChild("DataConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Loaned = require(script.Parent.Parent:WaitForChild("Loaned"))

local ProfileStore =
	require(script.Parent.Parent:WaitForChild("Packages"):WaitForChild("ProfileStore")) :: any

local DataService = {}

type Session = { profile: any, active: boolean, left: boolean? }

local sessions: { [Player]: Session } = {}
local loadedListeners: { (Player, number) -> () } = {}
local leavingListeners: { (Player) -> () } = {}
local messageHandler: ((Player, any, () -> ()) -> ())? = nil
local store: any
local dataChanged: RemoteEvent

local function kick(player: Player, message: string)
	if player.Parent == Players then
		player:Kick(message)
	end
end

local function activeSession(player: Player): Session?
	local session = sessions[player]
	if session and session.active and session.profile:IsActive() then
		return session
	end
	return nil
end

local function sendView(player: Player)
	local session = activeSession(player)
	if session then
		local data = session.profile.Data
		dataChanged:FireClient(player, DataSchema.view(data, Loaned.of(data)))
	end
end

-- Runs the onLeaving listeners once per session, whichever way it ends.
local function runLeaving(player: Player, session: Session)
	if session.left then
		return
	end
	session.left = true
	for _, listener in leavingListeners do
		local ok, err = pcall(listener, player)
		if not ok then
			warn("[DataService] onLeaving listener failed: " .. tostring(err))
		end
	end
end

local function onPlayerAdded(player: Player)
	local profile = store:StartSessionAsync(DataConfig.KeyPrefix .. player.UserId, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if profile == nil then
		-- another server holds the lock, DataStores are down, or the player left
		kick(player, DataConfig.LoadFailMessage)
		return
	end
	profile:AddUserId(player.UserId)

	-- Migrate and validate a copy. On failure Profile.Data is never touched, so
	-- ending the session only writes the original back.
	local data, problem = DataSchema.load(profile.Data)
	if not data then
		warn(
			string.format(
				"[DataService] %s save rejected (%s); session ended untouched",
				player.Name,
				tostring(problem)
			)
		)
		profile:EndSession()
		kick(player, DataConfig.DataErrorMessage)
		return
	end

	local now = os.time()
	local offline = DataSchema.offlineSeconds(data.lastSeen, now, DataConfig.OfflineCapSeconds)
	data.lastSeen = now
	profile.Data = data

	local session: Session = { profile = profile, active = true }
	-- stamp the time right before every save (auto-saves and the final save), so
	-- offline growth is measured from the last moment that was actually saved
	profile.OnSave:Connect(function()
		if session.active then
			profile.Data.lastSeen = os.time()
		end
	end)
	profile.OnSessionEnd:Connect(function()
		-- an outside end (another server took the save) skips PlayerRemoving's
		-- settle, so settle here; a no-op if PlayerRemoving already did (Codex)
		runLeaving(player, session)
		session.active = false
		if sessions[player] == session then
			sessions[player] = nil
		end
		kick(player, DataConfig.SessionEndMessage) -- no-op if they already left
	end)

	if player.Parent ~= Players then
		profile:EndSession() -- left while loading
		return
	end
	sessions[player] = session
	for _, listener in loadedListeners do
		task.spawn(listener, player, offline)
	end
	sendView(player)
	-- D28d: gifts and trades arrive as ProfileStore messages, kept in the
	-- profile until handled, even across servers and while offline
	profile:MessageHandler(function(message, processed)
		if messageHandler and session.active then
			messageHandler(player, message, processed)
		end
	end)
end

-- True once the player's save is loaded and its session is still active.
function DataService.isLoaded(player: Player): boolean
	return activeSession(player) ~= nil
end

-- Read-only access to the live data. Do not change the returned table; use update.
function DataService.read(player: Player): DataSchema.Data?
	local session = activeSession(player)
	return if session then session.profile.Data else nil
end

-- Runs `mutate` on the player's data if the session is active, then sends the
-- client a fresh view. `mutate` must not yield. Returns false if refused.
function DataService.update(player: Player, mutate: (DataSchema.Data) -> ()): boolean
	local session = activeSession(player)
	if not session then
		return false
	end
	local ok, err = pcall(mutate, session.profile.Data)
	if not ok then
		warn("[DataService] update failed for " .. player.Name .. ": " .. tostring(err))
		return false
	end
	sendView(player)
	return true
end

-- Re-sends the player's view after a change made outside update (a loan
-- starting or ending changes which clouds are free).
function DataService.refresh(player: Player)
	sendView(player)
end

-- Asks ProfileStore to save now (after a Robux purchase, D28c). Returns false
-- if the session has ended. ProfileStore queues the write; it does not yield.
function DataService.saveNow(player: Player): boolean
	local session = activeSession(player)
	if not session then
		return false
	end
	session.profile:Save()
	return true
end

-- Saves now and waits until the write has landed (D28d: a gift or trade only
-- goes on once the giver's save without the items is safely stored). False if
-- the session ended or no save landed within `timeout` seconds.
function DataService.saveAndWait(player: Player, timeout: number): boolean
	local session = activeSession(player)
	if not session then
		return false
	end
	local landed = false
	local conn = session.profile.OnAfterSave:Connect(function()
		landed = true
	end)
	session.profile:Save()
	local deadline = os.clock() + timeout
	while not landed and os.clock() < deadline and session.active do
		task.wait(0.1)
	end
	conn:Disconnect()
	return landed and session.active
end

-- Leaves `message` in another player's profile (ProfileStore:MessageAsync):
-- it waits there until their server handles it. Yields. False on failure.
function DataService.sendMessage(userId: number, message: any): boolean
	local ok, sent = pcall(function()
		return store:MessageAsync(DataConfig.KeyPrefix .. userId, message)
	end)
	if not ok then
		warn("[DataService] message to " .. userId .. " failed: " .. tostring(sent))
	end
	return ok and sent == true
end

-- Who handles arriving messages: handler(player, message, processed). The
-- handler must call processed() once the message is safely applied.
function DataService.onMessage(handler: (Player, any, () -> ()) -> ())
	messageHandler = handler
end

-- Runs `listener(player)` when a player leaves, before their save ends, so
-- in-memory state can still be written with DataService.update. Must not yield.
-- When the session ends from outside (another server took the save, or the
-- server is closing), it runs after the save has closed: updates are refused
-- there, so only in-memory state (and the other player's save) is settled.
function DataService.onLeaving(listener: (Player) -> ())
	table.insert(leavingListeners, listener)
end

-- Calls `listener(player, offlineSeconds)` each time a save finishes loading.
function DataService.onLoaded(listener: (Player, number) -> ())
	table.insert(loadedListeners, listener)
end

function DataService.init()
	local name = if RunService:IsStudio() then DataConfig.StudioStoreName else DataConfig.StoreName
	store = ProfileStore.New(name, DataSchema.template())
	dataChanged = Remotes.get("DataChanged") :: RemoteEvent

	ProfileStore.OnError:Connect(function(message, storeName, key)
		warn(string.format("[DataService] ProfileStore error (%s/%s): %s", storeName, key, message))
	end)
	ProfileStore.OnCriticalToggle:Connect(function(isCritical)
		warn(
			"[DataService] DataStore trouble: "
				.. (if isCritical then "saving is slow, retrying" else "recovered")
		)
	end)
end

function DataService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			-- settle in-memory state (snatch loans, D31 S5) while the save is still writable
			runLeaving(player, session)
			session.profile:EndSession() -- OnSave stamps lastSeen, then ProfileStore saves
		end
	end)
	-- ProfileStore's own BindToClose saves every active session and waits for it.

	-- say which store and mode this server uses, once ProfileStore knows
	task.spawn(function()
		while ProfileStore.DataStoreState == "NotReady" do
			task.wait(0.5)
		end
		print(
			string.format(
				"[DataService] store %s, DataStore state %s%s",
				store.Name,
				ProfileStore.DataStoreState,
				if ProfileStore.DataStoreState == "Access" then "" else " (mock: nothing persists)"
			)
		)
	end)
end

return DataService

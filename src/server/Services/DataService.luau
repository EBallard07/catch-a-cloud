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

local ProfileStore =
	require(script.Parent.Parent:WaitForChild("Packages"):WaitForChild("ProfileStore")) :: any

local DataService = {}

type Session = { profile: any, active: boolean }

local sessions: { [Player]: Session } = {}
local loadedListeners: { (Player, number) -> () } = {}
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
		dataChanged:FireClient(player, DataSchema.view(session.profile.Data))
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

--!strict
-- The trade record store (D28d, PLAN.md section 22): one key Transfer_<id> in
-- the DataStore "Transfers" saying "committed" or "aborted". UpdateAsync makes
-- commit and abort exclusive: whichever lands first wins and the other reads
-- it back (Transfer.commitState / abortState). Studio without API access gets
-- an in-memory store so trades can still be tested there.

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Transfer = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Transfer"))

local TransferLog = {}

local STORE = if RunService:IsStudio() then "Transfers_Test" else "Transfers"
local store: DataStore? = nil
local memory: { [string]: string } = {}
local useMemory = false

local function getStore(): DataStore?
	if useMemory then
		return nil
	end
	if not store then
		local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, STORE)
		if ok then
			store = result
		elseif RunService:IsStudio() then
			useMemory = true
			warn("[TransferLog] no DataStore access in Studio; trade records kept in memory")
		end
	end
	return store
end

-- Moves the record with `step` (current state -> new state). Returns the state
-- now stored, or nil if the store couldn't be reached (state unknown).
local function update(id: string, step: (string?) -> string): string?
	local s = getStore()
	if useMemory then
		memory[id] = step(memory[id])
		return memory[id]
	end
	if not s then
		return nil
	end
	local result: string? = nil
	for attempt = 1, 3 do
		local ok, value = pcall(function()
			return s:UpdateAsync("Transfer_" .. id, function(current)
				return step(if type(current) == "string" then current else nil)
			end)
		end)
		if ok then
			result = value
			break
		elseif RunService:IsStudio() and attempt == 1 and string.find(tostring(value), "API", 1, true) then
			useMemory = true
			warn("[TransferLog] no DataStore access in Studio; trade records kept in memory")
			memory[id] = step(memory[id])
			return memory[id]
		end
		task.wait(attempt)
	end
	return result
end

function TransferLog.commit(id: string): string?
	return update(id, Transfer.commitState)
end

function TransferLog.abort(id: string): string?
	return update(id, Transfer.abortState)
end

-- The stored state ("committed", "aborted"), "none" if there is no record, or
-- nil if the store couldn't be reached.
function TransferLog.get(id: string): string?
	local s = getStore()
	if useMemory then
		return memory[id] or "none"
	end
	if not s then
		return nil
	end
	local ok, value = pcall(s.GetAsync, s, "Transfer_" .. id)
	if not ok then
		if RunService:IsStudio() and string.find(tostring(value), "API", 1, true) then
			useMemory = true
			return memory[id] or "none"
		end
		return nil
	end
	return if type(value) == "string" then value else "none"
end

return TransferLog

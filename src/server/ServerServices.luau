--!strict
-- The only code that touches MemoryStore, teleporting and server identity, so that a fake can stand in.
-- `real()` is for a published game; `fake()` keeps everything in memory, for tests and for Studio.
local RunService = game:GetService("RunService")

export type Transform = (old: any) -> (any, number?)

export type Backend = {
	jobId: string,
	reservedId: string?, -- set only on a match server
	isVip: boolean, -- a player's own private server
	now: () -> number, -- the same on every server
	guid: () -> string,
	-- Each store call yields, and returns false if the service failed.
	get: (map: string, key: string) -> (boolean, any),
	-- `fn` returns the new value and an optional sort key, or nil to leave things as they are.
	update: (map: string, key: string, fn: Transform, ttl: number) -> (boolean, any),
	remove: (map: string, key: string) -> boolean,
	list: (map: string) -> (boolean, { { key: string, value: any } }?),
	-- To the reserved server `reservedId`, or to a public lobby when it is nil.
	teleport: (userIds: { number }, reservedId: string?) -> boolean,
	-- `result` is the name of an Enum.TeleportResult.
	onTeleportFailed: (fn: (userId: number, result: string) -> ()) -> (),
	kick: (userId: number, message: string) -> (),
}

local PREFIX = "match1_" -- change to start afresh if the stored shape changes

local ServerServices = {}

function ServerServices.real(): Backend
	local Players = game:GetService("Players")
	local HttpService = game:GetService("HttpService")
	local MemoryStoreService = game:GetService("MemoryStoreService")
	local TeleportService = game:GetService("TeleportService")

	local function map(name: string): any
		return MemoryStoreService:GetSortedMap(PREFIX .. name)
	end
	local function try(what: string, fn: () -> any): (boolean, any)
		local ok, result = pcall(fn)
		if not ok then
			warn(`Matchmaking: {what} failed: {result}`)
		end
		return ok, if ok then result else nil
	end
	local function present(userIds: { number }): { Player }
		local list = {}
		for _, id in userIds do
			local player = Players:GetPlayerByUserId(id)
			if player then
				table.insert(list, player)
			end
		end
		return list
	end

	local reserved = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
	return {
		jobId = game.JobId,
		reservedId = if reserved then game.PrivateServerId else nil,
		isVip = game.PrivateServerId ~= "" and not reserved,
		now = function()
			return workspace:GetServerTimeNow()
		end,
		guid = function()
			return HttpService:GenerateGUID(false)
		end,
		get = function(name, key)
			return try("read", function()
				return (map(name):GetAsync(key))
			end)
		end,
		update = function(name, key, fn, ttl)
			return try("write", function()
				return (map(name):UpdateAsync(key, function(old)
					return fn(old)
				end, ttl))
			end)
		end,
		remove = function(name, key)
			return (try("remove", function()
				map(name):RemoveAsync(key)
				return nil
			end))
		end,
		list = function(name)
			return try("list", function()
				return map(name):GetRangeAsync(Enum.SortDirection.Ascending, 200)
			end)
		end,
		teleport = function(userIds, reservedId)
			local players = present(userIds)
			if #players == 0 then
				return true
			end
			return (
				try("teleport", function()
					local options = Instance.new("TeleportOptions")
					if reservedId then
						options.ReservedServerId = reservedId
					end
					TeleportService:TeleportAsync(game.PlaceId, players, options)
					return nil
				end)
			)
		end,
		onTeleportFailed = function(fn)
			TeleportService.TeleportInitFailed:Connect(function(player, result, message)
				warn(`Matchmaking: teleport of {player.Name} failed: {result.Name} {message}`)
				fn(player.UserId, result.Name)
			end)
		end,
		kick = function(userId, message)
			local player = Players:GetPlayerByUserId(userId)
			if player then
				player:Kick(message)
			end
		end,
	}
end

-- What fake servers share. `down` makes every store call fail; `failNext` makes the next N fail.
export type Store = {
	maps: { [string]: { [string]: { value: any, sort: number, expires: number } } },
	down: boolean,
	failNext: number,
}

function ServerServices.fakeStore(): Store
	return { maps = {}, down = false, failNext = 0 }
end

-- Copies in and out, as a real store would, so that nobody changes stored data by holding on to it.
local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, inner in value do
		result[key] = copy(inner)
	end
	return result
end

export type Fake = {
	teleports: { { players: { number }, reservedId: string? } },
	kicked: { number },
	teleportFails: number, -- the next N teleport calls fail
	failTeleport: (userId: number, result: string) -> (),
}

function ServerServices.fake(store: Store, clock: () -> number, jobId: string, reservedId: string?): (Backend, Fake)
	local listeners: { (number, string) -> () } = {}
	local count = 0
	local fake: Fake
	fake = {
		teleports = {},
		kicked = {},
		teleportFails = 0,
		failTeleport = function(userId, result)
			for _, fn in listeners do
				fn(userId, result)
			end
		end,
	}
	local function up(): boolean
		if store.failNext > 0 then
			store.failNext -= 1
			return false
		end
		return not store.down
	end
	local function entry(name: string, key: string)
		local map: any = store.maps[name]
		if not map then
			map = {}
			store.maps[name] = map
		end
		local found: any = map[key]
		if found and found.expires <= clock() then
			found = nil
		end
		return map, found
	end
	local backend: Backend = {
		jobId = jobId,
		reservedId = reservedId,
		isVip = false,
		now = clock,
		guid = function()
			count += 1
			return `{jobId}-{count}`
		end,
		get = function(name, key)
			if not up() then
				return false, nil
			end
			local _, found = entry(name, key)
			return true, if found then copy(found.value) else nil
		end,
		update = function(name, key, fn, ttl)
			if not up() then
				return false, nil
			end
			local map, found = entry(name, key)
			local value, sort = fn(if found then copy(found.value) else nil)
			if value == nil then
				return true, nil
			end
			map[key] = { value = copy(value), sort = sort or 0, expires = clock() + ttl }
			return true, copy(value)
		end,
		remove = function(name, key)
			if not up() then
				return false
			end
			local map: any = entry(name, key)
			map[key] = nil
			return true
		end,
		list = function(name)
			if not up() then
				return false, nil
			end
			local items: { any } = {}
			for key, found in store.maps[name] or {} do
				if found.expires > clock() then
					table.insert(items, { key = key, value = copy(found.value), sort = found.sort })
				end
			end
			table.sort(items, function(a: any, b: any)
				if a.sort ~= b.sort then
					return a.sort < b.sort
				end
				return a.key < b.key
			end)
			return true, items
		end,
		teleport = function(userIds, target)
			if fake.teleportFails > 0 then
				fake.teleportFails -= 1
				return false
			end
			table.insert(fake.teleports, { players = table.clone(userIds), reservedId = target })
			return true
		end,
		onTeleportFailed = function(fn)
			table.insert(listeners, fn)
		end,
		kick = function(userId)
			table.insert(fake.kicked, userId)
		end,
	}
	return backend, fake
end

-- Studio can't teleport, and unpublished places have no MemoryStore.
function ServerServices.inStudio(): boolean
	return RunService:IsStudio()
end

return ServerServices

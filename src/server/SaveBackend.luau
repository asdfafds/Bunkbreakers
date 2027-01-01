--!strict
-- Where saves are kept: the real data store in a published game, memory in Studio or when there is none.
-- In Studio the real store is never touched, so testing can't damage players' progress.
local RunService = game:GetService("RunService")

local STORE = "Progress"

export type Backend = {
	update: (userId: number, transform: (old: any) -> any) -> (),
	budget: () -> number,
}

local function memory(): Backend
	local values: { [number]: any } = {}
	return {
		update = function(userId, transform)
			local value = transform(values[userId])
			if value ~= nil then
				values[userId] = value
			end
		end,
		budget = function()
			return math.huge
		end,
	}
end

local function dataStore(service: any, store: any): Backend
	return {
		update = function(userId, transform)
			-- The UserId is in the key and listed on it, so erasure requests can find it.
			store:UpdateAsync(`Player_{userId}`, function(old: any, info: any)
				local value = transform(old)
				if value == nil then
					return nil
				end
				return value, { userId }, if info then info:GetMetadata() else {}
			end)
		end,
		budget = function()
			local ok, budget = pcall(function()
				return math.min(
					service:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardRead),
					service:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardWrite)
				)
			end)
			return if ok then budget else 1
		end,
	}
end

return function(): Backend
	-- GameId is 0 in a place that was never published.
	local gameId = (game :: any).GameId
	if RunService:IsStudio() or not gameId or gameId == 0 then
		return memory()
	end
	local ok, service, store = pcall(function(): (any, any)
		local found = game:GetService("DataStoreService")
		return found, found:GetDataStore(STORE)
	end)
	if not ok then
		warn(`Data stores are unavailable, so progress is not kept: {service}`)
		return memory()
	end
	return dataStore(service, store)
end

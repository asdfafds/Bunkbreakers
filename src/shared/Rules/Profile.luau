--!strict
-- What is remembered about a player between sessions. Plain data, safe to store.
export type Data = {
	version: number,
	stars: number, -- earned by playing, spent on kits and cosmetics; never sold
	kits: { [string]: boolean }, -- unlocked kits; free ones are not listed
	kit: string?, -- last one chosen
	cosmetics: { [string]: boolean }, -- owned
	wearing: { [string]: string }, -- cosmetic slot -> cosmetic id
	rating: number,
	ranked: number, -- ranked matches played
	stats: { [string]: number }, -- matches, wins, kills, finals, beds
}

local Profile = { Version = 1, StartRating = 1000 }

-- Far above anything earned by playing; only stops damaged numbers from spreading.
local MAX_COUNT = 1e9
local MAX_RATING = 1e5
local MAX_TEXT = 100
local MAX_DEPTH = 6

-- [n] turns a version n save into version n + 1. Version 0 is a save that has no version field.
local Migrations: { [number]: (old: { [any]: any }) -> () } = {
	[0] = function() end,
}

function Profile.new(): Data
	return {
		version = Profile.Version,
		stars = 0,
		kits = {},
		kit = nil,
		cosmetics = {},
		wearing = {},
		rating = Profile.StartRating,
		ranked = 0,
		stats = { matches = 0, wins = 0, kills = 0, finals = 0, beds = 0 },
	}
end

local function finite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

-- Data stores refuse strings that aren't UTF-8.
local function text(value: any): boolean
	return type(value) == "string" and #value <= MAX_TEXT and utf8.len(value) ~= nil
end

local function count(value: any, default: number, max: number): number
	if not finite(value) or value < 0 then
		return default
	end
	return math.min(math.floor(value), max)
end

local function entries(value: any): { [any]: any }
	return if type(value) == "table" then value else {}
end

local function owned(value: any): { [string]: boolean }
	local result = {}
	for id, has in entries(value) do
		if text(id) and has == true then
			result[id] = true
		end
	end
	return result
end

-- A copy holding only what can be stored, for fields this code doesn't know about.
local function storable(value: any, depth: number): any
	if type(value) == "boolean" or finite(value) or (type(value) == "string" and utf8.len(value) ~= nil) then
		return value
	elseif type(value) ~= "table" or depth >= MAX_DEPTH then
		return nil
	end
	local result, length = {}, #value
	for key, entry in value do
		-- Only whole lists or text keys survive a data store.
		if text(key) or (type(key) == "number" and key % 1 == 0 and key >= 1 and key <= length) then
			result[key] = storable(entry, depth + 1)
		end
	end
	return result
end

-- A clean, up-to-date copy of a stored save. Damaged fields get their starting value. Returns nil and why when
-- the whole save must be left alone: "damaged", or "newer" (written by a later version of the game).
function Profile.load(raw: any): (Data?, string?)
	if type(raw) ~= "table" then
		return nil, "damaged"
	end
	local version: any = raw.version
	if version == nil then
		version = 0
	end
	if not finite(version) or version < 0 or version % 1 ~= 0 then
		return nil, "damaged"
	elseif version > Profile.Version then
		return nil, "newer"
	end
	local old = table.clone(raw)
	for step = version, Profile.Version - 1 do
		Migrations[step](old)
	end

	local data = Profile.new()
	local extra: { [any]: any } = data :: any
	for key, value in old do
		if text(key) and extra[key] == nil and key ~= "kit" then
			extra[key] = storable(value, 1)
		end
	end
	data.stars = count(old.stars, 0, MAX_COUNT)
	data.kits = owned(old.kits)
	data.kit = if text(old.kit) then old.kit else nil
	data.cosmetics = owned(old.cosmetics)
	for slot, id in entries(old.wearing) do
		if text(slot) and text(id) then
			data.wearing[slot] = id
		end
	end
	data.rating = count(old.rating, Profile.StartRating, MAX_RATING)
	data.ranked = count(old.ranked, 0, MAX_COUNT)
	for name, value in entries(old.stats) do
		if text(name) then
			data.stats[name] = count(value, data.stats[name] or 0, MAX_COUNT)
		end
	end
	return data, nil
end

return Profile

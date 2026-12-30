--!strict
-- How hard a player hits a block, given the tools they own.
local Config = require("../Config")

local Breaking = {}

-- Damage per hit and the tool used ("hand" if none fits). Zero means they need a better tool.
function Breaking.power(owned: { [string]: boolean }, kind: string): (number, string)
	if kind == "bed" then
		return Config.Break.BedPower, "hand"
	end
	local block = (Config.Blocks :: any)[kind]
	if not block then
		return 0, "hand"
	end
	local best, tool = if block.Level <= Config.Break.HandMaxLevel then Config.Break.HandPower else 0, "hand"
	for id, info in Config.Break.Tools :: { [string]: { Power: number, Blocks: { string } } } do
		if owned[id] and info.Power > best and table.find(info.Blocks, kind) then
			best, tool = info.Power, id
		end
	end
	return best, tool
end

-- The weakest tool that works on a block hands can't manage.
function Breaking.needs(kind: string): string?
	local needed: string? = nil
	local weakest = math.huge
	for id, info in Config.Break.Tools :: { [string]: { Power: number, Blocks: { string } } } do
		if info.Power < weakest and table.find(info.Blocks, kind) then
			needed, weakest = id, info.Power
		end
	end
	return needed
end

return Breaking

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

-- How far along a ray (from o, unit or not, direction d) it enters the cube of half-width `half` around c.
function Breaking.rayBox(o: { number }, d: { number }, c: { number }, half: number): number?
	local near: number, far: number = 0, math.huge
	for axis = 1, 3 do
		local from: number, along: number = o[axis] - c[axis], d[axis]
		if math.abs(along) < 1e-9 then
			if math.abs(from) > half then
				return nil
			end
		else
			local a, b = (-half - from) / along, (half - from) / along
			near = math.max(near, math.min(a, b))
			far = math.min(far, math.max(a, b))
		end
	end
	return if near <= far then near else nil
end

return Breaking

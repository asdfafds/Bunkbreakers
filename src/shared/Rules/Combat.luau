--!strict
local Config = require("../Config")

export type Vec = { X: number, Y: number, Z: number }

local Combat = {}

-- `bonusVsDiamond` is the hammer's extra share of damage against Diamond and Red Diamond armor.
function Combat.damage(base: number, edgeLevel: number, armorTier: number, bonusVsDiamond: number?): number
	local reduction = Config.Combat.ArmorReduction[armorTier] or 0
	local bonus = if bonusVsDiamond and armorTier >= Config.Combat.DiamondArmorTier then bonusVsDiamond else 0
	return base * (1 + bonus) * (1 + edgeLevel * Config.Upgrades.edge.PerLevel) * (1 - reduction)
end

-- How far away a target is if `aim` can hit it, or nil. Aim is judged on the horizontal plane.
function Combat.reachTo(from: Vec, aim: Vec, target: Vec): number?
	local dx, dy, dz = target.X - from.X, target.Y - from.Y, target.Z - from.Z
	local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
	if not (distance <= Config.Combat.Reach) then
		return nil
	end
	local flat = math.sqrt(dx * dx + dz * dz)
	local aimFlat = math.sqrt(aim.X * aim.X + aim.Z * aim.Z)
	if flat < 2 then
		return distance -- practically inside each other, so any aim counts
	end
	if not (aimFlat > 1e-3) or not ((dx * aim.X + dz * aim.Z) / (flat * aimFlat) >= Config.Combat.MinAimDot) then
		return nil
	end
	return distance
end

return Combat

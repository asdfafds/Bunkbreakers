--!strict
-- Trestle's ability: a short straight clay walkway laid from under your feet, out of your own clay.
-- Every block goes through the same checks as one placed by hand, and the run stops at the first refusal.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Grid = require(Shared.Grid)
local Net = require(Shared.Net)
local Roster = require(script.Parent.Parent.Roster)
local World = require(script.Parent.Parent.World)

local LENGTH = 5 -- blocks, each one clay from the inventory

return function(player: Player, root: BasePart, aim: Vector3, team: string): boolean
	local state = Roster.get(player)
	if not state then
		return false
	end
	local have = math.min(state.inventory.blocks.clay or 0, LENGTH)
	local alongX = math.abs(aim.X) > math.abs(aim.Z)
	local fx = if alongX then math.sign(aim.X) else 0
	local fz = if alongX then 0 else math.sign(aim.Z)
	local feet = Grid.toCell(root.Position - Vector3.new(0, 2.5, 0))
	local y = feet.y - 1
	-- Only from solid footing (or just past its edge), so it can't catch a fall.
	local standing = World.at({ x = feet.x, y = y, z = feet.z })
		or World.at({ x = feet.x - fx, y = y, z = feet.z - fz })
	if have < 1 or not standing then
		return false
	end
	local laid: { Vector3 } = {}
	for i = 0, LENGTH do
		if #laid >= have then
			break
		end
		local cell = { x = feet.x + fx * i, y = y, z = feet.z + fz * i }
		if not World.at(cell) then
			if not World.place(cell, "clay", team, root) then
				break
			end
			table.insert(laid, Grid.toWorld(cell))
		end
	end
	if #laid == 0 then
		return false
	end
	state.inventory.blocks.clay -= #laid
	Roster.sendInventory(player)
	Net.Effect:FireAllClients("KitCatwalk", { cells = laid })
	return true
end

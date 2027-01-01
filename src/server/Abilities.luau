--!strict
-- One function per kit. Return false if nothing happened, so the cooldown isn't spent.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Grid = require(Shared.Grid)
local Brace = require(script.Parent.Kits.Brace)
local Catwalk = require(script.Parent.Kits.Catwalk)
local Pennant = require(script.Parent.Kits.Pennant)
local Roster = require(script.Parent.Roster)
local World = require(script.Parent.World)

export type Context = {
	player: Player,
	humanoid: Humanoid,
	root: BasePart,
	aim: Vector3, -- flat unit vector
	team: string,
	teamOf: (Player) -> string?,
}

local HEAL_AMOUNT = 35
local HEAL_RADIUS = 18

return {
	bulwark = function(ctx: Context): boolean
		-- Snap to the nearest axis so the wall lines up with the grid.
		local alongX = math.abs(ctx.aim.X) > math.abs(ctx.aim.Z)
		local fx = if alongX then math.sign(ctx.aim.X) else 0
		local fz = if alongX then 0 else math.sign(ctx.aim.Z)
		local feet = Grid.toCell(ctx.root.Position - Vector3.new(0, 2.5, 0))
		local placed = false
		for y = 0, 2 do
			for _, side in { 0, -1, 1 } do
				local cell = {
					x = feet.x + fx * 2 + (if alongX then 0 else side),
					y = feet.y + y,
					z = feet.z + fz * 2 + (if alongX then side else 0),
				}
				if World.place(cell, "clay", ctx.team) then
					placed = true
				end
			end
		end
		return placed
	end,

	gust = function(ctx: Context): boolean
		ctx.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		ctx.root.AssemblyLinearVelocity = ctx.aim * 45 + Vector3.new(0, 80, 0)
		return true
	end,

	mender = function(ctx: Context): boolean
		local healed = false
		for _, other in Players:GetPlayers() do
			local humanoid, root = Roster.body(other)
			if
				humanoid
				and root
				and ctx.teamOf(other) == ctx.team
				and (root.Position - ctx.root.Position).Magnitude <= HEAL_RADIUS
				and humanoid.Health < humanoid.MaxHealth
			then
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + HEAL_AMOUNT)
				healed = true
			end
		end
		return healed
	end,

	trestle = function(ctx: Context): boolean
		return Catwalk(ctx.player, ctx.root, ctx.aim, ctx.team)
	end,

	stalwart = function(ctx: Context): boolean
		return Brace(ctx.player, ctx.humanoid)
	end,

	quartermaster = function(ctx: Context): boolean
		return Pennant(ctx.player, ctx.root, ctx.team)
	end,
} :: { [string]: (Context) -> boolean }

--!strict
-- One function per kit. Return false if nothing happened, so the cooldown isn't spent.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Brace = require(script.Parent.Kits.Brace)
local Catwalk = require(script.Parent.Kits.Catwalk)
local Pennant = require(script.Parent.Kits.Pennant)
local Net = require(Shared.Net)
local Bramble = require(script.Parent.Features.Bramble)
local Gust = require(script.Parent.Features.Gust)
local Lookout = require(script.Parent.Features.Lookout)
local Roster = require(script.Parent.Roster)
local Targets = require(script.Parent.Targets)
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

local function refuse(ctx: Context, message: string): boolean
	Net.Notice:FireClient(ctx.player, message, "FCA5A5")
	return false
end

-- Would a block here bury somebody? World only looks for players, and bots can be walled in too.
local function occupied(position: Vector3, targets: { Targets.Target }): boolean
	local reach = Config.CellSize / 2 + 0.5
	for _, target in targets do
		local offset = target.root.Position - position
		if math.abs(offset.X) < reach and math.abs(offset.Z) < reach and offset.Y > -reach and offset.Y < 4 then
			return true
		end
	end
	return false
end

return {
	bulwark = function(ctx: Context): boolean
		-- Snap to the nearest axis so the wall lines up with the grid.
		local alongX = math.abs(ctx.aim.X) > math.abs(ctx.aim.Z)
		local fx = if alongX then math.sign(ctx.aim.X) else 0
		local fz = if alongX then 0 else math.sign(ctx.aim.Z)
		local feet = Grid.toCell(ctx.root.Position - Vector3.new(0, 2.5, 0))
		-- Used mid-jump, the wall still stands on the floor below rather than hanging out of reach of it.
		local base = feet.y
		while base > feet.y - 3 and not World.at({ x = feet.x + fx * 2, y = base - 1, z = feet.z + fz * 2 }) do
			base -= 1
		end
		if not World.at({ x = feet.x + fx * 2, y = base - 1, z = feet.z + fz * 2 }) then
			base = feet.y
		end
		local targets = Targets.all()
		local placed: { Vector3 } = {}
		for y = 0, 2 do
			for _, side in { 0, -1, 1 } do
				local cell = {
					x = feet.x + fx * 2 + (if alongX then 0 else side),
					y = base + y,
					z = feet.z + fz * 2 + (if alongX then side else 0),
				}
				local position = Grid.toWorld(cell)
				-- The builder's body is passed so that the wall can't appear on the far side of another one.
				if not occupied(position, targets) and World.place(cell, "clay", ctx.team, ctx.root) then
					table.insert(placed, position)
				end
			end
		end
		if #placed == 0 then
			return refuse(ctx, "No room for a wall there")
		end
		Net.Effect:FireAllClients("Rampart", { blocks = placed })
		return true
	end,

	gust = function(ctx: Context): boolean
		return Gust.use(ctx.player, ctx.humanoid, ctx.root, ctx.aim)
	end,

	mender = function(ctx: Context): boolean
		local healed: { number } = {}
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
				table.insert(healed, other.UserId)
			end
		end
		if #healed == 0 then
			return refuse(ctx, "Nobody nearby needs healing")
		end
		Net.Effect:FireAllClients("Mend", { position = ctx.root.Position, radius = HEAL_RADIUS, healed = healed })
		return true
	end,

	lookout = function(ctx: Context): boolean
		return Lookout.use(ctx.player, ctx.root, ctx.team)
	end,

	bramble = function(ctx: Context): boolean
		local used = Bramble.use(ctx.player, ctx.root, ctx.team, ctx.aim)
		local state = Roster.get(ctx.player)
		if used and state then
			state.protectedUntil = 0 -- thorns are an attack, and attacking gives up spawn protection
		end
		return used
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

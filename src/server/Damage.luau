--!strict
-- The only code that hurts anyone. Every weapon, projectile and explosion goes through Damage.apply.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Combat = require(Shared.Rules.Combat)
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Carry = require(script.Parent.Carry)
local Roster = require(script.Parent.Roster)
local Round = require(script.Parent.Round)
local Signals = require(script.Parent.Signals)
local Targets = require(script.Parent.Targets)

export type Hit = {
	target: Targets.Target,
	base: number, -- before armor and upgrades
	source: string, -- "sword", "hammer", "bow", "crossbow", "tnt", "fireball", "bot"
	attacker: Player?, -- nil for a bot
	team: string?, -- the attacker's team; teammates are never hurt
	bonusVsDiamond: number?,
	knockback: Vector3?, -- velocity to add
}

local Damage = {}

-- Abilities may soften a hit that counts: each returns the damage to take and whether the push still happens.
Damage.guards = {} :: { (hit: Hit, damage: number) -> (number, boolean) }

-- Returns the damage dealt, or nil if the hit doesn't count.
function Damage.apply(hit: Hit): number?
	local target, attacker = hit.target, hit.attacker
	local own = attacker ~= nil and target.player == attacker
	if target.isProtected or target.humanoid.Health <= 0 or (hit.team == target.team and not own) then
		return nil
	end
	local edge = if attacker and hit.team then Round.upgradesOf(hit.team).edge else 0
	local damage = Combat.damage(hit.base, edge, target.armor, hit.bonusVsDiamond)
	local pushed = true
	for _, guard in Damage.guards do
		local softened, push = guard(hit, damage)
		damage, pushed = softened, pushed and push
	end
	if attacker and not own then
		target.hitBy(attacker.UserId)
		local state = Roster.get(attacker)
		if state then
			state.protectedUntil = 0 -- attacking gives up spawn protection
		end
	end
	if hit.knockback and pushed then
		-- On the ground, the Humanoid would cancel the push straight away.
		target.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		target.root.AssemblyLinearVelocity += hit.knockback
		local combat = Config.Combat
		Carry.nudge(target.root, hit.knockback, combat.KnockbackHold, combat.KnockbackRest, "HitCarry")
	end
	target.humanoid:TakeDamage(damage)
	if attacker and not own then
		Net.HitConfirmed:FireClient(attacker, damage)
	end
	Signals.Hit.fire(target, attacker, damage, hit.source)
	return damage
end

return Damage

--!strict
-- The bows. The client only says which bow and which way; everything else is checked and decided here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Inventory = require(Shared.Rules.Inventory)
local Net = require(Shared.Net)
local Damage = require(script.Parent.Parent.Damage)
local Projectiles = require(script.Parent.Parent.Projectiles)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)

-- What the clients draw for each bow's arrow.
local LOOKS = { bow = "Arrow", crossbow = "Bolt", redBow = "RedArrow" }

-- One reload for all the bows, so changing bow never beats the wait of the one just shot. A shot may
-- arrive a little early, since ping varies, but the next wait is counted from when it was due: however
-- a client spaces its requests, it never gets more than EarlyAllowance ahead of the honest rate.
local function tryShoot(state: Roster.State, cooldown: number): boolean
	local now = os.clock()
	local due = state.cooldowns.bow or 0
	if now < due - Config.Arrow.EarlyAllowance then
		return false
	end
	state.cooldowns.bow = math.max(now, due) + cooldown
	return true
end

local function onShoot(player: Player, bowId: unknown, aim: unknown)
	if type(bowId) ~= "string" or typeof(aim) ~= "Vector3" then
		return
	end
	local bow = (Config.Bows :: any)[bowId]
	local direction = aim :: Vector3
	local length = direction.Magnitude
	-- Written so that NaN and infinity fail too.
	if not (bow and length > 0.95 and length < 1.05) then
		return
	end
	direction /= length
	local team, state = Round.activeTeam(player), Roster.get(player)
	local _, root = Roster.body(player)
	if not (team and state and root) then
		return
	end
	-- Only the bow in hand can shoot, as with the melee weapons.
	if bowId ~= state.equipped then
		return
	end
	local inventory = state.inventory
	if not inventory.owned[bowId] or inventory.items.arrows < 1 then
		return
	end
	if not tryShoot(state, bow.Cooldown) then
		return
	end
	Inventory.useItem(inventory, "arrows")
	state.protectedUntil = 0 -- attacking gives up spawn protection
	Roster.sendInventory(player)

	local flat = Vector3.new(direction.X, 0, direction.Z)
	local push = if flat.Magnitude > 1e-3 then flat.Unit * bow.Knockback else Vector3.zero
	Projectiles.launch({
		origin = root.Position + Vector3.new(0, Config.Arrow.EyeHeight, 0),
		velocity = direction * bow.Speed,
		gravity = Config.Arrow.Gravity,
		radius = Config.Arrow.Radius,
		lifetime = Config.Arrow.Lifetime,
		owner = player,
		team = team,
		effect = LOOKS[bowId] or "Arrow",
		strikes = true,
		onHit = function(target)
			if target then
				Damage.apply({
					target = target,
					base = bow.Damage,
					source = bowId,
					attacker = player,
					team = team,
					knockback = push + Vector3.new(0, Config.Arrow.KnockbackUp, 0),
				})
			end
		end,
	})
end

return {
	start = function()
		Net.Shoot.OnServerEvent:Connect(onShoot)
	end,
}

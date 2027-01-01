--!strict
-- Stalwart's ability: a moment of guard that takes most of the sting and all of the shove out of one hit.
-- A hammer smashes straight through it, and attacking drops it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Damage = require(script.Parent.Parent.Damage)
local Signals = require(script.Parent.Parent.Signals)

local SECONDS = 1.5
local TAKEN = 0.4 -- share of the damage that still gets through

type Guard = { humanoid: Humanoid, ends: number }

local guards: { [Player]: Guard } = {}

-- `how` is "blocked", "broken" or "dropped".
local function finish(player: Player, how: string)
	if guards[player] then
		guards[player] = nil
		Net.Effect:FireAllClients("KitBraceEnd", { userId = player.UserId, how = how })
	end
end

local function clear()
	for player in table.clone(guards) do
		finish(player, "dropped")
	end
end

table.insert(Damage.guards, function(hit: Damage.Hit, damage: number): (number, boolean)
	local attacker, player = hit.attacker, hit.target.player
	if attacker and attacker ~= player then
		finish(attacker, "dropped")
	end
	local guard = if player then guards[player] else nil
	if not (player and guard and guard.humanoid == hit.target.humanoid and os.clock() < guard.ends) then
		return damage, true
	end
	if hit.source == "hammer" then
		finish(player, "broken")
		return damage, true
	end
	finish(player, "blocked")
	return damage * TAKEN, false
end)

Signals.Swung.on(function(player: Player)
	finish(player, "dropped")
end)
Signals.PlayerDied.on(function(player: Player)
	finish(player, "dropped")
end)
Signals.PlayerRemoving.on(function(player: Player)
	finish(player, "dropped")
end)
Signals.MatchStarted.on(clear)
Signals.MatchEnded.on(clear)
Signals.WorldReset.on(clear)

return function(player: Player, humanoid: Humanoid): boolean
	local guard = guards[player]
	if guard and guard.humanoid == humanoid and os.clock() < guard.ends then
		return false
	end
	guards[player] = { humanoid = humanoid, ends = os.clock() + SECONDS }
	Net.Effect:FireAllClients("KitBrace", { userId = player.UserId, seconds = SECONDS })
	return true
end

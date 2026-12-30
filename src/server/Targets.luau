--!strict
-- Everyone who can be hit right now: living players and practice bots, seen the same way.
local Players = game:GetService("Players")
local Roster = require(script.Parent.Roster)
local Round = require(script.Parent.Round)

export type Target = {
	id: number, -- UserId, or a negative number for a bot
	name: string,
	team: string,
	humanoid: Humanoid,
	root: BasePart,
	armor: number, -- tier
	player: Player?,
	isProtected: boolean,
	hitBy: (userId: number) -> (), -- records who gets credit for a kill
}

local Targets = {}
local bots: { [number]: () -> Target? } = {}

-- `get` returns the bot's current state, or nil while it can't be hit.
function Targets.addBot(id: number, get: () -> Target?)
	assert(id < 0, "bot ids are negative")
	bots[id] = get
end

function Targets.removeBot(id: number)
	bots[id] = nil
end

function Targets.ofPlayer(player: Player): Target?
	local team, state = Round.activeTeam(player), Roster.get(player)
	local humanoid, root = Roster.body(player)
	if not (team and state and humanoid and root) then
		return nil
	end
	return {
		id = player.UserId,
		name = player.DisplayName,
		team = team,
		humanoid = humanoid,
		root = root,
		armor = state.inventory.armor,
		player = player,
		isProtected = os.clock() < state.protectedUntil,
		hitBy = function(userId: number)
			state.lastHitBy = userId
			state.lastHitAt = os.clock()
		end,
	}
end

function Targets.find(id: number): Target?
	if bots[id] then
		return bots[id]()
	end
	local player = Players:GetPlayerByUserId(id)
	return if player then Targets.ofPlayer(player) else nil
end

function Targets.all(): { Target }
	local result = {}
	for _, player in Players:GetPlayers() do
		local target = Targets.ofPlayer(player)
		if target then
			table.insert(result, target)
		end
	end
	for _, get in bots do
		local target = get()
		if target then
			table.insert(result, target)
		end
	end
	return result
end

return Targets

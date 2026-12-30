--!strict
-- Who is a ghost right now. Features/GhostLife turns players into ghosts and back; other ghost features read this.
export type Ghost = { player: Player, team: string, root: BasePart }

local Ghosts = {}
local ghosts: { [Player]: Ghost } = {}

function Ghosts.set(player: Player, ghost: Ghost?)
	ghosts[player] = ghost
end

function Ghosts.get(player: Player): Ghost?
	return ghosts[player]
end

function Ghosts.all(): { [Player]: Ghost }
	return ghosts
end

return Ghosts

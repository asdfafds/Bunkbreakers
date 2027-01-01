--!strict
-- Who gets a victory celebration: the members of the winning team still standing when the match ends.
local Victory = {}

export type Match = {
	phase: string,
	winner: string?,
	members: { [string]: { team: string, status: string } },
}

-- Their user ids (as the match state keys them), each with their team.
function Victory.celebrants(match: Match?): { [string]: string }
	local found: { [string]: string } = {}
	if match and match.phase == "Ended" and match.winner then
		for userId, member in match.members do
			if member.team == match.winner and member.status == "alive" then
				found[userId] = member.team
			end
		end
	end
	return found
end

return Victory

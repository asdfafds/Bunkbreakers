--!strict
-- Who may see a title. In a match it must never give a position away, so only living teammates get one.
export type Match = { phase: string, members: { [string]: { team: string, status: string } } }

local Title = {
	OpenDistance = 60, -- studs from the camera, in the lobby and after a match
	TeamDistance = 35, -- during a match
}

-- How far away this viewer may read this owner's title, or nil for not at all.
function Title.distance(match: Match?, viewer: number, owner: number): number?
	if not match then
		return nil -- until the server has said what is going on
	end
	if match.phase ~= "Playing" then
		return Title.OpenDistance
	end
	local mine, theirs = match.members[tostring(viewer)], match.members[tostring(owner)]
	if viewer == owner or not mine or not theirs or mine.team ~= theirs.team or theirs.status ~= "alive" then
		return nil
	end
	return Title.TeamDistance
end

return Title

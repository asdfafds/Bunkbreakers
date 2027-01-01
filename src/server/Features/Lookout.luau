--!strict
-- The Lookout kit: a signal flare that shows nearby enemies to your whole team for a few seconds. The price
-- of looking is being seen: everyone sees where the flare went up, and those it finds are told.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Round = require(script.Parent.Parent.Round)
local Targets = require(script.Parent.Parent.Targets)

local RANGE = 70
local SECONDS = 4

local Lookout = {}

-- Always counts as used, even when nobody is found: "nobody is near" is worth knowing too.
function Lookout.use(player: Player, root: BasePart, team: string): boolean
	local found: { Instance } = {}
	for _, target in Targets.all() do
		if target.team ~= team and (target.root.Position - root.Position).Magnitude <= RANGE then
			local character = target.root.Parent
			if character then
				table.insert(found, character)
			end
			if target.player then
				Net.Notice:FireClient(target.player, "A signal flare has spotted you!", "FDBA74")
				Net.Effect:FireClient(target.player, "Spotted", { seconds = SECONDS })
			end
		end
	end
	Net.Effect:FireAllClients("FlareUp", { position = root.Position })
	for _, mate in Players:GetPlayers() do
		if Round.activeTeam(mate) == team then
			Net.Effect:FireClient(mate, "Flare", { targets = found, seconds = SECONDS })
		end
	end
	local count = #found
	Net.Notice:FireClient(
		player,
		if count == 0 then "Your flare found nobody nearby" else `Your flare spotted {count} nearby`,
		"FDE68A"
	)
	return true
end

-- Nothing to keep or clean up on the server; the marks live and die on the clients.
function Lookout.start() end

return Lookout

--!strict
-- The lobby vote for the next map. Swapping rebuilds the world, so votes only count up until a few seconds
-- before the start; then the vote locks and the map is swapped once.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ActiveMap = require(Shared.Maps.Active)
local Catalog = require(Shared.Maps.Catalog)
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Rules = require(Shared.Rules.MapVote)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

local COOLDOWN = 0.3

local ids: { string } = {}
local names: { [string]: string } = {}
for _, map in Catalog do
	table.insert(ids, map.Id)
	names[map.Id] = map.Name
end

local votes: { [Player]: string } = {}
local lastPlayed: string? = nil
local offer: { string } = {}
-- One roll for each lobby, so a countdown that stops and restarts doesn't reshuffle ties and Random.
local roll = 0
local locked: string? = nil -- the map the next match will use, once the vote has closed

-- A Studio tester who asked for a map keeps it.
local function fixed(): boolean
	return RunService:IsStudio() and type(workspace:GetAttribute("StudioMap")) == "string"
end

local function open(): boolean
	local phase = Round.phase()
	return (phase == "Waiting" or phase == "Countdown") and not locked and not fixed()
end

local function sendTo(player: Player)
	local counts, leaders = Rules.tally(offer, votes)
	Net.MapVotes:FireClient(player, {
		offer = offer,
		counts = counts,
		mine = votes[player],
		leading = if #leaders == 1 then leaders[1] else nil,
		locked = locked,
		fixed = if fixed() then ActiveMap.Map.Id else nil,
	})
end

local function publish(leaver: Player?)
	for _, player in Players:GetPlayers() do
		if player ~= leaver then
			sendTo(player)
		end
	end
end

local function newLobby()
	table.clear(votes)
	locked = nil
	roll = math.random()
	offer = Rules.offer(ids, lastPlayed, Config.MapVote.Choices, function()
		return math.random()
	end)
end

local function onVote(player: Player, choice: unknown)
	local state = Roster.get(player)
	if not state or not open() or not Rules.isChoice(offer, choice) then
		return
	end
	if votes[player] == choice or not Roster.tryUse(state, "voteMap", COOLDOWN) then
		return
	end
	votes[player] = choice :: string
	publish(nil)
end

local function lock()
	local id = Rules.decide(ids, offer, votes, lastPlayed, roll) or ActiveMap.Map.Id
	local before = os.clock()
	if id ~= ActiveMap.Map.Id then
		if not Round.setMap(id) then
			return
		end
		print(string.format("Map swapped to %s in %.1f ms", id, (os.clock() - before) * 1000))
	end
	locked = id
	Net.Notice:FireAllClients(`Next map: {names[id]}`, "FBBF24")
	publish(nil)
end

local function step()
	local left = Round.countdown()
	if not left then
		-- The countdown was called off, so voting opens again. The map stays until the next lock.
		if locked and Round.phase() == "Waiting" then
			locked = nil
			publish(nil)
		end
		return
	end
	local settings = Config.MapVote
	local window = if RunService:IsStudio() then settings.LockSecondsInStudio else settings.LockSeconds
	if not locked and left <= window and not fixed() then
		lock()
	end
end

return {
	start = function()
		newLobby()
		Net.VoteMap.OnServerEvent:Connect(onVote)
		Net.Ready.OnServerEvent:Connect(function(player)
			local state = Roster.get(player)
			if state and Roster.tryUse(state, "mapVoteReady", 1) then
				sendTo(player)
			end
		end)
		Signals.Step.on(step)
		Signals.MatchStarted.on(function()
			lastPlayed = ActiveMap.Map.Id
			newLobby()
			publish(nil)
		end)
		Signals.WorldReset.on(function()
			publish(nil)
		end)
		Signals.PlayerRemoving.on(function(player: Player)
			votes[player] = nil
			publish(player)
		end)
	end,
}

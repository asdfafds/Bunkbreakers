--!strict
-- The Bed Alarm team upgrade: warns living teammates when an enemy comes onto their island.
-- It keeps working after the bed is gone, since that is when the team is on its last lives;
-- the side is still measured from where the bed stood.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Island = require(Shared.Rules.Island)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Net = require(Shared.Net)
local Ghosts = require(script.Parent.Parent.Ghosts)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)
local Targets = require(script.Parent.Parent.Targets)

local INTERVAL = 0.2 -- seconds between checks

type Watch = {
	team: string,
	island: Island.Island,
	alerted: { [number]: boolean }, -- enemies on the island who have already set it off this visit
	alertedAt: { [number]: number },
}

local watches: { Watch } = {}
local elapsed = 0

local function check(watch: Watch, targets: { Targets.Target })
	local now = os.clock()
	local alerted: { [number]: boolean } = {}
	local count = 0
	local entered: Vector3? = nil
	for _, target in targets do
		if target.team == watch.team or (target.player and Ghosts.get(target.player)) then
			continue
		end
		local position = target.root.Position
		if not Island.contains(watch.island, Grid.toCellSpace(position)) then
			continue
		end
		count += 1
		-- Someone who comes back within the cooldown still sets it off if they are there when it ends.
		local last = watch.alertedAt[target.id]
		if watch.alerted[target.id] then
			alerted[target.id] = true
		elseif not last or now - last >= Config.Alarm.Cooldown then
			alerted[target.id] = true
			watch.alertedAt[target.id] = now
			entered = entered or position
		end
	end
	watch.alerted = alerted

	if not entered then
		return
	end
	local alarm = {
		side = Island.side(watch.island, Grid.toCellSpace(entered)),
		position = entered,
		several = count > 1,
	}
	for _, player in Players:GetPlayers() do
		if Round.activeTeam(player) == watch.team then
			Net.Alarm:FireClient(player, alarm)
		end
	end
end

local function step(dt: number)
	elapsed += dt
	if elapsed < INTERVAL or Round.phase() ~= "Playing" then
		return
	end
	elapsed = 0
	local targets: { Targets.Target }? = nil
	for _, watch in watches do
		local upgrades = Round.upgradesOf(watch.team)
		if upgrades and upgrades.alarm > 0 then
			targets = targets or Targets.all()
			check(watch, targets :: { Targets.Target })
		end
	end
end

local function reset()
	for _, watch in watches do
		table.clear(watch.alerted)
		table.clear(watch.alertedAt)
	end
end

local function watchBases()
	table.clear(watches)
	for _, base in Map.Bases do
		table.insert(watches, {
			team = base.team,
			island = Island.new(Map.Boxes, base.bed, Map.Bounds, Config.Alarm.Margin, Config.Alarm.Headroom),
			alerted = {} :: { [number]: boolean },
			alertedAt = {} :: { [number]: number },
		})
	end
end

return {
	start = function()
		watchBases()
		ActiveMap.onChange(watchBases)
		Signals.Step.on(step)
		Signals.MatchStarted.on(reset)
		Signals.WorldReset.on(reset)
		Signals.PlayerRemoving.on(function(player: Player)
			for _, watch in watches do
				watch.alerted[player.UserId] = nil
				watch.alertedAt[player.UserId] = nil
			end
		end)
	end,
}

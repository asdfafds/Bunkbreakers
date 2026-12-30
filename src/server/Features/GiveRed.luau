--!strict
-- Teammates hand each other red diamonds, so a team can pool them for its best fighter.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Ghosts = require(script.Parent.Parent.Ghosts)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)

local OK_COLOR = "F87171"

-- A living, present team member: ghosts, the respawning, spectators and the dead all come back nil.
local function fighter(player: Player): (string?, Roster.State?, BasePart?)
	local team, state = Round.activeTeam(player), Roster.get(player)
	local _, root = Roster.body(player)
	if not (team and state and root) or Ghosts.get(player) then
		return nil, nil, nil
	end
	return team, state, root
end

local function onGive(player: Player, toUserId: unknown, count: unknown)
	-- "% 1 == 0" is false for fractions, NaN and infinity.
	if type(toUserId) ~= "number" or toUserId % 1 ~= 0 then
		return
	end
	if type(count) ~= "number" or count % 1 ~= 0 or count < 1 then
		return
	end
	local team, state, root = fighter(player)
	local other = Players:GetPlayerByUserId(toUserId)
	if not (team and state and root and other) or other == player then
		return
	end
	local otherTeam, otherState, otherRoot = fighter(other)
	if not (otherState and otherRoot) or otherTeam ~= team then
		return
	end
	-- Written so that a NaN position fails too.
	if not ((otherRoot.Position - root.Position).Magnitude <= Config.GiveRadius) then
		return
	end
	local held = state.inventory.resources
	if count > held.red or not Roster.tryUse(state, "giveRed", Config.GiveCooldown) then
		return
	end

	held.red -= count
	otherState.inventory.resources.red += count
	Roster.sendInventory(player)
	Roster.sendInventory(other)
	local what = `{count} Red Diamond{if count == 1 then "" else "s"}`
	Net.Notice:FireClient(player, `You gave {what} to {other.DisplayName}`, OK_COLOR)
	Net.Notice:FireClient(other, `{player.DisplayName} gave you {what}`, OK_COLOR)
end

return {
	start = function()
		Net.GiveRed.OnServerEvent:Connect(onGive)
	end,
}

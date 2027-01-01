--!strict
-- Shows the killer's finisher where they got a final kill. What they wear is read here, so no client can ask for one.
-- Everyone gets Net.Effect "Finisher" { position, item, killer }.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Cosmetics = require(Shared.Cosmetics)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Net = require(Shared.Net)
local Signals = require(script.Parent.Parent.Signals)

local Finisher = {}

function Finisher.start()
	Signals.PlayerDied.on(function(victim: Player, killerUserId: number?, final: boolean)
		if not final or not killerUserId or killerUserId == victim.UserId then
			return
		end
		local killer = Players:GetPlayerByUserId(killerUserId)
		local item = if killer then Cosmetics.worn(killer, "finisher") else nil
		-- The body is dead by now, so Roster.body would not give it.
		local character = victim.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if not item or not root then
			return
		end
		local position = root.Position
		-- Knocked into the void: show it back up at island height, or nobody would see it.
		if position.Y < Map.KillBelow * Config.CellSize + Config.CellSize then
			position = Vector3.new(position.X, Config.CellSize, position.Z)
		end
		Net.Effect:FireAllClients("Finisher", { position = position, item = item.Id, killer = killerUserId })
	end)
end

return Finisher

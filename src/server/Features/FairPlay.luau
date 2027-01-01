--!strict
-- Watches for aim bots and auto-clickers and writes down what it sees: a line in the server log and a number
-- on ServerStorage.FairPlay. It never kicks, bans or touches the match; a person decides what it means.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlockWorld = require(Shared.Rules.BlockWorld)
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Net = require(Shared.Net)
local Rules = require(Shared.Rules.FairPlay)
local Roster = require(script.Parent.Parent.Roster)
local Signals = require(script.Parent.Parent.Signals)
local Targets = require(script.Parent.Parent.Targets)

local CHECK_EVERY = 1
-- Lag, falls and teleports put an honest request this far beyond reach at the very most.
local FAR = 40

local trackers: { [Player]: Rules.Tracker } = {}
local aims: { [Player]: Vector3 } = {}
local record: Folder

local function tracker(player: Player): Rules.Tracker?
	local found = trackers[player]
	if not found and Roster.get(player) then
		found = Rules.new()
		trackers[player] = found
	end
	return found
end

-- Attribute names can't hold the minus sign of Studio's test players.
local function key(player: Player): string
	return "p" .. (tostring(player.UserId):gsub("-", "n"))
end

local function finite(value: unknown): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	local length: unknown = (value :: Vector3).Magnitude
	return type(length) == "number" and length < 1e6 -- false for NaN and infinity
end

local function strange(player: Player)
	local t = tracker(player)
	if t then
		Rules.refused(t, os.clock())
	end
end

local function onSwing(player: Player, aim: unknown, weapon: unknown)
	local t = tracker(player)
	if not t then
		return
	end
	Rules.attack(t, os.clock(), "swing", Config.Combat.SwingCooldown)
	if not finite(aim) or (weapon ~= "sword" and weapon ~= "hammer") then
		strange(player)
	end
end

local function onShoot(player: Player, bowId: unknown, aim: unknown)
	local bow = type(bowId) == "string" and (Config.Bows :: any)[bowId]
	local length = if finite(aim) then (aim :: Vector3).Magnitude else 0
	if not bow or not (length > 0.95 and length < 1.05) then
		strange(player)
		return
	end
	local t = tracker(player)
	if t then
		Rules.attack(t, os.clock(), bowId :: string, bow.Cooldown)
	end
end

local function onCell(player: Player, value: unknown)
	local cell = if typeof(value) == "Vector3"
		then { x = (value :: Vector3).X, y = (value :: Vector3).Y, z = (value :: Vector3).Z }
		else nil
	if not cell or not BlockWorld.isCell(cell) then
		strange(player)
		return
	end
	local _, root = Roster.body(player)
	if root and (Grid.toWorld(cell) - root.Position).Magnitude > Config.Build.Reach + FAR then
		strange(player)
	end
end

local function onHit(target: Targets.Target, attacker: Player?, _damage: number, source: string)
	if not attacker or (source ~= "sword" and source ~= "hammer") then
		return
	end
	local t, aim = tracker(attacker), aims[attacker]
	local _, root = Roster.body(attacker)
	if not (t and aim and root) then
		return
	end
	local offset = target.root.Position - root.Position
	Rules.hit(t, os.clock(), {
		target = target.id,
		distance = offset.Magnitude,
		toX = offset.X,
		toZ = offset.Z,
		aimX = aim.X,
		aimZ = aim.Z,
	})
end

local function check(player: Player, t: Rules.Tracker)
	local level, parts, newly = Rules.update(t, os.clock(), Config.Combat.Reach)
	local shown = math.floor(level * 10 + 0.5) / 10
	if record:GetAttribute(key(player)) ~= shown then
		record:SetAttribute(key(player), shown)
	end
	if newly then
		local signs = {}
		for name, points in parts do
			if points > 0 then
				table.insert(signs, `{name} {math.floor(points * 10 + 0.5) / 10}`)
			end
		end
		table.sort(signs)
		print(`[FairPlay] {player.Name} ({player.UserId}) scored {shown}: {table.concat(signs, ", ")}`)
	end
end

local sinceCheck = 0

return {
	start = function()
		record = Instance.new("Folder")
		record.Name = "FairPlay"
		record.Parent = ServerStorage -- clients never see this

		Net.Swing.OnServerEvent:Connect(onSwing)
		Net.Shoot.OnServerEvent:Connect(onShoot)
		Net.Place.OnServerEvent:Connect(onCell)
		Net.Break.OnServerEvent:Connect(onCell)
		for _, remote in { Net.Buy, Net.UseItem } do
			remote.OnServerEvent:Connect(function(player: Player, id: unknown)
				if type(id) ~= "string" then
					strange(player)
				end
			end)
		end

		Signals.Swung.on(function(player: Player, aim: Vector3)
			aims[player] = aim
		end)
		Signals.Hit.on(onHit)
		Signals.Step.on(function(dt: number)
			sinceCheck += dt
			if sinceCheck < CHECK_EVERY then
				return
			end
			sinceCheck = 0
			for player, t in trackers do
				check(player, t)
			end
		end)
		-- Positions from a finished match mean nothing in the next; the recorded level carries over.
		Signals.WorldReset.on(function()
			table.clear(aims)
			for _, t in trackers do
				table.clear(t.hits)
			end
		end)
		Signals.PlayerRemoving.on(function(player: Player)
			trackers[player] = nil
			aims[player] = nil
			record:SetAttribute(key(player), nil)
		end)
	end,
}

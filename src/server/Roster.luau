--!strict
-- Per-player server state: inventory, chosen kit, cooldowns, and safe access to the character.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Inventory = require(Shared.Rules.Inventory)
local Kits = require(Shared.Kits)
local Net = require(Shared.Net)
local Signals = require(script.Parent.Signals)

export type State = {
	inventory: Inventory.Inventory,
	kit: string,
	equipped: string, -- hotbar slot id, for show only
	cooldowns: { [string]: number },
	lastHitBy: number?,
	lastHitAt: number,
	protectedUntil: number,
}

local Roster = {}
local states: { [Player]: State } = {}

function Roster.add(player: Player)
	states[player] = {
		inventory = Inventory.new(),
		kit = Kits.Default,
		equipped = "sword",
		cooldowns = {},
		lastHitBy = nil,
		lastHitAt = 0,
		protectedUntil = 0,
	}
end

function Roster.remove(player: Player)
	states[player] = nil
end

function Roster.get(player: Player): State?
	return states[player]
end

function Roster.resetForMatch(player: Player)
	local state = states[player]
	if state then
		state.inventory = Inventory.new()
		state.cooldowns = {}
		state.equipped = "sword"
		state.lastHitBy = nil
	end
end

function Roster.sendInventory(player: Player)
	local state = states[player]
	if state then
		Net.Inventory:FireClient(player, state.inventory, state.kit)
		Signals.InventoryChanged.fire(player)
	end
end

-- True, and starts the cooldown, if the action is off cooldown.
function Roster.tryUse(state: State, action: string, cooldown: number): boolean
	local now = os.clock()
	if now < (state.cooldowns[action] or 0) then
		return false
	end
	state.cooldowns[action] = now + cooldown
	return true
end

-- Humanoid and root part, only while the player is alive in the world.
function Roster.body(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return humanoid, root
	end
	return nil, nil
end

return Roster

--!strict
-- Moments in a match that features can react to, so they don't need to edit Round or Actions.
-- Use Signals.X.on(fn) to listen. A listener that errors is reported and doesn't stop the others.
local function signal()
	local handlers: { (...any) -> () } = {}
	return {
		on = function(fn: (...any) -> ())
			table.insert(handlers, fn)
		end,
		fire = function(...: any)
			for _, fn in handlers do
				local ok, message = pcall(fn, ...)
				if not ok then
					warn(`Signal listener failed: {message}`)
				end
			end
		end,
	}
end

return {
	MatchStarted = signal(), -- (practice: boolean) after everyone has been sent to their base
	MatchEnded = signal(), -- (winner: string?)
	WorldReset = signal(), -- () back to the lobby; clean up anything you created
	PlayerSpawned = signal(), -- (player, team: string?) character is in place; team is nil in the lobby
	PlayerDied = signal(), -- (player, killerUserId: number?, final: boolean)
	PlayerRemoving = signal(), -- (player)
	Swung = signal(), -- (player, aim: Vector3 flat unit) a melee swing that passed its checks, before damage
	BedBroken = signal(), -- (team: string, byUserId: number?)
	Hit = signal(), -- (target: Targets.Target, attacker: Player?, damage: number, source: string)
	BlockPlaced = signal(), -- (cell, kind: string, team: string)
	BlockBroken = signal(), -- (cell, kind: string, team: string?)
	InventoryChanged = signal(), -- (player)
	ProfileLoaded = signal(), -- (player, data: Profile.Data)
	ProfileChanged = signal(), -- (player, data: Profile.Data)
	Step = signal(), -- (dt) every frame, in every phase
}

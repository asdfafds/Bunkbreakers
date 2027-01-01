# How the code fits together

## Rules of the house
- The server decides everything. A remote only carries what the player wants to do. Check type, NaN and infinity,
  range, ownership and cooldown (`Roster.tryUse`) before acting on it.
- Add new files rather than editing shared ones. Drop a module in `src/server/Features` or `src/client/Features`
  that returns `{ start = function() end }` and it runs by itself.
- Numbers live in `src/shared/Config.luau`. Game logic that needs no Roblox objects lives in `src/shared/Rules`.
- `workspace.AuthorityMode` is Server and signals are Deferred. Keep parts the server places anchored.
- All art, names and sounds must be original or built into Roblox (`rbxasset://`). No asset ids from other games.

## Server
| Module | Use it for |
|---|---|
| `Signals` | `Signals.MatchStarted.on(fn)` and friends: match start and end, reset, spawn, death, bed, hit, blocks, step |
| `Targets` | Everyone who can be hit: `all()`, `find(id)`, `ofPlayer(player)`, `addBot`, `removeBot` |
| `Damage` | `Damage.apply{ target, base, source, attacker, team, knockback }`. The only way to hurt anyone |
| `Round` | `activeTeam` (nil unless alive in a match), `phase`, `time`, `isPractice`, `bedUp`, `livingCount`, `mode`, `outHandler` |
| `Roster` | Per-player state: `get(player).inventory`, `equipped`, `tryUse`, `body`, `sendInventory` |
| `World` | Blocks: `place`, `hit` (needs line of sight), `damage`, `blast`, `at`, `Folders` for raycasts |
| `Profiles` | Saved progress: `get(player)` (nil until loaded), `update(player, fn)`. Never keep or edit the table yourself |
| `Ghosts` | Who is a ghost |

After changing an inventory call `Roster.sendInventory(player)`. Clean up everything you create on `Signals.WorldReset`.

## Maps
Each map is a file in `src/shared/Maps`, listed in `Catalog.luau`. `Maps/Active` is the map in play. The fields of `Active.Map` change when the
map does, so read `Active.Map.X` when you need it instead of saving a copy, or listen with `Active.onChange(fn)`. The server changes
maps with `Round.setMap(id)`, only in the lobby. Clients follow the `Map` attribute on workspace.

## Client
| Module | Use it for |
|---|---|
| `Controls` | `register(slotId, { cooldown, use })` makes a hotbar item do something; `aimFrom(origin, screen)` aims |
| `State` | What the server last said: `inventory`, `match`, `me()`, `myTeam()`, `selected`, `slots()` |
| `Effects` | `on(name, fn)` shows what the server sends with `Net.Effect:FireAllClients(name, data)` |
| `Interface` | `screen` to add panels to, plus `make`, `text`, `button`, `notice` |

## Tests
`lune run tests/all` runs everything. Give each feature a file in `tests/specs`; copy `foundation.luau` for the shape.
`tests/harness.luau` is the stand-in for Roblox. It has no physics, interface or network, so check those in Studio.

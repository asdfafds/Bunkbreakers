# Prototype design

Defaults the owner accepted on 2026-12-30. All can change.

- **Goal:** a public launch, starting from this prototype. Launch to 16+ first, then apply for under-16s.
- **Hook:** fair, cheat-resistant matches with kits that really play differently.
- **Match:** 4 teams of 2, 10 to 15 minutes. Beds collapse at 10:00; the match ends at 15:00.
- **Kits:** 3 now, 8 to 12 at launch. Every kit can be earned by playing. No paid random items.
- **Maps:** 1 now, 3 to 4 at launch, each with its own feature.
- **Ranked:** later, without kits.

## How the code is split
- `src/shared/Rules`: game rules in plain Luau, tested outside Roblox.
- `src/shared/Config.luau`, `Kits.luau`, `Maps/`: the numbers, kits and layouts to tune.
- `src/server`: checks every request and applies the rules to the world.
- `src/client`: input and interface. It only sends intent, never results.

Movement uses Server Authority. Swings, building and buying use RemoteEvents that the server validates.

## Adding content
- **Kit:** add an entry to `Kits.luau` and a function with the same id to `src/server/Abilities.luau`.
- **Map:** copy `Maps/Updraft.luau`. The server currently always loads Updraft; map voting is still to come.

## Not built yet
Saves and kit unlocks (ProfileStore), cosmetics, bows, swing animations, sounds, art, visible armor,
separate lobby and match servers, map voting, ranked. Blink can replace the RemoteEvents if
network traffic becomes a problem.

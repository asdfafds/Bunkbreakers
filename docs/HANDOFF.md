# Handoff

Last updated 2026-12-29, 9:50 PM. This is an early version, written while 21 agents were still working.

## On `main`, tests passing
- The original prototype: match loop, beds, respawns, block building, wind vents, three kits.
- The new price list: silver, diamonds and red diamonds; five swords, five armors, five blocks, tools, three bows and special items.
- The red diamond generator: one every 40 seconds, 3 seconds quicker every 2 minutes.
- Team sizes from solos to quints in the rules, and tools mattering when you break blocks.
- Hooks for features (`docs/ARCHITECTURE.md`) and `lune run tests/all`.

Checked in real Studio, on the first prototype only: Server Authority is on, a solo match starts, a vent throws you above the
tower, blocks can be placed, Bulwark's wall works, no errors in Output.

## Being built, NOT on `main` yet
Each is a local branch `agent/<name>`. `backup/<name>` holds a copy that includes uncommitted files. None is pushed to GitHub.

| Branch | Feature |
|---|---|
| 01-shop, 02-hud, 13-modes | Shop screen, hotbar and display, team size voting |
| 03-melee, 04-bows, 05-explosives, 06-consumables | Held weapons and swings, bows, TNT and fireball, apple/potion/pearl |
| 07-breaking, 08-red-diamonds, 16-armor | Building feel, gifting red diamonds, visible armor |
| 09-ghost-life, 10-ghost-powers, 11-soul-orbs | Ghosts |
| 12-bed-alarm, 14-pvp-bots, 15-practice | Bed alarm, practice bots, practice menu |
| 17-sound-fx, 20-map, 21-beds | Sounds and effects, map look, detailed beds and bed colours |
| 18-security, 19-multiplayer | Cheat testing, two-player tests |

## Left to do
1. Merge each branch that passes `lune run tests/all`, Selene and the type check. Run all three again after each merge.
2. Playtest everything together in Studio.
3. Prove sword hits between two real players.
4. Turn on live sync: `rojo serve`, then Connect in the Rojo plugin (already installed).

## Not started
Saves and kit unlocks (ProfileStore), cosmetics, separate lobby and match servers, ranked, more maps and kits, final name.

## Choices the owner may want to change
- Bed alarm: a team upgrade for 2 diamonds. Soul orbs give silver.
- Bare hands slowly break Clay, Lumber and Brick. Steel needs a pickaxe, Bedrock a diamond pickaxe.
- Time between shots: Bow 0.9 s, Crossbow 1.25 s, Red Diamond Bow 1.2 s.
- Teammates share one bed, so the most-picked colour wins.

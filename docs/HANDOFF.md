# Handoff

Last updated 2026-12-29, 10:30 PM. All 21 agent branches are merged into `main`. All 27 test files, the style check, the type
check and the build pass.

## Seen working in real Studio
- Two real players: sword hits, 8 hits to kill, kill credit, silver taken, respawn, bed break, final kill, winner, reset.
- Knockback: about 3 studs per hit from a bot (it was about 1 before the fix). Not yet rechecked between two players.
- The shop opens and lists items. Team size voting. The bed colour picker.
- Practice bots fight, take damage and respawn. Red diamonds spin and can be picked up. All four vents reach the tower if you steer.
- Looks: beds, stalls, tower, islands, five swords, three bows, armor on the player.
- The merged game starts and runs a match with no errors in Output.

## Only tested outside Studio so far
Play these first; feel and controls are unproven.
- Shooting the bows, TNT, fireball, Healing Apple, Speed Potion, Teleport Pearl
- Ghosts: flying, ping, spook, soul orbs
- Bed alarm banner and sound; every other sound and effect
- Bridging and towering by hand, the break bar, buying by click
- Bed damage and breaking effects, giving red diamonds to a teammate
- Practice bridging and bed courses; Gust and Mender
- Phone and gamepad, frame rate, a second match in a row, a player leaving mid-match

## Known problems
1. Red Diamond armor can't be earned: it costs 35, and one match makes only 31 in total. Suggested price: 20. Waiting for the owner.
2. A cheater could swing the hammer or sword while holding something else (`Actions.onSwing`).
3. Blocks can be placed through walls. Automatic aim isn't detected.
4. A sword swing animation didn't show in a scripted test. Check it by hand.
5. On a narrow window, Roblox's player list covers part of the practice panel, and chat can touch the team boxes.
6. In quints, 5 players split 2-1-1-1 instead of 3-2.
7. The Hammer never beats the cheaper Silver Sword.
8. With 5 on a team, some players can start on the same spot.

## Next
1. Play the "only tested outside Studio" list and fix what feels wrong.
2. Decide the Red Diamond armor price (or make red diamonds faster).
3. Then saves and kit unlocks (ProfileStore), separate lobby and match servers, cosmetics, ranked, more maps and kits, final name.

## Good to know
- Live sync: run `rojo serve` here, open the place in Studio, then press Connect in the Rojo plugin.
- Two-player test: `docs/TWO_PLAYER_TEST.md`. How features plug in: `docs/ARCHITECTURE.md`.
- Studio shows a black 3D view in screenshots while its window is minimised or covered.
- `agent-work/` is on the owner's PC only (git ignores it). It holds one working copy per agent, such as `agent-work/21-beds`. All
  of that work is merged, so start new work from `main`. Put new worktrees there too:
  `git worktree add agent-work/<name> -b agent/<name> main`.
- `agent-work/tools/` has the rules given to agents (`BRIEF.md`), all checks in one script (`bash agent-work/tools/checks.sh`), a
  merge-and-check script, and the Studio test runner (`node agent-work/tools/studio.js <scenario.json> <out.txt>`, with Studio
  open). Old scenarios and pictures are in `agent-work/tools/agents/`; those were written with older paths.
- `backup/<name>` branches on the owner's PC are early copies of agent work. Everything in them was later finished and merged.

## Choices the owner may want to change
- Bed alarm: a team upgrade for 2 diamonds. Soul orbs give silver.
- Bare hands slowly break Clay, Lumber and Brick. Steel needs a pickaxe, Bedrock a diamond pickaxe.
- Time between shots: Bow 0.9 s, Crossbow 1.25 s, Red Diamond Bow 1.2 s.
- Teammates share one bed, so the most-picked colour wins.
- Practice ends 10 seconds after a second player joins.

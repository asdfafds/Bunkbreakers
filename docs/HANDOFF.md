# Handoff

Last updated 2027-01-01, second wave. The work listed under "New" is merged into `main`, and every merge passed all checks.
The game's final name is **Bunkbreakers**; the files, folder and repository still have to be renamed (see Next).

## New in this wave
- Saved progress: stars, kits, last kit and stats. Only one server can write a save at a time, and a save that is damaged or fails
  to load is never overwritten. Studio keeps progress in memory only. Works once the place is published; see `docs/SETUP.md`.
- Stars for finishing real matches (about 26 for a typical one), a scrolling kit picker with prices, and a summary card.
- Five kits to unlock: Lookout 100, Bramble 160, Trestle 220, Stalwart 280, Quartermaster 340.
- Separate lobby and match servers, switched off (`Config.Servers.Enabled`). How to switch them on: `docs/SERVERS.md`.
- Hammer does 50% extra against diamond armors. All bows share one reload. Practice bots swing their swords.
- Short bursts of late requests are accepted, refused blocks cost the server less, and a team whose last player leaves is out.
- Gamepad control of menus and shop tabs. What to try on real devices: `docs/DEVICE_CHECK.md`.
- Readable text on bright skies, sea to the horizon at Sunken Lagoon, lobby hidden during matches, Red Diamond Armor costs 20.

## Seen working in real Studio
- Everything in the first wave: nine maps, voting, bridging, buying, explosives, potions, ghosts with one player, all three bows.
- Unlocking and choosing a kit by mouse, the summary card, and a profile loading (with Studio's memory store).
- Rampart, Mend, Signal Flare, Thorn Patch, Catwalk, Brace and Pennant, using the ability key.
- Five bridges held at about 225 and 370 ms of lag.
- The queue panel, with a pretend matchmaking service.

## Only tested outside Studio so far
- Real data stores, teleporting and matchmaking. These need a published place.
- Star payouts with two real players, and the last kit coming back after rejoining.
- Players leaving mid-match, and ghosts as seen by a second player. The multi-client run started only 2 of 4 clients.
- A real gamepad (moving, aiming, menus) and real touch. Gust's distance. New kit sounds.
- All of this wave's work together in one Studio playtest.

## Known problems
1. Your own sword swing does not show: `Swing.play` is never called on a tool click. Cause unknown.
2. Melee knockback is weak (about 4 studs). The attempt in branch `agent/63-combat`, last commit, is broken; do not merge it.
3. Someone who stands still all match still earns the 12 stars for finishing.
4. Arrows, TNT and bots cannot damage Quartermaster's pennant.
5. Subtle aim bots are not noticed.
6. While separate servers are on, lobby servers have no practice. They need a server size of at least 20.

## Next
1. Play the merged game in Studio, then rebuild the place file.
2. Rename to Bunkbreakers: project file, README, SETUP, screen names, place file, then the GitHub repository and the folder.
3. Fix the sword swing and the knockback.
4. Cosmetics, earned with stars and never sold, and ranked (rating is already in the profile; no kits in ranked).
5. Owner: try a phone, a gamepad and a match with friends; then publish privately to test saves and match servers.

## Good to know
- To start on a map in Studio, give Workspace a text attribute `StudioMap` with its id (Updraft, Skyline, Orbit, Frostpeak,
  Emberforge, Lagoon, Canopy, Sweetspire, Dunes), then press Play. Skyline is Neon City and Orbit is Star Station.
- A new map is one file in `src/shared/Maps` plus a line in `Catalog.luau`. `lune run tests/specs/map <Id>` checks it, and
  `agent-work/tools/MAPS.md` has the rules.
- Live sync: run `rojo serve` here, open the place in Studio, then press Connect in the Rojo plugin.
- Two-player test: `docs/TWO_PLAYER_TEST.md`. How features plug in: `docs/ARCHITECTURE.md`.
- Studio shows a black 3D view in screenshots while its window is minimised or covered.
- `agent-work/` is on the owner's PC only (git ignores it). It holds one working copy per agent, such as `agent-work/31-skyline`. All
  of that work is merged, so start new work from `main`. Put new worktrees there too:
  `git worktree add agent-work/<name> -b agent/<name> main`.
- `agent-work/tools/` has the rules given to agents (`BRIEF.md`), all checks in one script (`bash agent-work/tools/checks.sh`), a
  merge, check and push script (`ship.sh`), and the Studio test runner (`node agent-work/tools/studio.js <scenario.json> <out.txt>`, with Studio
  open). Old scenarios and pictures are in `agent-work/tools/agents/`; those were written with older paths.
- `backup/<name>` branches on the owner's PC are early copies of agent work. Everything in them was later finished and merged.

## Choices the owner may want to change
- Bed alarm: a team upgrade for 2 diamonds. Soul orbs give silver.
- Bare hands slowly break Clay, Lumber and Brick. Steel needs a pickaxe, Bedrock a diamond pickaxe.
- Time between shots: Bow 0.9 s, Crossbow 1.25 s, Red Diamond Bow 1.2 s.
- Teammates share one bed, so the most-picked colour wins.
- Practice ends 10 seconds after a second player joins.

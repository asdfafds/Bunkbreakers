# Handoff

Last updated 2027-01-01. All work from the 22 agents is merged into `main`. All 38 test files, the style check, the type check
and the build pass.

## New since 2026-12-29
- Nine maps: Updraft, Neon City, Star Station, Frostpeak, Emberforge, Sunken Lagoon, Canopy Temple, Sweetspire, Buried Dunes.
  Players vote in the lobby, and the server swaps the map there in about 0.1 s.
- Light, sky and drifting particles for each map. Bots, practice, ghosts and orbs work on any map.
- Fairer teams (5 players in quints play 3 against 2) and a separate, safe spawn spot for each teammate.
- Only the weapon or bow in hand can hit. Blocks no longer go through walls. A quiet watcher scores suspicious play and never
  punishes anyone (`ServerStorage.FairPlay`).
- A layout that fits phones, with one on-screen button to hit, place, break, shoot or use.
- TNT and fireball jumps carry you properly (16 studs, was 4).

## Seen working in real Studio
- Two real players (2026-12-29): hits, kills, credit, silver, respawn, bed break, final kill, winner, reset.
- All nine maps: solid ground at spawn, a bot that finds and fights you, 40 to 63 frames a second, no errors.
- Voting and swapping maps before a match, and three practice matches in a row with nothing left over.
- Bridging about 13 blocks forwards and backwards, towering, breaking blocks and a bed, with real keys and clicks.
- Buying from all six shop tabs by click, and refusals. Giving red diamonds, with three test players.
- TNT, fireball, apple, speed potion and pearl. Bed alarm, bed hit and break effects, the Sound button.
- Ghost flight, ping, spook and soul orbs, with one real player.
- All three bows: hits, damage, arrows used up, walls stop arrows, and only the bow in hand shoots.

## Only tested outside Studio so far
- Real touch on a phone and a real gamepad. Screen sizes were checked in Studio's simulator.
- Ghosts as seen by a second real player; knockback between two real players.
- Practice bridging run from start to finish. Bots on the new maps beyond a short fight.
- Gust and Mender. Players leaving mid-match (covered by a stress test, not by real players).

## Known problems
1. Red Diamond armor can't be earned: it costs 35, and one match makes only 31 in total. Suggested price: 20. Waiting for the owner.
2. Bridging at 150 ms of lag: one of two test bridges fell. A fix is in, but has not been retried in Studio.
3. Requests that arrive bunched together on a bad connection can be dropped by cooldowns (placing, breaking, shooting).
4. Each bow has its own cooldown, so switching between bows shoots faster.
5. Refusing a through-wall block costs the server up to about 10 ms; someone spamming it could slow the server a little.
6. Subtle aim bots are not noticed.
7. The Hammer never beats the cheaper Silver Sword.
8. Melee knockback may be damped the way blasts were (`Damage.luau`); compare by feel.

## Next
1. Play each map with friends, and say which routes or spots feel wrong.
2. Decide the Red Diamond armor price (or make red diamonds faster).
3. Try a real phone, a gamepad and a laggy connection.
4. Then saves and kit unlocks (ProfileStore), separate lobby and match servers, cosmetics, ranked, more kits, final name.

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

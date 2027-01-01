# Handoff

Last updated 2027-01-01, third wave. Everything listed here is merged into `main`, and every merge passed all checks.

**Published privately on Roblox on 2027-01-01** from `d468c41`, for the owner and invited testers only. Not yet played there.
To update it, run `rojo build default.project.json -o Bunkbreakers.rbxl`, open that file, then use **File > Publish As** and overwrite
Bunkbreakers.

## New in this wave
- **Your own sword swing shows.** Under Server Authority a joint only moves when it is posed inside `RunService:BindToSimulation`.
- **Knockback:** a sword hit moves a bot about 7 studs and a player about 5 (`src/server/Carry.luau`, `Config.Combat`).
- **Cosmetics, bought with stars, never sold:** weapon looks, trails, final-kill effects, victory celebrations and titles, 30 in
  all, in the lobby's Wardrobe. The lists are in `src/shared/CosmeticItems`.
- **Ranked:** no kits, equal teams, a rating that moves after each match, seven ranks, and boards for top rating and most wins.
  Only reachable with match servers on. In Studio, set the Workspace attribute `StudioRanked` to true to play by its rules.
- No finish stars for standing still. Arrows, explosions and bots can destroy a pennant; explosions clear thorns.
- The cheat watcher notices four subtle signs of aim bots. It only keeps a record and never punishes.
- A practice corner (dummies and a bridging strip) on lobby servers.
- A security review of every request a player's game can send, and a test of the whole journey from joining to rejoining.

## Seen working in real Studio
- Everything in the first two waves, and all nine maps again: solid spawn, no errors, a bot that fights, no overlap.
- The swing in first and third person, knockback, ranked rules, the rank card, the wardrobe screen, both boards, every kind of cosmetic.
- Gust carries you about 20 studs. Brace, the pennant, thorns cleared by a swing, and the lobby practice corner.

## Only tested outside Studio so far
- Real data stores (saves and boards), teleporting and matchmaking. Try these in the published game.
- A rating change, star payout or final-kill effect from a real match between two players.
- Another real player's swing, trail and title. Players leaving mid-match, and ghosts as seen by a second player.
- A real gamepad and real touch. A complete timed bridging run.

## Known problems
1. Every player's game is sent some enemy positions (where hits land, ghosts, a few kit effects). A modified game could read them.
2. A dead or ghost player in a match can still join the queue for another.
3. The lobby menus cover the lower half of the boards when you face them.
4. The cheat watcher's limits come from simulated players. Check them against real ones before acting on its records.
5. Separate lobby servers need a server size of at least 20.

## Next
1. Rename the folder to `Bunkbreakers` once nothing has it open, then run `git worktree repair agent-work/*` in it.
2. Owner: try a phone, a gamepad and a match with friends; in the published game, which also tests saves and the boards.
3. Send hit and ghost positions only to players who should see them.
4. When setting up Roblox's erasure requests, include the `TopRating` and `TopWins` stores (key: the user id).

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
- Teammates share one bed, so the most-picked color wins.
- Practice ends 10 seconds after a second player joins.

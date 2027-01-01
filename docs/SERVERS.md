# Separate match servers

Right now every server does everything: players wait above the map, vote, play, and come back. With this switched on,
the game works like most big Roblox games:

- The server you join is a **lobby**. You press **Casual** or **Ranked** and wait in a queue.
- When enough people are queued, across all lobbies, they are moved together to a fresh **match server**.
- The match is played there once, then everyone is sent back to a lobby.

It is **off** until you turn it on. While it is off, nothing about the game changes.

## Turning it on

1. In Studio, publish the game: **File > Publish to Roblox**.
2. Open **Game Settings > Places** (or the Creator Hub page for your place) and set **Server size** to at least 20.
   A full Quints match needs 20 seats. A smaller server can't hold a full match.
3. Open `src/shared/Config.luau`, find `Servers`, and change `Enabled = false` to `Enabled = true`.
4. Get the change into Studio (Rojo) and publish again.
5. In the Creator Hub, restart the game's servers, so no server is left running the old version.

To turn it off again, set `Enabled = false`, publish and restart the servers.

There is only one place to publish. A server knows which job it has: a normal public server is a lobby, a "reserved"
server (one that only the game can send people to) is a match server, and a player's private server plays its own
matches as before.

## Testing it

Studio cannot move players between servers, so this must be tested in the real, published game. You need **two
accounts or a friend**: one person can never start a match alone.

1. Both join the game. You should see the **Find a match** panel in the lobby.
2. Both press **Casual**. The panel counts the seconds.
3. After about 45 seconds (it waits that long hoping for a full match) it says **Match found**, and you both move.
4. In the new server there is a short countdown, then the match, on different teams.
5. When the match ends you are both sent back to a lobby.

Also try: pressing **Leave** while queued; queuing as a Roblox party (you should be on the same team, so you need a
third person to play against); and closing the game during a countdown (the other player should be sent back).

To be sure the two lobbies can be different servers, join your friend only after checking you are not in the same
server, or have more players than one server holds. It works the same either way.

If something goes wrong, open the in-game console with **F9** (as the game's owner) and look at the **Server** tab for
lines starting with `Matchmaking` or `Match server`.

To see the button in Studio (it can't really queue there): before pressing Play, select **Workspace** and add a text
attribute named `StudioServers` with the value `fake`. Remove it afterwards.

## What to expect

- Your **mode vote** and **map vote** in the lobby are now your preference. The match uses the most popular among the
  people in it, or a random map.
- A match is full at 4 teams. After 45 seconds it starts with as few as 2 players, as long as teams differ by at most one.
- **Ranked** first matches players within 100 rating points, and allows 8 more for every second of waiting.
- A **ranked match** has no kits (no ability, and your saved kit choice is untouched), the planned mode and map
  (votes don't change them), no practice and no bots. The queue only forms ranked matches with equal teams.
- If someone never arrives, ranked is treated like casual: after the 60 seconds the match starts with whoever came,
  if there are two sides, even if that leaves the teams uneven. With one side, everyone goes back to the lobby.
- To try ranked rules in Studio, add the attribute `StudioRanked` (true/false type, ticked) to Workspace.
- A party queues together (up to 5) and stays on one team. Anyone in it can press Leave to take the party out.
- A match server waits 60 seconds for its players, then starts with whoever came, if there are two sides.
- While you wait, the lobby has three training dummies (Cloth, Silver and Diamond armor, showing Wood Sword
  damage) and a short bridging strip whose blocks vanish after 4 seconds. Click, tap or press R2.
  Nothing there hurts anyone, pays stars or goes with you into a match.
- Lobbies don't run matches or practice while matchmaking is working. If Roblox's matchmaking storage is down, they
  say so and go back to playing their own matches until it returns.

The numbers are in `Config.Servers`.

## For developers

- `src/server/ServerServices.luau` is the only code that uses MemoryStore and teleporting. `fake()` replaces it.
- `src/shared/Rules/Queue.luau` decides who plays with whom.
- `src/server/Matchmaking` holds the lobby side, the match server side and teleport retries.
- What a match server plays (players, mode, map, kind) is written to MemoryStore by the lobby under the reserved
  server's id. Nothing a player's device says is trusted.
- Tickets share one sorted map, which Roblox limits to roughly 30,000 requests a minute: several hundred players
  queued at once. A much bigger game would need to split the queue.

# Private servers

A private server is a player's own copy of the game for the friends they choose. Everyone in it plays together: votes, matches and
stars work as usual. Roblox only offers them on a **public** game. Once the game is public:

1. On the Creator Dashboard, open the game, then **Audience > Advanced Settings**.
2. Turn on **Allow private servers**, leave **Requires Robux** off so that they are free, and press **Save Changes**.
3. In `src/shared/Config.luau`, find `PrivateServers`, change `Button = false` to `Button = true`, and publish again. This adds a
   **Private server** button to the lobby.

Until then, invite friends as testers instead (**File > Invite early testers** in Studio, up to 10).

The pictures for the game's page on Roblox are `art/cover.png` (the thumbnail) and `art/icon.png`.

# Setup and playtesting (Windows)

## Play it right now
1. Build or download `Bunkbreakers.rbxl` and open it in Roblox Studio.
2. Check that `Workspace.AuthorityMode` is `Server` in the Properties window.
3. Press **Play**. A practice match starts after about 5 seconds, even when you're alone.
4. To test real fights, use Studio's multi-client test with 2 or more players.
   To start on another map, select Workspace, add a text attribute named `StudioMap` and set it to `Skyline` (Neon City), `Orbit`
   (Star Station), `Frostpeak`, `Emberforge`, `Lagoon`, `Canopy`, `Sweetspire`, `Dunes` or `Updraft`. Then press Play.

## Controls
| Action | PC | Gamepad | Phone |
|---|---|---|---|
| Hit, break or place | Hold left click | R2 | Tap the spot |
| Switch item | 1 to 9 or mouse wheel | L1 / R1 | Tap the hotbar |
| Kit ability | Q | L2 | Tap the purple button |
| Shop | Walk up and press E | Use the prompt | Tap the prompt |
| Give a red diamond to a nearby teammate (all) | G (Shift+G) | D-pad left (right) | Buttons |
| Menus (lobby, practice, bed colour) | Mouse | Y to enter, A to choose, Y or B to leave | Tap |
| Shop: change tab, close | Mouse | L1 / R1, Y or B | Tap |
| Ghost: ping / spook | F / G | X / Y | Buttons |
| Mute | M | Button | Button |

Aim at open air with a block selected to extend a bridge from your feet.

## Let Claude work in Studio
This must run on the PC where Studio is open. A cloud session can't reach Studio.
1. Clone this repo and install [Rokit](https://github.com/rojo-rbx/rokit), then run `rokit install`.
2. In Studio: Assistant > ... > Manage MCP Servers > turn on **Enable Studio as MCP server**.
3. Use Quick connect for Claude Code there, or run this in a terminal in the repo folder:

   ```
   claude mcp add --transport stdio Roblox_Studio -- "cmd.exe" "/c" "cd /d %LOCALAPPDATA%\Roblox && .\mcp.bat"
   ```
4. Start `claude` in the repo folder. Studio shows a green indicator once it's connected.
5. Run `rojo plugin install`, restart Studio, run `rojo serve`, and press Connect in the Rojo plugin, so code changes sync live.

## Checks
```
lune run tests/all       # everything below, plus one test file per feature
lune run tests/run       # game rules and map layout
lune run tests/server    # full matches on the real server scripts, in a stand-in for Roblox
rojo build -o Bunkbreakers.rbxl
```
The second test doesn't cover physics, prediction, the interface or real networking. Those need Studio.

## Saving progress
Progress is saved only in the published game. Publish the place to Roblox (File > Publish to Roblox); that is all that's needed.
Leave **Enable Studio Access to API Services** off: Studio keeps progress in memory and never touches players' real saves.

# Pick up here

Saved 2027-01-01. The fixes, cosmetics and ranked are finished and on `main`. Nothing is half-done.
What works, what is untested and the known problems are in [docs/HANDOFF.md](docs/HANDOFF.md).

To continue, open Claude Code in this folder and say: **"Read PICK_UP_HERE.md and continue."**

## What is left
1. Rename this folder (below).
2. Owner: play a match with friends, and try a phone and a gamepad (`docs/DEVICE_CHECK.md`).
3. The game is published privately. Test saves, the boards, match servers and ranked there (`docs/SETUP.md`, `docs/SERVERS.md`).
4. Stop sending enemy positions to players who shouldn't have them (known problem 1 in the handoff).

## On the owner's PC
- Open `Bunkbreakers.rbxl` in Studio. `BedWarsPlus.rbxl` is the old file and can be deleted.
- All checks: `bash agent-work/tools/checks.sh`. Merge, check and push a branch: `bash agent-work/tools/ship.sh <name>`.
- `agent-work/tools/studio.js` needs a Studio window that is not minimised to take pictures of the 3D world.

## Renaming the folder (last)
The game files and the GitHub repository are already called Bunkbreakers. The folder is still `bedwars-plus`, because Claude and
Studio were using it. Close Studio, Claude and any terminals in the folder, then run in a new PowerShell window:

```powershell
Rename-Item C:\Users\nikki\bedwars-plus Bunkbreakers
```

Afterwards Claude has to run `git worktree repair` on the folders in `agent-work`, and correct the old path in the scripts in
`agent-work/tools`.

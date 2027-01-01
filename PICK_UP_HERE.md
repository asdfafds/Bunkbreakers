# Pick up here

Saved 2027-01-01. Everything finished is on `main` and passes all 49 test files. No game code is half-done.
The full list of what works, what is untested and the known problems is in [docs/HANDOFF.md](docs/HANDOFF.md).

To continue, open Claude Code in this folder and say: **"Read PICK_UP_HERE.md and continue."**

## Agreed order
1. Fix your own sword swing, which does not show. **Started: investigated, nothing changed yet.**
2. Fix the weak knockback (a sword hit moves someone about 4 studs). Not started.
3. Check both in Studio, run all checks, merge, push.
4. Build cosmetics (earned with stars, never sold) and ranked (no kits; the rating is already in the saved profile).
5. Playtest it all together, update `docs/HANDOFF.md`, push.
6. Last of all, rename this folder (see below).

## Sword swing: what is known
- The path is: click, `Controls.use`, the slot's handler in `Controls.handlers`, then `Swing.play`.
  `wrap` in `src/client/Features/Swing.luau` adds the `Swing.play` step. Reading the code showed no obvious break.
- In the last Studio test the arm did not move and no swing sound played on a click, so the swing probably never starts.
  Not confirmed: whether those test clicks reached the game at all.
- Scripts run through the Studio tool get their own copies of modules. Calling or patching `Swing` from one proves nothing
  about the running game. Watch the character instead (shoulder attachment, swing sound), or add temporary code to a build.
- The test character's shoulder is an `AnimationConstraint`, not a `Motor6D`.
- **Next step:** in one Studio run, log a real click at each stage: `InputBegan` and its `handled` value, `State.canAct()`, the
  handler, `Swing.play`. The first stage missing from the log is the fault.
- Third-person and first-person looks of the swing are unproven too. Check them once it starts.

## Knockback: what is known
- `src/server/Damage.luau` adds the push once, and the Humanoid brakes it almost at once.
- TNT and fireballs push properly because `carry` in `src/server/Features/Explosives.luau` holds the push for a moment.
  Reusing that one helper for hits, with a shorter hold, is the plan.
- Do not merge the last commit of `agent/63-combat`. It destroyed objects inside `BindToSimulation`, which raised errors and
  flung people.

## On the owner's PC
- Empty working copy ready for the fixes: `agent-work/67-swing` (branch `agent/67-swing`, same code as `main`).
- All checks: `bash agent-work/tools/checks.sh`. Merge, check and push: `bash agent-work/tools/ship.sh 67-swing`.
- Open `Bunkbreakers.rbxl` in Studio. `BedWarsPlus.rbxl` is the old file.
- `ONLY=2 node agent-work/tools/studio.js <scenario.json> <out.txt>` uses the first of the three Studio windows Claude opened.
  If its pictures show a black world, the window is minimised or covered.

## Renaming the folder (last)
The game files and the GitHub repository are already called Bunkbreakers. The folder is still `bedwars-plus`, because Claude and
Studio were using it. Close Studio, Claude and any terminals in the folder, then run in a new PowerShell window:

```powershell
Rename-Item C:\Users\nikki\bedwars-plus Bunkbreakers
```

Afterwards Claude has to run `git worktree repair` on the folders in `agent-work`, and correct the old path in the scripts in
`agent-work/tools`.

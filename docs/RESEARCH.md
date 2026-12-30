# Research and tool choices

Researched 2026-12-30. Items marked (docs) were read in Roblox's creator-docs source;
the rest come from search results and need checking before we rely on them.

## Tools

| Need | Pick | Notes |
|---|---|---|
| Claude working inside Studio | Built-in Studio MCP server (docs) | Assistant Settings > MCP Servers > Enable Studio as MCP server. Claude Code has quick connect. Runs with Studio on your computer. |
| Code in Git | Rojo, partially managed (docs) | Git owns code; the Roblox place owns maps, models and UI. Roblox suggests this for multi-place games, and lobby + matches is multi-place. Script Sync is the simpler alternative. |
| Tool versions | Rokit | Pins the versions in `rokit.toml`. |
| Packages | Wally | |
| Lint, format, types | Selene, StyLua, luau-lsp | |
| Player saves | ProfileStore | Successor to ProfileService; session locking. |
| Networking (later) | Blink, Zap as fallback | Near the top of community benchmarks, which are mostly written by library authors. |

## Claude skills (third-party, not installed yet)

| Skill set | Verdict |
|---|---|
| nonlooped/roblox-suite | First choice. 17 skills incl. networking, datastores, teleport, UI, VFX, audit. MIT, updated 2026-12-25. |
| TabooHarmony/roblox-brain | Second choice. 23 skill files, MIT, updated 2026-12-02. |
| gamedev-skills/awesome-gamedev-agent-skills | Mostly other engines. Skip for now. |
| brockmartin/roblox-game-skill | No licence file, last updated 2026-03-04. Skip. |

Contents were skimmed, not audited. Review before installing.

## Design-shaping findings

- **Server Authority** is Roblox's opt-in, released system for server-owned movement and combat with
  client prediction. It must be chosen early: it needs specific Workspace settings including
  streaming, and core logic written as a rollback-safe simulation. `Tool` objects are not fully
  supported, so swords and bows would be welded models (docs).
- **Reaching under-16s** needs an age-checked and verified creator, 2-step verification, a per-game
  refundable fee or a 2+ month Roblox Plus/Premium subscription, a Minimal/Mild/Moderate rating, and an evaluation
  needing 100 unique plays from highly engaged players in 60 days. 16+ needs only the age check
  and is free (docs).
- **Early testing:** up to 10 similar-aged or trusted friends before public release (docs).
- **Paid random items:** anything random bought with Robux, even through paid currency, must show
  every outcome and its numeric odds (docs).

## BedWars today (weak sources: guides, trackers, wikis)

- About 113 kits by one guide's count; paid kits around 399 Robux, with a weekly free rotation.
- 10+ modes including SkyWars, Lucky Block and Infected; maps are tied to modes.
- Recurring complaints: kits in every mode including Ranked, cheaters, and anti-cheat false positives.
- Implication: matching its kit count is not a realistic launch goal. Distinct kits, a fair
  competitive mode and cheat resistance are better openings.

## Originality

Bed-defense as a genre is open to us. BedWars' name, kit characters, art, maps, sounds and code are not.
We need our own name, kits and assets.

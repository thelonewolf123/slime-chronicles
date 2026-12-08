# Marrowborn: Development Log

Newest entries first. Every test listed here was actually run; results are copied from the runs.

---

## Current status
- **Milestone:** M0 Foundations (in progress)
- **Branch:** `reboot/main` (from `m0-foundation` @ `a6fefae`)
- **Legacy safety:** tags `legacy/slime-chronicles-v1` (`main` @ `5b927fe`) and `legacy/slime-chronicles-wip` (`a6fefae`). `main` and `site/` are untouched.

---

## 2026-12-09: M0 started: audit verified, checkpoint, creative identity

### Audit re-verification
The earlier audit's findings were re-checked against the repository and still hold: Godot 4.7.2, typed GDScript, GL Compatibility, Jolt; `godot/` is the live project; `src/` is the legacy three.js build that `scripts/bake-world.mjs` still imports (`src/worldgen.js`, `src/world/places.js`); autoloads are Inputs, Events, Data, Game, Audio; there is one untyped `Game.state`; JSON saves turn ints into floats; `kingdom.gd` is instant-build; `tools/*.gd` tests delete `user://save.json`.
New finding: `godot/asset-src/goblin.py` imports `lowpoly.py` from the **untracked** `.claude/skills/blender-assets/scripts/`, so assets aren't reproducible from a clean clone.

### Git
- `git tag legacy/slime-chronicles-v1 main`, `git tag legacy/slime-chronicles-wip m0-foundation`, `git checkout -b reboot/main`.
- There were no uncommitted user changes besides the untracked `.claude/` and the new docs.

### Docs created and updated
`NAMING_BIBLE.md` (new, canonical), `ART_DIRECTION.md` (new), `SIMULATION_ARCHITECTURE.md` (new; extracted from the migration doc §4–§8), `ASSET_PIPELINE.md` (new), `DEV_LOG.md` (new), and updates to `NEW_GAME_CONCEPT.md`, `GAME_DESIGN_DOCUMENT.md`, `TECHNICAL_MIGRATION.md` and `DEVELOPMENT_ROADMAP.md` (renumbered to the directive's M0–M10).

### Decisions
- Title: **Marrowborn** (35 candidates explored; *Germline* rejected because an existing Steam game uses the name and a similar premise).
- Retired the legacy word "Hollow" (it was in Slime Chronicles names), so marrow-dead land is now **Sere** and its creatures **the Sered**.
- Cultural title registers: Writ → French, Forge → German, Dreaming → Japanese, Common → English.
- Roadmap changes from the directive are documented in `DEVELOPMENT_ROADMAP.md`, "Changes from the directive's initial roadmap".

### Environment checked
- `blender -b --version` → Blender 5.3.1. `godot --version` → 4.7.2.stable.official.

### Next
M0 tasks 0.4–0.10 (save isolation, test runner, Sim core, SaveService, Defs, legacy wiring, asset pipeline).

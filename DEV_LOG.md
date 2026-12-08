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

---

## 2026-12-09: M0 Foundations complete

### Built
- **Test save isolation (0.4):** `Game.use_save_root()` / `use_test_save_root(name)` and a `--save-root=` user arg. Every legacy test and `shot.gd` now writes under `user://test_saves/<name>/`. No tool deletes `user://save.json` any more.
- **Sim core (0.6):** `godot/scripts/sim/`: `SimRng` (named seeded streams plus a stateless FNV-1a `roll`; 64-bit state saved as strings), `SimClock` (10,800 ticks per day, 450 per hour, dry/wet seasons of 6 days), `IdAllocator`, `SimWorld` (stores keyed by int id, flags, outbox, canonical `state_hash()`), `SimCommand` plus `CommandRegistry` (the only write path; validated), `SimSystem` (cadence), and the `Sim` autoload (fixed 10 Hz, up to 8 steps per frame, backlog capped at 2 s).
- **SaveService (0.7):** `Saves` autoload with the envelope `{format:"marrowborn-save", save_version, defs_version, game_version, created_utc, summary, sections}`. Writes are atomic (tmp → verify → `.bak` → rename) and loads fall back to `.bak`. `SaveMigrations` handles v0 (the legacy flat state) → v1 by wrapping it as `sections.legacy`. Newer versions are refused and left untouched.
- **Defs pipeline (0.8):** `godot/defs-src/{items,skills,needs,tuning,assets}.mjs` → `build.mjs` (validates ids, categories, tool → skill references and asset budgets; `--check`; `--src`) → `godot/data/defs/*.json` plus a manifest. `Defs` autoload. A broken fixture proves the validator fails. Web export now includes `data/defs/*` and excludes `defs-src/` and `asset-src/`.
- **Legacy wiring (0.9):** `Game.save()` writes slot `main` with sections `legacy` and `sim`. `Game.load_save()` reads the slot, or imports `user://save.json` read-only, coercing ints. `Game.begin_sim()` creates or continues the world. `DayNight` now reads time from `Sim.world.clock`, and `skip_to` sets it.
- **Asset pipeline (0.10):** `lowpoly.py` is vendored into `godot/asset-src/lib/` (plus `save_blend`), which fixes clean-clone reproducibility. `asset-src/.gdignore` added. The smoke asset `props/stone_block.py` is deterministic (68 tris), with `.blend` source at `asset-src/blend/props/` and GLB at `assets/models/props/`. `tools/test_assets.gd` validates load, triangle budget, animations and materials against `defs/assets`.
- **Runner (0.5):** `godot/tools/run_tests.sh [--quick] [--live]`: defs build plus broken fixture, compile, test_defs, test_sim, test_saves, test_assets, test_nav, test_save, test_combat, test_story, an optional windowed test_live, and a real-save fingerprint guard. Exit code 1 on any failure.

### Tests actually run (all on this machine)
- Full suite run 3×, all passing (11/11, 11/11, then 12/12 after adding test_assets). The third run was done with a **planted sentinel** `save.json` and `saves/sentinel.json` in the real user folder: byte-identical afterwards (sentinel removed again).
- `test_sim` 7/7: determinism (10k ticks, same seed equal, different seed different), mid-run save/load continuity, events, command validation, clock, RNG round trip.
- `test_saves` 11/11: isolated root, hash round trip, int keys, RNG continues, `.bak` written and used, newer refused untouched, legacy import with int types, legacy file untouched after save, Continue uses slot.
- `test_live` (windowed, Metal), run 4×: new game → sim ticks in real time → save → quit to a fresh boot → Continue restores sim tick and player position. Baseline in `docs/perf-baseline.md`.

### Bugs found and fixed
- `Sim._process` dropped its whole accumulator whenever 8 steps were taken in one frame, so on a 25–40 ms/frame scene the sim ran about 26% slow (74 ticks in 10 s). It now carries the backlog, capped at 2 s. `test_live.sim_realtime` caught this.
- Earlier in M0: RNG state lost precision as a JSON double, and `state_hash` differed across save/load because JSON turns ints into floats (now canonicalised).

### Known gaps (not done)
- Autosave rotation and the slot picker (roadmap 0.7b) are moved to M1.
- `shot_model` renders the stone block brighter than its `#9a958c` albedo (the imported materials are correct, so it's probably the preview rig's light and exposure). To revisit with the ART_DIRECTION lighting rig in M4.
- The legacy scene costs 25–38 ms per frame with about 400 draw calls and 13.8k nodes, which is a risk for the web target (see perf baseline).
- `.claude/skills/` is still untracked. It no longer matters for asset builds.

### Next
M1 Physical economy: an item and container model in the sim, world item stacks, carrying, stockpiles, and `test_items_invariants`.

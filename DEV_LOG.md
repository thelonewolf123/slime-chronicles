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

---

## 2026-12-09: M1 Physical economy complete

### Built
- `scripts/sim/items.gd` (`Items`: static item and container rules) and `scripts/sim/systems/items_system.gd` (commands `spawn_item`, `pickup`, `drop`, `stake_stockpile`, `remove_stockpile`, `transfer`, `spawn_in_container`, `consume_stockpiled`). Stacks respect `stack` from defs; stockpiles have cell capacity (π r² / 0.81 cells); the Germ carries 4 stacks. Reservations (`reserved`) are ready for M3 jobs.
- `scripts/sim/sim_setup.gd` (`SimSetup.install/prepare_world`) is the one place systems are registered. `Sim.execute()` gives UI actions a same-tick answer, still through the command registry.
- Legacy bridge: `Game.add_resources` now spawns physical stacks on the ground where the creature or devourable was. `can_afford`/`pay` read and consume stockpiled items. Old saves' counters are moved into a stockpile once (`migrate_legacy_resources`). `state.resources` no longer changes.
- Views and controls: `ItemWorldView` (GLB per item via `defs.items.model`; stack counts; stockpile ring and marker), `CarryController` (G/D-pad down pick up, X/D-pad left drop, B/D-pad right stake). The HUD shows CARRYING plus IN STOCKPILES instead of the old counters.
- Assets (Blender headless, `.blend` plus GLB, budgets in `defs/assets`): `log` 84 tris, `plank_bundle` 168, `berries_basket` 688, `crate` 288, `stockpile_marker` 288, `marrow_shard` 114 (emissive), and `stone_block` recoloured to slate. `asset-src/build_all.sh` rebuilds everything.
- Autosave rotation (`Saves.autosave`, `auto_1..3`, every 5 real minutes while playing).
- Defs: `marrow_shard` item; `model` per item, validated against assets.

### Tests actually run
- `test_items` 10/10, including a 3,000-operation fuzz (pickup, drop, transfer) with invariants and per-def conservation checked every 100 operations, and save/load hash equality afterwards.
- `test_live` (windowed): stake through the real input action, items visible, pickup through input ×2, stored in the stockpile, and the stockpile totals identical after save → fresh boot → Continue. Screenshots reviewed.
- `test_saves` 12/12 (new: `autosave_rotation`). Full `run_tests.sh` 13/13.

### Known gaps
- Items in the carry container aren't shown on the Germ's body yet (they're in the HUD only).
- Ground items don't spoil yet (M5).
- The slot picker UI is deferred to M10.

---

## 2026-12-09: M2 Citizen agents complete

### Built
- `defs-src/citizens.mjs`: the 12-person slice cast (§13) with people, role, temperament, skills and a voice line; `PEOPLES` maps each people to a model and speed. Validated in `build.mjs`. Fennick arrives conditionally (not spawned yet).
- `CitizenSystem` (cadence 10 ticks): five needs decaying per defs; mood; utility choice between eat, sleep, socialise, work and wander. Eating walks to the camp stores and consumes **one real food item** (highest nutrition first). Sleep runs 21:00–06:00. Socialising pairs citizens by opinion: each half-hour conversation adds +1 opinion and one memory. Starvation hurts health and mood, and two days below mood 25 means the citizen **leaves for good**.
- `found_settlement` command: the camp stockpile with real starter food (40 berries, 30 roots, 20 dried meat) and 11 citizens. The live game founds it beside the legacy kingdom centre.
- Views: `CitizenWorldView` plus `CitizenBody` (CreatureModel with toon shading and a per-citizen tunic/hair tint, smooth follow, activity animations, LOD near/mid/far at 40/110 m, name tags, and Talk giving need-aware lines).
- Assets (Blender headless, rigged, 8 animations each): `citizen_human`, `citizen_tollen`, `citizen_wed`. Two fix passes after reviewing renders: the human waist gap, the Tollen apron, and Sleep arms pointing up.

### Tests actually run
- `test_citizens` 10/10: founding, decay, eating consumes exactly as many items as `citizen_ate` events, night sleep, socialising, bounded opinion growth, starvation departure (departed citizens freeze), determinism, mid-run save continuity, item invariants.
- `test_citizens_lod`: two days with and without the view in the tree give identical state hashes (the views are read-only).
- `test_live` (windowed): 11 citizen bodies visible at camp, and the population persists across save → Continue. Screenshot reviewed. Full suite 15/15.

### Bugs found and fixed
- Conversations ended the instant two citizens met, so they re-paired every second (an opinion of 82 in two days, duplicate memories). Fixed: sessions last half an hour with one gain each; a new test guards it.
- `ItemWorldView` rebuilt its stockpile ring mesh and material on every sync, about +100 ms per frame. Found with a stepwise profile in a real window and fixed.

### Known gaps
- Movement is straight-line; NavGrid pathing is moved to M3.
- Trust, loyalty and fear exist but nothing changes them yet (M9). Ambition and knowledge are not modelled yet (M6, M9).
- Frame rate dropped from ≈50 to ≈33 FPS because of citizen draw calls (see perf baseline); the optimisation is planned for M10.

---

## 2026-12-09: M3 Work and logistics complete

Spec: `docs/specs/m3-work-logistics.md`.

### Built
- `SimNav`: headless A* over the baked `nav.bin` (the same grid as the legacy `Nav`). Citizens follow saved waypoint paths.
- `JobSystem`: job board with utility claiming (priority, skill and distance), timeouts that release reservations and drop carried goods, skill XP, and tool fetching, wear and breakage. Kinds: `haul`, `supply`, `fell`, `quarry`, `craft`. Each citizen has a one-stack carry container and a one-slot tool container.
- `NatureSystem`: at founding, adopts the real baked trees and rocks within 60 m (from `props.json`). Mark commands; felling gives a stump, 2–3 logs and regrowth (sapling after 6 days, standing about 8 days later); quarrying takes 4 stone per job from a finite outcrop.
- `WorkshopSystem` plus `defs/recipes`: the sawpit (log → 6 planks + 2 firewood, needs a saw and carpentry) keeps working until 60 planks are stockpiled. With no sawpit, hand-splitting (log → 6 firewood) runs as a fallback. Supply jobs bring logs to the sawpit; craft jobs work it.
- Starting supplies: 2 iron axes, a pick, a saw and a stone axe in the camp stores.
- Views: `NatureWorldView` (hides the adopted legacy props through the new `World.set_prop_hidden`, draws Brakewood trees, stumps, saplings and outcrops batched with MultiMesh, marking ribbons, collision), `WorkshopWorldView`, and citizens visibly carrying items and tools. **M** marks or unmarks the nearest tree or rock.
- Assets: `brakewood_tree` / `_stump` / `_sapling`, `outcrop`, `axe_iron`, `pick_iron`, `saw_iron`, `sawpit`.

### Tests actually run
- `test_jobs` 7/7 (paths, hauling, no double claims, timeouts, tools, determinism, save continuity).
- `test_forestry` 9/9 (adoption, felling, hauling the logs, tool wear and breaking, regrowth, quarrying, determinism, continuity).
- `test_timber` (sawpit placed; **6 marked trees turn into stockpiled planks with no further input**; logistics: with the stockpile ~8 m from the trees 6 logs were stored in a day, at 45 m 0; determinism; continuity).
- `test_live` windowed: legacy props replaced, sawpit visible, a tree marked through the real **M** input, felled in about a game day, and the stump persists across Continue. Passed twice in a row. Full suite 18/18 plus live.

### Problems found
- **Tooling:** when `opencode-delegate` hits its timeout, it kills only the client, while the OpenCode server session **keeps editing files**. Two runaway sessions were found by watching `opencode session list` timestamps and stopped with `opencode session delete`. They left two debug scenes, which were removed. From now on I check sessions after every timeout.
- The hauling test's conservation check became wrong once logs turned into planks and firewood. The test now hauls planks, which nothing consumes. The live test's persistence check raced against a citizen eating, so sim time is now frozen while comparing.
- Per-node nature rendering cost about 4,800 draw calls; it was rewritten with MultiMesh (about 2,000).

### Known gaps
- The camp sawpit is placed by a temporary command until M4 construction.
- The Germ can't fell or quarry itself yet (M7 abilities).
- Frame rate is still ≈32 FPS on the M1 Pro (see baseline); the M10 optimisation pass is planned.

---

## 2026-12-09: M4 Construction complete

Spec: `docs/specs/m4-construction.md`.

### Built
- `defs-src/designs.mjs`: slice designs (hearth, lean-to, longhouse with 5 stages, storage shed, drying rack, sawpit), each with staged materials, work-hours, skill, provides and decay. The 8 legacy story buildings are converted to two-stage designs (Frame/Finish) with their legacy plots; `sawmill` is an alias of `sawpit`. Thatch is replaced by planks until M5 provides a source.
- `ConstructionSystem`: `stake_site` (validates known design, footprint overlap and walkability), `cancel_site` (spills delivered materials), and `place_complete` (system-only: founding and save migration). Deliver and build jobs per stage, completion effects (beds, storage stockpile, workshop, hearth), decay → repair jobs, and below 20 condition the building's functions are suspended. Citizens sleep in free beds (25% faster rest). The Germ can deliver by dropping materials inside a footprint.
- **The legacy `kingdom.gd` (913 lines) and its plot system are deleted.** Its procedural building art moved unchanged to the view-only `LegacyBuildingArt`. Removed with it: instant purchasing, the timed "production" of wood, stone, food and essence (fake counters), and the decorative population. The legacy story's build quests now complete through real construction (`Events.building_built` is re-emitted from the sim). Old saves' `built` lists become completed buildings at their plots once.
- Views and tools: `BuildingWorldView` (stage models, a scaffold for legacy designs, progress and needs labels, repair hint, collision). `StakeTool` (B): a picker of known designs plus Stockpile, a translucent ghost that turns red where the sim would refuse, R to rotate, confirm or cancel.
- Assets: a frontier building kit with 15 stage and final models (longhouse ×5, lean-to ×2, hearth ×2 with emissive embers, storage shed ×3, drying rack ×2, sawpit pit stage, scaffold).

### Tests actually run
- `test_construction` 12/12: the camp sawpit is a building; stake validation; the longhouse rises through 5 stages consuming exactly its materials; the storage shed creates a stockpile; the player delivers; a **new orphaned-delivery regression** (confirmed to fail without the fix); cancel spills; citizens sleep in the longhouse; decay → repair; suspension below 20; determinism; save continuity.
- `test_story` (32 legacy quests) completes again, **now through real construction**: every build quest stakes the design, materials are delivered, and citizens build it.
- `test_live` windowed: lean-to staked through the StakeTool, built by citizens, visible, persists across Continue. Full suite 20/20.

### Bugs found and fixed
- **An orphaned deliver job blocked a site forever:** its berry stack was eaten after the job was posted, so the job could never be claimed, and no new one was posted while it existed. `JobSystem` now drops open jobs whose item vanished or was reserved elsewhere. Found by adding diagnostics to the story test.
- `test_story` had a parse error that made Godot hang (it never quits). `run_tests.sh` now has a per-test watchdog (`TEST_TIMEOUT`, default 600 s).
- Another OpenCode session stalled at the timeout and was stopped with `opencode session delete`.

### Known gaps
- Designs are all "known from the start"; M6 adds knowledge gating.
- Food has no production until M5, so in long fast-forwards citizens can starve and leave (correct behaviour; seen in the story diagnostics before the fix).

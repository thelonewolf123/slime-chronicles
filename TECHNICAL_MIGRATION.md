# Marrowborn: Technical Migration Plan

> Status: **v1, active**. This plan is based on the audit of `godot/` (Godot 4.7.2, GL Compatibility, Jolt, about 11k lines of GDScript). Every test listed in `godot/README.md` passed during the audit.
> Design source: `GAME_DESIGN_DOCUMENT.md`. Lore and terms: `NEW_GAME_CONCEPT.md`.

---

## 1. Guiding rules

1. **Creative reboot, selective technical reuse.** Keep the engineering that works (movement, camera, enemy AI, nav, terrain, audio, dialogue UI, tests). Replace everything that encodes the old game's identity or the old kingdom design.
2. **The simulation is a separate layer.** Gameplay state lives in plain data classes (`RefCounted`) that know nothing about nodes. Scene nodes are *views* that read state and send *commands*.
3. **One command path.** The player, citizens' AI, story scripts and the optional LLM all change the world only through validated `Command`s.
4. **Deterministic by default.** There is a fixed tick, seeded RNG streams, stable iteration order, and no physics or frame-timing inputs to sim decisions. This is checked by a state-hash test.
5. **Data-driven content.** Every creature, item, trait, building, crop, design and citizen template lives in data files that are validated at build time.
6. **Small, reversible steps.** Each milestone is a branch with its own tests. The legacy game stays playable and deployed until the slice replaces it.

---

## 2. Preserving the existing project

### Current git state (observed)
- `main` is the shipped Godot build "Slime Chronicles" (`5b927fe`). Vercel deploys `site/` from `main`.
- `m0-foundation` is checked out. It is `main` plus one checkpoint commit (`a6fefae`: grass, audio, goblin model, tools).
- Untracked: `.claude/` and these four documents.

### Checkpoint procedure (✅ done 2026-12-09)
```bash
git tag legacy/slime-chronicles-v1 main           # immutable marker for the shipped game
git tag legacy/slime-chronicles-wip m0-foundation # the checkpoint commit
git checkout -b reboot/main m0-foundation          # long-lived integration branch for Marrowborn
# milestone branches: reboot/m1-sim-core, reboot/m2-defs, ... merged into reboot/main via PR
```
- **`main` is not touched** until the vertical slice is ready to replace the shipped game. That keeps the live deployment intact.
- No destructive change (deleting code, assets or the old story) happens before its milestone, and each lands as its own commit so it can be reverted alone.
- The project folder and repository are renamed only at cut-over (Phase 2 end), with your approval.

---

## 3. Existing systems: reuse, refactor, rebuild, archive

Paths are relative to `godot/` unless noted otherwise.

### 3.1 Reuse as-is (minor edits only)
| File | Lines | Why it survives | Minor work |
|---|---|---|---|
| `scripts/player/camera_rig.gd` | 114 | Solid third-person orbit, lock-on and shake | None |
| `scripts/core/inputs.gd` | 143 | Clean binding table, device detection, button labels | Add actions: `guard`, `heavy`, `mantle`, `mark`, `stake`, `lens` |
| `scripts/core/events.gd` | 31 | The bus pattern is right | Replace old-story signals; sim events will arrive through `SimBridge` |
| `scripts/core/interactable.gd` | 21 | A good generic component | None |
| `scripts/player/interactor.gd` | 201 | Scoring, facing, line of sight, hold-to-interact | None |
| `scripts/core/creature_model.gd` | 225 | GLB loading, tinting, animation helpers | Later: modular part attachment for the Germ |
| `scripts/world/grass.gd` | 314 | Shader grass | None |
| `scripts/core/audio.gd` | 717 | Synthesised SFX, music and voice playback | Re-key the SFX names |
| `scripts/ui/dialogue_ui.gd` | 413 | Dialogue presentation with speaker colours and choices | Accept lines from `DialogueService` |
| `tools/` test pattern | n/a | Headless, scene-based tests that boot with the autoloads | Isolate saves (§7.5), add a runner |
| `export_presets.cfg`, `project.godot` | n/a | Web export works | Rename the project at cut-over only |
| `.claude/skills/blender-assets` | n/a | Original asset pipeline | Used for new creatures and Germ parts |

### 3.2 Refactor (keep the core, change the structure)
| File | Lines | Problem | Target |
|---|---|---|---|
| `scripts/player/player.gd` | 822 | Movement is excellent, but the four old skills are hard-coded (bolt, flame ring, spikes, dash) | `GermController` (movement, dodge, guard) + data-driven `AbilityRunner`. Keep the kinematics constants and the code for coyote time, jump buffer and glide. |
| `scripts/player/forms.gd` | 574 | Solid form swap, essence drain, lockout, melee, pounce, nova and charge, but forms come from quest rewards | Becomes `MantleController` (presentation). State and rules move to sim `Absorption`. Pounce, nova and charge become reusable ability kinds. |
| `scripts/enemy/enemy.gd` | 1690 | Excellent behaviour, but one monolith | Split by archetype into `enemy_core.gd` + `behaviors/{pack,charger,brute,caster,boss}.gd` + `enemy_fx.gd`. **Do this only when a milestone touches it** (M8 Combat). Add posture and "steal from stockpile" behaviour. |
| `scripts/core/devourable.gd` | 266 | Pickup-specific | Generalised into `AbsorbTarget` (corpses → Unravel) and `ItemPickupView` (world items). |
| `scripts/npc/npc.gd` | 717 | Its movement, pathfinding, activities and greeting are good, but its schedule logic lives inside the node | `CitizenBody`: a pure *view* that follows the sim citizen's position and plays activity animations. Schedule and decisions move to sim `Citizens`. |
| `scripts/world/world.gd` | 495 | Terrain, MultiMesh props and collision are good, but props are static | Add `set_prop_hidden(prop_index)` and per-cell collision rebuilds so felled trees and mined rocks disappear. Expose height and biome sampling as a pure `Heightfield` (RefCounted) for headless sim use. |
| `scripts/world/nav.gd` | 173 | AStarGrid2D works, but it's a Node, and terrain is baked in | Extract a `NavGrid` (RefCounted, headless-safe) with dynamic cell blocking for buildings, channels and water. The Node wrapper stays for presentation code. |
| `scripts/world/daynight.gd` | 222 | Owns the game clock | Reads time from `Sim.clock`. Lighting and sky logic stay. |
| `scripts/world/spawner.gd` | 302 | Biome-based spawning by distance | Spawn *views* for sim `Ecology` populations; resource node spawning moves into sim `WorldState`. |
| `scripts/core/game.gd` | 135 | One untyped dictionary, a fragile save, mixed concerns | Split into `SaveService` (§7) + `PlayerState` (sim) + a thin `Game` registry of node refs. |
| `scripts/core/data.gd` | 46 | Loads one story JSON | Becomes `Defs`: a typed registry over `data/defs/*.json`, with load-time schema checks. |
| `scripts/ui/hud.gd` | 1529 | Monolith, old resource bar | Split into widgets (vitals, compass/minimap, prompts, toasts, boss bar). Remove the global resource display. Do this incrementally. |
| `scripts/ui/menus.gd` | 1242 | Monolith | Split only when save slots and settings change (M0 save slots, M10 UI pass). |
| `scripts/main.gd` | 118 | Hand-ordered boot | `Bootstrap`: builds presentation, starts `Sim`, loads or creates the world, attaches views. |
| `scripts/bake-world.mjs` *(repo root)* | n/a | Depends on legacy `src/worldgen.js` and `src/world/places.js` | Move the worldgen into `godot/tools/worldgen/`, parameterised per region, then bake **Wending Vale**. |
| `story-src/build.mjs` | n/a | A good validate-and-emit pipeline | Generalised into `defs-src/build.mjs`, which emits every defs file with reference validation. |

### 3.3 Rebuild (replace with new systems)
| File | Lines | Replaced by |
|---|---|---|
| `scripts/story/kingdom.gd` | 913 | Sim `Construction`, `Stockpiles`, `Production`, `Citizens`, plus views `SiteView`, `StockpileView`. The procedural mesh helpers (`_box`, `_prism`, the style builders) are salvaged into `site_view_builders.gd` as placeholder art for construction stages. |
| `scripts/story/story.gd` | 646 | `ArcRunner`: beats triggered by world-state predicates, not a linear `quest_index` |
| `scripts/npc/npc_director.gd` | 164 | Sim `Citizens` + `CastDirector` (placement for key story characters) |
| Resource model (`Game.state.resources`, `add_resources`, `pay`) | n/a | Items, containers and stockpiles (§5.3) |
| `tools/test_story.gd` | 91 | Arc and scenario tests |

### 3.4 Archive (removed from `reboot/main` at the milestone noted; preserved by tags)
| Item | When | Notes |
|---|---|---|
| `story-src/story.mjs`, `cast.mjs`, `data/story/story.json` | M10 | Old story, quests and cast |
| `assets/voices/` (~172 clips plus `.import` files, 9.6 MB) + `manifest.json` | M10 | Old voice lines. Keep `gen-voices.mjs` as a tool. |
| `tools/test_voices.gd`, `test_story.gd` | M10 | Replaced by new tests |
| Repo root `src/`, `public/`, `dist/`, `index.html`, `vite.config.js`, `package.json` deps (three.js build) | M10, **after** worldgen is ported | The legacy web game. History is preserved. |
| `.voice-cache/` (repo root, git-ignored) | Any time | Local cache only |
| `site/` | Cut-over | Kept serving the legacy game until the slice ships |
| Character GLBs (`lyra`, `bram`, `warden`, `thornwolf`, `mossback`, `goblin`) | Kept as **placeholder art** | warden → Ossuant, thornwolf → Thistlehound, mossback → Mireback, goblin → Gnawling, lyra and bram → citizens. Replaced by original assets over time. |

---

## 4–8. Architecture, data structures, content defs, saves, AI layer

Moved to **`SIMULATION_ARCHITECTURE.md`**, which is the canonical description (same section numbers §4–§8).

## 9. Testing strategy

| Test | Type | Asserts |
|---|---|---|
| `test_compile` | existing | Every script compiles |
| `test_determinism` | new | Same seed + N ticks → identical state hash (twice in one run, plus against a stored golden hash for the slice scenario) |
| `test_save_roundtrip` | new | save → load → hash equal. Types preserved. Atomic write leaves a valid file if interrupted (simulated). |
| `test_migrations` | new | Every fixture `vN.json` loads into the current version and passes invariants |
| `test_items_invariants` | new | Item conservation, no negative stacks, reservations consistent, after randomised command fuzzing |
| `test_jobs_hauling` | new | Scenario: 3 citizens, 10 logs at stumps, 1 stockpile → all logs stockpiled within X game hours, no double claims |
| `test_timber_chain` | new | Scenario: trees + axe + sawpit + carpenters → ≥ N planks by day 2 |
| `test_construction` | new | The longhouse goes through 5 stages only when materials are delivered. Work scales with skill. |
| `test_agriculture` | new | Moisture and growth curves. Irrigated vs. dry yield difference within the tuned range. |
| `test_knowledge_irrigation` | new | Concept → specialist → experiment fails with a Finding → retry succeeds → design known → taught to an apprentice |
| `test_absorption` | new | Unravel gives a pattern. Graft compatibility costs. Attunement XP. Integration rules. Dissonance thresholds and Anchors. |
| `test_citizen_needs` | new | Starving citizens stop working, then leave. Fed citizens work. Mood follows needs. |
| `test_combat` | existing, updated | Real-input combat as the Germ and the Ossuant Mantle |
| `test_nav` | existing, updated | Paths in Wending Vale. Dynamic blocking by buildings. |
| `test_perf_sim` | new | Tick cost budgets: 15 citizens < 0.5 ms/tick (web), 200 citizens < 3 ms/tick (desktop). Headless "5 days" < 2 s. |
| `test_arc_slice` | new | Scripted run through Arc I beats via commands and simulated combat outcomes |

A **runner** (`tools/run_tests.gd` plus a shell script) runs everything headless, prints a summary, and returns a non-zero exit code on failure. It is suitable for CI later.

---

## 10. Performance plan

- **Web is the most constrained target** (single thread, Compatibility renderer). The slice's budget is sized for it: 15 citizens, 1 region, about 600 m. The sim cost is negligible at this size; rendering dominates.
- **Rendering:** reuse the existing chunked terrain, MultiMesh props with visibility ranges, and shader grass. Construction stages use simple procedural meshes (salvaged from `kingdom.gd`) until real art exists.
- **Sim scaling (Phase 3+):** citizen arrays move to struct-of-arrays (`PackedFloat32Array` per field) if profiling shows dictionary overhead. Distant regions use aggregate formulas. Path requests are budgeted.
- **Desktop export** is added in M10 for larger populations and the optional LLM. Threaded sim stepping is possible later because the sim has no node access.
- The audit's headless perf numbers came from the dummy renderer, so M0 includes a **real profiling pass** in the editor and in a browser to set baselines.

---

## 11. Migration sequence (summary; details in `DEVELOPMENT_ROADMAP.md`)

1. **M0 Foundations:** checkpoint, test save isolation, test runner, Sim core, SaveService (legacy state imported as a section), Defs, asset pipeline. The legacy game is unchanged in behaviour.
2. **M1 Physical economy:** items, containers, stockpiles, carrying. **The legacy resource counters are removed**; legacy pickups drop physical items.
3. **M2 Citizen agents** on the legacy map as a test bed (`npc.gd` becomes the `CitizenBody` view).
4. **M3 Work and logistics:** JobBoard, hauling, forestry, quarrying, sawpit.
5. **M4 Construction:** staged building. **`kingdom.gd` is deleted.**
6. **M5 Agriculture**, **M6 Engineering** (irrigation).
7. **M7 Evolution:** the Germ controller and absorption replace the slime controller and forms. **The old skills are removed.**
8. **M8 Combat:** `enemy.gd` split, three monsters, Ossuant.
9. **M9 NPC intelligence:** social, titles, dialogue, optional LLM.
10. **M10 Integration:** port worldgen and bake Wending Vale; **archive the legacy story, voices and `src/`**; Arc I; polish; cut-over with your approval.

## 12. Decisions taken (assumptions, all reversible)

| Question (from the audit) | Decision | Rationale |
|---|---|---|
| Keep the existing story? | **No.** It's archived; Marrowborn is a new IP. | You asked for a creative reboot |
| Platform | **Web stays the slice target**; desktop export added in M10 | The pipeline already works, it's a free way to share builds, and slice-scale sim fits easily |
| Build scenes in code or in `.tscn` files? | **Keep building in code** for systems; content in data | It's consistent with the existing codebase and keeps diffs reviewable. Scene files may be used later for hand-made set pieces (boss arena) |
| Content authoring | **Keep the JS plus validation pipeline** | Proven in this repo. Catches broken references at build time. |
| Combat determinism | **Not deterministic**; it reports results to the sim | Physics responsiveness matters more; world consistency is preserved through commands |
| Save format | **Typed JSON envelope plus migrations** | Debuggable and diffable, and the type problem is solved by explicit coercion |

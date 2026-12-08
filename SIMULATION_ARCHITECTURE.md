# Marrowborn: Simulation Architecture

> **Canonical** description of the simulation layer: its boundaries, tick, determinism, data structures, content defs, saves and the optional AI layer.
> Migration from the legacy code is in `TECHNICAL_MIGRATION.md`; terms are in `NAMING_BIBLE.md`.
> Section numbers below are kept from the original draft (§4–§8) so cross-references stay valid.

## 4. Target architecture

```
                     ┌──────────────────────────── Presentation (Nodes) ───────────────────────────┐
 Input ──▶ GermController / Interactor / MarkTool / StakeTool                                       │
           │  (build Commands)                         Views: CitizenBody, SiteView, StockpileView, │
           ▼                                           TreeView(World MultiMesh), FieldView,        │
   ┌───────────────┐   commands    ┌──────────────────────────────┐  domain events   ┌───────────┐ │
   │ CommandQueue  │ ────────────▶ │            Sim               │ ───────────────▶ │ SimBridge │─┤──▶ Events bus ──▶ HUD/Audio/Dialogue
   └───────────────┘               │ clock · rng · SimWorld       │                  └───────────┘ │
     ▲    ▲     ▲                  │ systems (fixed order):       │   read-only queries            │
     │    │     │                  │  Clock → Needs → Agriculture │ ◀───────────────────────────── │
   Story  LLM   Citizen AI         │  → JobBoard → Citizens →     │                                │
   (Arc)  (validated intents)      │  Hauling → Construction →    │                                │
                                   │  Production → Knowledge →    │                                │
                                   │  Ecology → Absorption →      │                                │
                                   │  Social → Factions(coarse)   │                                │
                                   └──────────────────────────────┘                                │
   Combat (real-time, presentation-side physics) ── reports outcomes as Commands (KillCreature, ApplyDamage to sim entities)
```

### 4.1 Where the boundary sits
| Lives in **Sim** (deterministic, headless, saved) | Lives in **Presentation** (real-time, may use physics) |
|---|---|
| Citizens: needs, skills, memory, relationships, job and step state, **position along their path** | Citizen meshes, animation, local avoidance (cosmetic) |
| Items, containers, stockpiles, reservations | Item meshes, carry visuals |
| Sites (blueprint, stage, delivered materials, work done), buildings, decay | Stage meshes, dust, scaffolding |
| Fields (tiles: fertility, moisture, crop, growth) | Crop meshes, moisture overlay |
| Trees and resource nodes (alive or felled, regrowth) | MultiMesh instance visibility |
| Knowledge: concepts, designs, who knows what, experiments | Journal UI |
| Absorption: patterns, traits, grafts, Attunement, Coherence, Dissonance, Anchors | Germ body parts, Mantle swap, VFX |
| Ecology populations, faction state, world flags (`dam_broken`) | Monster instances near the player |
| Game clock and seasons | Sky and lighting |
| **Not in sim:** real-time combat (hitboxes, projectiles, AI steering). Combat reports *results* into the sim: deaths, injuries, stolen items, corpses available to Unravel. | Player movement physics |

**Why combat stays outside the sim:** it needs physics and frame-rate responsiveness, and it doesn't need to be deterministic. Everything combat does *to the world* goes through commands, so saves and replays of the world sim remain consistent.

### 4.2 Fixed tick and time
- `Sim` is an autoload Node that accumulates real delta and steps a fixed **10 ticks per second** at 1× speed (`TICK = 0.1 s`). Game time: 1 tick = 6 game seconds by default (configurable), so a game day is 1,440 ticks, or 2.4 real minutes at 1×. *This is tunable. The slice will test 12–20-minute days, as in the current build.*
- Systems have a **cadence**. Most run every tick. Needs and agriculture run every 10 ticks. Factions and distant regions run once per game day.
- Speed: pause, 1×, 2×, 4× (fast-forward when sleeping). The sim can run **many ticks per frame** in tests (headless "run 5 game days" in under a second for slice-sized worlds).

### 4.3 Determinism
- `SimRng`: one RNG stream per system, seeded from `hash(world_seed, system_id)`. Per-entity rolls use `hash(world_seed, system_id, entity_id, tick)`, so the result doesn't depend on iteration order.
- Entities are stored in dictionaries keyed by **int id**, but **iterated in sorted id order** (maintained `PackedInt32Array` index lists).
- Sim never reads `randf()`, `Time`, physics, or node positions.
- Positions are stored as `Vector2` (XZ metres). Height comes from the baked heightfield when needed (pure).
- **Test:** run N ticks twice from the same seed and save; the state hashes must match (§9).

### 4.4 Citizen movement and level of detail
- The sim owns movement **kinematically**. A citizen with a `GoTo` step receives a path from `NavGrid` and advances `distance += speed × dt` along the polyline each tick. This works identically whether or not anyone is watching.
- **LOD tiers** (presentation only, no effect on sim results):
  - **Near (< 60 m):** `CitizenBody` with animated mesh, smoothly following the sim position (interpolated between ticks) plus cosmetic avoidance offsets.
  - **Mid (60–150 m):** simplified mesh and animation, lower update rate.
  - **Far / other region:** no node. Other regions use **coarse aggregate simulation** (daily production and consumption formulas instead of per-citizen jobs).
- Path requests are cached and budgeted (max N per tick), using the existing `Nav` cache approach.

---

## 5. Data structures

GDScript sketches. All are `RefCounted` with `to_dict()` / `from_dict()` for saving.

### 5.1 World container
```gdscript
class_name SimWorld extends RefCounted
var seed: int
var tick: int
var clock: SimClock              # day, hour, season
var ids: IdAllocator             # monotonic int ids
var citizens: Dictionary         # id -> Citizen
var containers: Dictionary       # id -> Container
var stockpiles: Dictionary       # id -> Stockpile (zone of container cells)
var sites: Dictionary            # id -> Site (construction in progress)
var buildings: Dictionary        # id -> Building
var nodes: Dictionary            # id -> ResourceNode (tree, rock face, berry bush)
var fields: Dictionary           # id -> Field
var jobs: JobBoard
var knowledge: KnowledgeState
var absorption: AbsorptionState  # protagonist's evolution state
var player: PlayerState          # position, health, marrow, carried container id
var ecology: EcologyState
var factions: Dictionary         # id -> FactionState (coarse)
var flags: Dictionary            # world facts: "dam_broken": true
var outbox: Array[SimEvent]      # domain events emitted this tick
```

### 5.2 Citizens
```gdscript
class_name Citizen extends RefCounted
var id: int
var name: String
var people: StringName           # &"human", &"tollen", &"wed", &"gnawling"
var temperament: PackedInt32Array # diligence, boldness, warmth, curiosity, pride (-2..2)
var quirks: Array[StringName]
var skills: Dictionary           # skill_id -> float (0..20)
var aptitudes: Dictionary        # skill_id -> multiplier
var intellect: float
var needs: PackedFloat32Array    # food, rest, safety, social, purpose (0..100)
var opinion_of_germ: Vector3     # trust, loyalty, fear
var relations: Dictionary        # citizen_id -> {opinion: float, tags: Array}
var memories: Array[Memory]      # {fact_id, subject, valence, tick, decay}
var ambition: StringName
var knows: Dictionary            # design_id -> proficiency (0..1)
var role: StringName
var pos: Vector2
var path: PackedVector2Array; var path_t: float
var job_id: int                  # 0 = none
var step: int                    # index into the job's steps
var carry_container: int
var home_id: int
var state_flags: int             # asleep, refusing, leaving...
```

### 5.3 Items and containers
```gdscript
class_name ItemStack extends RefCounted
var def: StringName; var qty: int; var quality: float
class_name Container extends RefCounted
var id: int
var kind: StringName              # &"cell", &"hands", &"site_input", &"workshop_in", &"germ_body"
var pos: Vector2
var capacity_bulk: float
var stacks: Array[ItemStack]
var reserved_in: Dictionary       # job_id -> {def, qty}
var reserved_out: Dictionary      # job_id -> {def, qty}
```
**Invariants (tested):** items are never created or destroyed except through defined producers and consumers; quantities are never negative; reservations never exceed available quantity or space.

### 5.4 Jobs
```gdscript
class_name Job extends RefCounted
var id: int
var kind: StringName       # &"fell", &"haul", &"build", &"saw", &"till", &"sow", &"harvest", &"dig", &"cook", &"experiment", &"repair"
var source_id: int         # site / node / field / workshop that posted it
var priority: int
var required_skill: StringName
var required_tool: StringName
var steps: Array[JobStep]  # GoTo(pos) · PickUp(container, def, qty) · Work(units) · Drop(container) · Use(tool)
var claimed_by: int        # citizen id, -1 for the player (the Germ can claim too)
```
**JobBoard** keeps jobs indexed by kind and location. **Providers** (sites, nodes with marks, fields, workshops) post jobs and re-post them when conditions change. Citizens claim by **utility** (GDD §7.2). Claims time out if no progress is made.

### 5.5 Construction
```gdscript
class_name BlueprintDef   # from data/defs/buildings.json
#   id, footprint, site_rules{max_slope, not_water}, stages[{materials{}, work, skill, view}], 
#   provides{housing, storage, workshop, ...}, decay_rate, requires_design
class_name Site extends RefCounted
var id: int; var def: StringName; var pos: Vector2; var rot: int
var stage: int; var work_done: float
var input_container: int        # delivered materials
var builders: PackedInt32Array
```

### 5.6 Agriculture
```gdscript
class_name Field extends RefCounted
var id: int; var tiles: PackedVector2Array
var fertility: PackedFloat32Array; var moisture: PackedFloat32Array
var crop: PackedStringArray;  var growth: PackedFloat32Array
var irrigated_by: int          # channel network id, 0 = none
```
**Water network:** channels are graph edges with a flow capacity. A source is the river with flow from `flags` (`dam_broken`, or the spared-Ossuant sluice). Moisture is added to tiles adjacent to channels each agriculture tick. Gradient quality comes from the experiment results.

### 5.7 Knowledge
```gdscript
class_name ConceptDef   # data: id, field, fidelity_base, triggers[], requires_specialist{skill, min}, 
                        # requirements{materials, site, labor}, experiment{prototype_blueprint, failure_modes[], test_days, metric}
class_name Experiment extends RefCounted
var id: int; var concept: StringName; var specialist: int; var site_id: int
var attempt: int; var findings: Array[StringName]; var quality: float
var phase: StringName          # &"planning", &"building", &"testing", &"done"
var result: StringName         # &"", &"fail", &"partial", &"success"
```
The outcome is computed once the prototype completes: `quality = f(specialist_skill, fidelity, materials_quality, site_suitability, findings_bonus) + rng`. A failure mode is chosen from data, weighted by which factor was lowest. Each failure mode adds a specific Finding.

### 5.8 Absorption
```gdscript
class_name AbsorptionState extends RefCounted
var patterns: Dictionary       # species_id -> fidelity (0..1)
var traits_known: Dictionary   # trait_id -> {attunement: int, xp: float, integrated: bool}
var slots: Dictionary          # slot_id -> trait_id
var mantles: Dictionary        # mantle_id -> {attunement, xp, lockout_until_tick}
var active_mantle: StringName
var coherence: float; var dissonance: float
var anchor_capacity: float     # derived each day from citizen bonds, home, records
var synergies_found: Array[StringName]
```
Combat-side state (marrow, cooldowns, hit reactions) stays in `GermController`. The *rules* (can I graft this? what does a Mantle cost? did Dissonance cross a threshold?) live here, so they are testable headless.

### 5.9 Commands
```gdscript
class_name Command extends RefCounted
var kind: StringName           # &"mark_fell", &"stake_blueprint", &"pickup", &"drop", &"work_at",
                               # &"assign_role", &"pitch_concept", &"graft", &"unravel", &"kill_creature", ...
var actor: int                 # -1 player, citizen id, or 0 system/story
var args: Dictionary
func validate(w: SimWorld) -> String   # "" = ok, else a reason
func apply(w: SimWorld) -> void
```
`Sim.submit(cmd)` queues the command, and it is validated and applied at the start of the next tick. The UI receives the `reason` if it is rejected. LLM intents are mapped to Commands and go through the same validation.

---

## 6. Content data

```
godot/defs-src/            (authoring: JS modules, validated)   →   godot/data/defs/   (runtime JSON)
  items.mjs  tools.mjs  buildings.mjs  crops.mjs  concepts.mjs  creatures.mjs  traits.mjs
  mantles.mjs  synergies.mjs  people.mjs  citizens.mjs  skills.mjs  needs.mjs  arcs.mjs
  factions.mjs  dialogue_templates.mjs  regions.mjs
```
- I'm keeping the existing **JS authoring plus a validating build step**. It already works, it validates cross-references, and it lets content reference shared constants. Node is only needed by authors, not at runtime.
- `build.mjs` checks every id reference (a stage's materials exist, a trait's lineage exists, a concept's prototype blueprint exists), numeric ranges, and required fields. It emits one JSON file per category plus a `defs_version`.
- `Defs` (autoload) loads them, runs lightweight schema assertions in debug builds, and exposes typed accessors (`Defs.item(&"plank")`).
- **No progression values in code.** Speeds, costs, growth rates, thresholds and XP curves all live in defs or in `data/defs/tuning.json`.

---

## 7. Save strategy

### 7.1 Format
- **JSON envelope** for debuggability and diffing, with explicit typed encoding:
```json
{
  "format": "marrowborn-save",
  "save_version": 3,
  "defs_version": 12,
  "game_version": "0.1.0-slice",
  "created_utc": "2026-12-09T10:00:00Z",
  "playtime_s": 5321,
  "summary": {"settlement": "Brakewater", "day": 14, "citizens": 12},
  "sections": {
    "sim": { "...": "SimWorld.to_dict()" },
    "player_presentation": { "pos": [12.0, 3.1, 9.0], "camera": [0.4, -0.2] },
    "story": { "...": "ArcRunner state" }
  }
}
```
- Each section has its own `to_dict` / `from_dict` with **explicit type coercion** (`int(v)`, `StringName(v)`, `PackedFloat32Array`). This fixes the int→float drift seen in the audit (`q: 15 → 15.0`).

### 7.2 Migrations
- `SaveMigrations.gd` holds an ordered list of `func migrate_N_to_N1(d: Dictionary) -> Dictionary`. On load, migrations are applied from the save's version up to the current version. Saves from a *newer* version are refused with a message instead of being destroyed.
- **Defs drift:** removed item and trait ids are mapped through a `defs_aliases.json` (old_id → new_id or `null` → drop with a refund rule).
- Each migration has a **fixture test**: a stored old save in `tools/fixtures/saves/vN.json` must load, migrate and pass invariants.
- Legacy "Slime Chronicles" saves (`user://save.json`, version 1) are **not migrated**. They belong to a different game and are left untouched on disk.

### 7.3 Slots and safety
- Saves live at `user://saves/slot_<n>.json` plus `autosave_<k>.json` (3 rotating).
- **Atomic write:** write `*.tmp`, verify it parses, then rename over the target. The previous file is kept as `*.bak`. *(Verify rename semantics on the web IndexedDB filesystem in M0; if they're unreliable, fall back to versioned file names plus an index file.)*
- Autosave runs at day start and before boss fights, Reconciliation and Viscera events.

### 7.4 What is saved
The entire `SimWorld` (authoritative), player presentation (position and camera), the story runner state, and settings (separately, in `user://settings.cfg`). Presentation is fully rebuilt from sim state on load. Nothing visual is saved.

### 7.5 Test isolation (fixes an audit finding)
- `SaveService.root` defaults to `user://saves/`. Passing a **`--save-root=<dir>`** argument after `--` overrides it. Every test scene sets `user://test_saves/<test_name>/` and **asserts** that its root is not `user://saves/` before writing.
- No test deletes files outside its own test directory. The old `dir.remove("save.json")` lines in `tools/*.gd` are removed in M0 (task 0.4).

---

## 8. Optional AI layer

```
DialogueService
 ├─ TemplateProvider (default, always available): lines from defs/dialogue_templates + sim context
 └─ LLMProvider (optional, desktop-first, off by default)
      endpoint: user-configured (local Ollama, or any OpenAI-compatible URL); no bundled keys
      input:  ContextSnapshot {speaker profile, needs, mood, top memories, relationship to Germ,
              settlement facts (shortages, projects), allowed_intents[]}
      output: {"say": "...", "intents": [{"kind": "propose_concept", "args": {...}}]}   (JSON, schema-checked)
      → intents mapped to Commands → Sim.validate → applied or silently dropped
```
- **Triggers:** only player-started conversations with named characters, envoy negotiations, and rare event narration. **Never** routine citizen behaviour.
- **Budget:** at most 1 request in flight, a per-minute cap, response caching keyed by context hash, and a timeout that falls back to a template line.
- **Memory:** the LLM can't write sim memories. It may produce a short *cosmetic* summary string stored alongside the conversation for continuity.
- **Web build:** off (CORS, privacy and no local model). The game is identical without it.

---


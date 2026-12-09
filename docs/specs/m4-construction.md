# M4 spec: construction

Buildings rise through delivered materials and work. The contract for the M4 code; the same JSON rules as M3 apply (numbers come back as floats, keys as Strings).

## 1. Designs (`defs-src/designs.mjs` → `data/defs/designs.json`)
```js
DESIGNS = { <id>: {
  name, footprint: [w, d] (metres), known: "start" | "<concept id>" (M6 adds knowledge; "start" = known from day one),
  stages: [ { name, materials: {item: n}, work_hours, skill } , ... ],   // built in order
  provides: { beds?: n, storage_stacks?: n, workshop?: "sawpit", hearth?: true, drying?: true },
  decay_per_day: number (condition points/day, 0 = no decay),
  model_stages: [asset ids, one per stage + 1 final]  // view: model_stages[i] shows while stage i is under way; the last one is the finished building
  legacy?: { plot: [x, z], style: "house" | ... }      // legacy story buildings only
} }
```
Slice designs (new):

| id | stages (materials · work-hours · skill) | provides | decay/day |
|---|---|---|---|
| `hearth` | Ring of stones (stone 8 · 1 · masonry), Firebed (firewood 6 · 0.5 · masonry) | hearth | 0.5 |
| `lean_to` | Frame (log 2 · 1.5 · carpentry), Roof (plank 8, thatch 0 · 1.5 · carpentry) | beds 2 | 1.0 |
| `longhouse` | Footings (stone 10 · 3 · masonry), Frame (log 6 · 4 · carpentry), Walls (plank 24 · 5 · carpentry), Roof frame (plank 12 · 3 · carpentry), Thatch (thatch 0 → plank 10 · 3 · carpentry) | beds 8 | 0.8 |
| `storage_shed` | Floor (plank 10 · 2 · carpentry), Walls (plank 14 · 2.5 · carpentry), Roof (plank 8 · 2 · carpentry) | storage_stacks 30 | 0.6 |
| `drying_rack` | Posts (log 2 · 1 · carpentry), Rails (plank 4 · 0.5 · carpentry) | drying | 1.0 |
| `sawpit` | Pit (stone 4 · 2 · digging), Trestles (log 2, plank 4 · 2 · carpentry) | workshop sawpit | 0.5 |

There is no `thatch` source until M5 fields, so thatch is replaced by planks in M4; this is noted in the defs.

The legacy story's buildings (`lodge`, `quarry`, `garden`, `cottages`, `den`, `market`, `watchtower`, `sanctum`; `sawmill` is an alias of `sawpit`) become designs with `legacy.plot` (offset from the kingdom centre) and two stages: **Frame** (60% of the converted cost) and **Finish** (40%), at 1 work-hour per 10 units. Legacy cost keys convert with `Game.LEGACY_ITEMS`. Legacy `produce` timers and the fake housing population are **removed**.

## 2. ConstructionSystem (`scripts/sim/systems/construction_system.gd`, cadence 20)
Store `sites`: id → `{design, pos, rot, stage: int, delivered: container id (kind "site", stacks enough for the stage), work: float, condition: float (100 when complete), state: "staked" | "building" | "complete", built_tick}`.
- `stake_site {design, pos, rot}` (actor −1 or 0). It validates that the design is known (`known == "start"` in M4), that the footprint doesn't overlap another site or a stockpile ring (2D rectangle test), and that the spot is walkable (`SimNav`).
- `cancel_site {site}`: delivered materials spill onto the ground.
- `place_complete {design, pos, rot}` (actor 0 only): used by founding (the camp sawpit) and by legacy save migration. It creates a complete building directly. It is never offered to the player.
- **tick:** for each unfinished site, the current stage needs its materials *in the site container*. For every missing unit, keep a `deliver` job (like M3 `supply`, but with the site container as destination). When all materials are there, keep one `build` job (skill = stage skill, tool: carpentry → saw, masonry → pick, digging → pick; bare hands allowed at 0.5 power for masonry and digging). When work ≥ work_hours: consume the stage materials, stage += 1, emit `site_stage {site, stage}`. After the last stage: state `complete`, condition 100, apply `provides`, emit `building_built {site, design}`. The Game bridge re-emits `Events.building_built(design)` for the legacy story.
- **Provides:** `beds` → the building has beds (capacity); `storage_stacks` → creates a stockpile container (kind "stockpile", radius from the footprint, `max_stacks`, label = design name); `workshop` → creates a WorkshopSystem record at the site (the M3 temporary `place_workshop` path is now only used through `place_complete`); `hearth` → `flags.hearth = site id`.
- **Decay and repair:** complete buildings lose `decay_per_day`. Below 60, keep a `repair` job: deliver 10% of the last stage's materials (min 1), then 1 work-hour restores condition to 100. Below 20 the building stops providing (beds and storage still hold items, but nothing new is accepted).
- **Sleep:** CitizenSystem's sleep target is a free bed in a complete building (beds assigned by citizen id order; record `bed: site id`). Without one, they sleep at the camp ring (M2 behaviour). Sleeping in a bed restores rest 25% faster.

## 3. Bridge and legacy removal
- `godot/scripts/story/kingdom.gd` and its plot system are deleted. Its procedural meshes move, **unchanged in look**, to `scripts/view/legacy_building_art.gd` (static builders by style), used only to draw finished legacy designs.
- `Game.kingdom_centre()` replaces `Game.kingdom.centre` (from `Data.raw.kingdom.place`). `Game.design_position(design)` returns the complete or under-construction site of that design, else the legacy plot position (used by story markers, the respawn point and tests).
- Old saves with `state.built` get a `place_complete` for each listed building at its legacy plot, once.
- Story `build` quests complete on `Events.building_built(design)` as before.

## 4. Player
- **B** opens the Stake picker: a small list of known designs plus "Stockpile" (the M1 stake). The selected design shows a ghost (its final model, translucent) in front of the Germ. **R/scroll** rotates, **B/interact** confirms, and **Esc** cancels. The confirm calls `stake_site`.
- The Germ can carry materials and drop them inside a site's footprint: `drop` near a site whose stage needs that item delivers into the site container.

## 5. Tests
`test_construction`: stake a longhouse and step; deliver jobs fill each stage; all 5 stages complete with exactly the stage materials consumed; citizens sleep in it at night; decay below 60 creates a repair job that restores it; storage shed creates a working stockpile; cancel spills materials; determinism and save continuity. `test_story` keeps passing through the new path.

# M3 spec: work and logistics

The contract the M3 code follows. All of it lives in the authoritative simulation (`godot/scripts/sim/`) and never touches the scene tree. Store records are saved as JSON, so after a load every number is a float and every dictionary key is a String: read with `int()` / `float()` and key by `str(id)`.

## 1. SimNav (`scripts/sim/sim_nav.gd`, `class_name SimNav`)
- Loads `res://data/world/meta.json` (half, step, size) and `res://data/world/nav.bin` (0 = blocked, 1 = open, 2 = rough), with the same cell maths as `scripts/world/nav.gd`, into an `AStarGrid2D` (diagonals only when both sides are open; rough cells weight 2).
- `static func shared() -> SimNav`: one lazily built instance (static var). The sim's data is immutable, so it is safe to share.
- `func find_path(from: Vector3, to: Vector3) -> Array` returns `[[x, z], ...]` waypoints, string-pulled, starting after `from` and ending at `to`. If the ends are blocked, snap to the nearest walkable cell within 6 cells. Empty array = no path.
- Paths are deterministic. Citizens store their remaining path in `record.path` (saved) and walk it at people speed. With no path, they walk straight (as in M2).

## 2. Citizen carrying
- Each citizen has a carry container (`kind: "carry"`, `max_stacks: 1`, `owner: citizen id`), created at founding and recorded in `record.carry`. `Items.check_invariants` already covers it.

## 3. JobBoard (`scripts/sim/systems/job_system.gd`, `class_name JobSystem`, cadence 10)
Store `jobs`: id → `{kind, status: "open"|"claimed", claimant: int, priority: float, skill: String, tool: String ("" = none), pos: [x,y,z], item: int, target: int, stage: String, work: float (work-seconds done), work_needed: float, created: int, claimed_at: int, timeout: int ticks}`. Finished jobs are erased (and emit `job_done {id, kind, by}`).

- **Claiming:** a citizen whose utility picks `work` asks `JobSystem.best_job(world, citizen_id)`. The score is priority × (0.5 + skill_level / 20) / (1 + distance / 30). Jobs needing a tool are only claimable if a free tool of that kind sits in a stockpile or the citizen already holds one. Ties go to the lower job id. If no job exists, they fall back to the M2 placeholder work.
- **Timeouts:** a claimed job not finished within `timeout` (default 1 game hour per 20 m of travel plus work time, minimum 1 h) is released: status open, claimant 0, reservations released, and anything carried is dropped on the ground where the citizen stands.
- **Skill XP:** on completion, `skills[skill] += 0.05 × work_hours`, capped at `Defs.skill_max`.

### Job kinds
| kind | created by | steps (`stage`) |
|---|---|---|
| `haul` | JobSystem each run: every unreserved ground item within the settlement radius (40 m) with no open haul job → nearest stockpile with `room_for > 0` | `to_item` → pick up into carry → `to_dest` → `Items.move_to_container(dest)`, overflow to ground |
| `supply` | a workshop whose input lacks its recipe's inputs | `to_item` (stockpile stack, reserved) → `to_dest` (the workshop input container) |
| `fell` | a marked standing tree | `to_tool` (if not holding the tool) → `to_site` → work → done |
| `quarry` | a marked outcrop with `remaining > 0` | as fell, yields stone |
| `craft` | a workshop with inputs present and an active order | `to_tool` → `to_site` → work → outputs spawn on the ground beside the workshop (and become haul jobs) |

Tools: citizens pick up a tool item from a stockpile into a separate one-slot `tool` container (`record.tool_slot`) and keep it until they finish a job that doesn't need it and are near a stockpile, which returns it. Each work-hour costs 1 durability per hour × (1 / power). An item record gains `"wear": float` (worn hours). When wear ≥ durability, the tool breaks: the item is deleted and `tool_broken` is emitted.

Work rate is work-seconds per tick = `Sim.TICK_SECONDS × tool.power × (0.5 + skill / 20)`, where a missing tool gives power 0.35 for felling and quarrying with bare hands; only crude jobs allow that.

## 4. Forestry and quarrying (`scripts/sim/systems/nature_system.gd`, `class_name NatureSystem`, cadence 50)
- At `found_settlement`, the system adopts props from `res://data/world/props.json` within **60 m** of the settlement. Models whose name contains `Tree` or `Pine` (not `DeadTree`) become `trees`. Models starting with `Rock_` become `outcrops`.
  - `trees`: id → `{prop: int (index into props.items), model, pos, state: "standing"|"stump"|"sapling", marked: bool, growth: float, regrow_at: int}`.
  - `outcrops`: id → `{prop, model, pos, remaining: int (30), marked: bool}`.
- Commands: `mark_tree {tree, marked}` and `mark_outcrop {outcrop, marked}` (actor −1 or 0).
- `fell` work needed: 2.5 work-hours. Result: state `stump`, 2 `log` stacks of 1 on the ground beside it (+1 if growth ≥ 1), `tree_felled` emitted. `regrow_at = now + 6 days` → state `sapling` (growth 0.2). Saplings grow +0.1 per day to 1.0 → `standing`.
- `quarry`: 1.5 work-hours per 4 stone (one stack spawn), `remaining -= 4`. At 0 the outcrop is exhausted (stays, unmarked).
- Views hide the legacy prop instance (`World.set_prop_hidden(prop_index, true)`) for every adopted prop and render the sim state with the Brakewood and outcrop models.

## 5. Workshops and recipes (`defs-src/recipes.mjs`, `scripts/sim/systems/workshop_system.gd`)
- Defs `RECIPES`: `{sawpit_planks: {workshop: "sawpit", inputs: {log: 1}, outputs: {plank: 6, firewood: 2}, work_hours: 2, skill: "carpentry", tool: "saw"}, split_firewood: {workshop: "", inputs: {log: 1}, outputs: {firewood: 6}, work_hours: 1, skill: "felling", tool: "axe"}}`. Defs `WORKSHOPS`: `{sawpit: {name, model: "sawpit", input_stacks: 2}}`.
- Store `workshops`: id → `{kind, pos, input: container id, recipe, order: {target_item, target_count}}`.
- `place_workshop {kind, pos}` (actor 0): **temporary in M3**. M4 replaces it with staking and construction. M3 places the camp sawpit at founding (pos = settlement + (6, 0, −4)).
- Orders: the sawpit default order is `plank` until stockpiled planks ≥ 60. With no sawpit at all, `split_firewood` runs at the camp stockpile when firewood < 20 (the hand-splitting fallback).

## 6. Starting supplies
`found_settlement` additionally stocks the camp stores with `axe_iron` ×2, `pick_iron` ×1, `saw_iron` ×1, and `axe_stone` ×1.

## 7. Acceptance checks (tests)
- `test_jobs_hauling`: loose items get hauled into stockpiles; reservations prevent double claims; timeouts release; conservation holds.
- `test_forestry`: mark trees → felled → logs → hauled; tool wear and break; stump → sapling → standing.
- `test_timber_chain`: mark 6 trees and do nothing else; within 3 game days planks are stockpiled (> 0), made from those logs.
- `test_logistics_distance`: identical worlds, but the stockpile is 8 m vs 45 m from the trees; after 1 game day the near world has stored strictly more logs.
- `test_nav`: paths avoid blocked cells and are deterministic.

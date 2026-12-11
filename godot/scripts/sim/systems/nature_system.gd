class_name NatureSystem
extends SimSystem

## M3 forestry and quarrying. Adopts the trees and stone outcrops that stand
## near the settlement into plain-data stores, regrows felled stumps, and keeps
## one fell / quarry job on the board per marked target. Ticks are cheap: prop
## data is loaded once and cached in a static var, because it never changes.

const DT := 50
const ADOPT_RADIUS := 60.0
const REGROW_DAYS := 6
const OUTCROP_REMAINING := 30
const SAPLING_GROWTH := 0.2
const GROWTH_PER_DAY := 0.1
const FELL_WORK_HOURS := 2.5
const QUARRY_WORK_HOURS := 1.5
const JOB_TRAVEL_SLACK := 25.0
const GROWTH_PRECISION := 6

const PROPS_PATH := "res://data/world/props.json"

## The wider forest (docs: "use forest trees for logs"). A baked tree outside
## the adopted ring only becomes a record once something happens to it (marked,
## cut), so the save holds changes, not 9,000 untouched trees. Felled trees of
## every kind leave a permanent stump; new trees only come from planting.
const CUT_REACH := 2.2              ## Ethan must be this close to a trunk's edge to cut it
const PLANT_DAYS := 30.0            ## a planted fastwood sapling is full size in 30 days
const PLANT_SPACING := 2.5          ## from any other tree, stump or sapling
const PLANT_START := 0.0
const GRID := 16.0                  ## spatial cells for baked tree lookups
static var _tree_grid: Dictionary = {}   ## Vector2i cell -> Array[prop index]
static var _grid_built := false

## Parsed props.json, loaded once per process. The world data is immutable.
static var _props_cache: Dictionary = {}
static var _props_loaded: bool = false


func _init() -> void:
	id = "nature"
	cadence = DT


# --- adoption ----------------------------------------------------------------

## Copy every tree and outcrop within radius of centre into the world stores.
## Called at founding, after the settlement flag exists.
static func adopt(world: SimWorld, centre: Vector3, radius: float = ADOPT_RADIUS) -> void:
	var trees := world.store("trees")
	var outcrops := world.store("outcrops")
	if bool(world.flags.get("trees_adopted", false)) or not outcrops.is_empty():
		return
	# Older saves adopted already (a record that is neither a forest tree
	# touched by Ethan nor a planted one); trees cut or marked before the camp
	# existed keep their records.
	var recorded := {}
	for key in trees:
		var t: Dictionary = trees[key]
		if not bool(t.get("wild", false)) and not bool(t.get("planted", false)):
			world.flags["trees_adopted"] = true
			return
		recorded[int(t.get("prop", -1))] = true
	world.flags["trees_adopted"] = true
	var props := _props()
	var models: Array = props.get("models", [])
	var items: Array = props.get("items", [])
	for index in items.size():
		var entry: Variant = items[index]
		if typeof(entry) != TYPE_ARRAY:
			continue
		var values: Array = entry
		if values.size() < 4:
			continue
		var model_index := int(values[0])
		if model_index < 0 or model_index >= models.size():
			continue
		var model := str(models[model_index])
		var at := Vector3(float(values[1]), float(values[2]), float(values[3]))
		if _flat_dist(at, centre) > radius:
			continue
		if _is_tree_model(model):
			if recorded.has(index):
				continue
			var tree_id: int = world.ids.next()
			trees[tree_id] = {
				"prop": index,
				"model": model,
				"pos": Items.arr(at),
				"state": "standing",
				"marked": false,
				"growth": 1.0,
				"regrow_at": 0,
			}
		elif model.begins_with("Rock_"):
			var outcrop_id: int = world.ids.next()
			outcrops[outcrop_id] = {
				"prop": index,
				"model": model,
				"pos": Items.arr(at),
				"remaining": OUTCROP_REMAINING,
				"marked": false,
			}


# --- commands ----------------------------------------------------------------

func register_commands(registry: CommandRegistry) -> void:
	registry.register("mark_tree", _validate_mark_tree, _apply_mark_tree)
	registry.register("mark_wild_tree", _validate_wild, _apply_mark_wild)
	registry.register("cut_tree", _validate_cut, _apply_cut)
	registry.register("plant_tree", _validate_plant, _apply_plant)
	registry.register("mark_outcrop", _validate_mark_outcrop, _apply_mark_outcrop)


func _validate_mark_tree(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != -1 and cmd.actor != 0:
		return "mark_tree is a player or system command"
	var tree_id := int(cmd.args.get("tree", 0))
	var trees := world.store("trees")
	if not trees.has(tree_id):
		return "no such tree"
	if bool(cmd.args.get("marked", false)) \
			and str((trees[tree_id] as Dictionary).get("state", "")) != "standing":
		return "only standing trees can be marked"
	return ""


func _apply_mark_tree(world: SimWorld, cmd: SimCommand) -> void:
	var tree: Dictionary = world.store("trees")[int(cmd.args.get("tree", 0))]
	tree["marked"] = bool(cmd.args.get("marked", false))


func _validate_mark_outcrop(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != -1 and cmd.actor != 0:
		return "mark_outcrop is a player or system command"
	var outcrop_id := int(cmd.args.get("outcrop", 0))
	var outcrops := world.store("outcrops")
	if not outcrops.has(outcrop_id):
		return "no such outcrop"
	if bool(cmd.args.get("marked", false)) \
			and int((outcrops[outcrop_id] as Dictionary).get("remaining", 0)) <= 0:
		return "outcrop is exhausted"
	return ""


func _apply_mark_outcrop(world: SimWorld, cmd: SimCommand) -> void:
	var outcrop: Dictionary = world.store("outcrops")[int(cmd.args.get("outcrop", 0))]
	outcrop["marked"] = bool(cmd.args.get("marked", false))


# --- tick --------------------------------------------------------------------

func tick(world: SimWorld) -> void:
	_regrow(world)
	_sync_jobs(world)


## Saplings grow until they stand. Stumps stay stumps: cutting a tree is a
## permanent change to the valley (only planting brings trees back).
func _regrow(world: SimWorld) -> void:
	var tpd := maxf(1.0, float(world.clock.ticks_per_day))
	var trees := world.store("trees")
	var keys: Array = trees.keys()
	keys.sort()
	for key in keys:
		var tree: Dictionary = trees[key]
		match str(tree.get("state", "standing")):
			"sapling":
				var grown := float(tree.get("growth", 0.0)) + GROWTH_PER_DAY * float(DT) / tpd
				if bool(tree.get("planted", false)):
					# Exactly PLANT_DAYS from planting (no rounding drift).
					grown = float(world.clock.tick - int(tree.get("planted_tick", 0))) / (PLANT_DAYS * tpd)
				if grown >= 1.0:
					world.emit("tree_grown", {"tree": int(key)})
					tree["state"] = "standing"
					tree["growth"] = 1.0
				else:
					tree["growth"] = String.num(grown, GROWTH_PRECISION).to_float()


## Exactly one open-or-claimed fell job per marked standing tree, and one
## quarry job per marked outcrop with stone left. Jobs whose target went
## invalid are dropped.
func _sync_jobs(world: SimWorld) -> void:
	var fell_targets: Dictionary = {}
	var quarry_targets: Dictionary = {}
	var jobs := world.store("jobs")
	var job_keys: Array = jobs.keys()
	job_keys.sort()
	for key in job_keys:
		var job: Dictionary = jobs[key]
		var kind := str(job.get("kind", ""))
		if kind == "fell":
			fell_targets[int(job.get("target", 0))] = int(key)
		elif kind == "quarry":
			quarry_targets[int(job.get("target", 0))] = int(key)

	var trees := world.store("trees")
	var tree_keys: Array = trees.keys()
	tree_keys.sort()
	for key in tree_keys:
		var tree_id := int(key)
		var tree: Dictionary = trees[key]
		var standing := bool(tree.get("marked", false)) \
			and str(tree.get("state", "standing")) == "standing"
		if standing:
			if not fell_targets.has(tree_id):
				_post_fell(world, tree_id, tree)
		elif fell_targets.has(tree_id):
			_drop_job(world, int(fell_targets[tree_id]), "target_invalid")

	var outcrops := world.store("outcrops")
	var rock_keys: Array = outcrops.keys()
	rock_keys.sort()
	for key in rock_keys:
		var outcrop_id := int(key)
		var outcrop: Dictionary = outcrops[key]
		var useful := bool(outcrop.get("marked", false)) \
			and int(outcrop.get("remaining", 0)) > 0
		if useful:
			if not quarry_targets.has(outcrop_id):
				_post_quarry(world, outcrop_id, outcrop)
		elif quarry_targets.has(outcrop_id):
			_drop_job(world, int(quarry_targets[outcrop_id]), "target_invalid")


func _post_fell(world: SimWorld, tree_id: int, tree: Dictionary) -> void:
	var pos := Items.vec(tree.get("pos", []))
	JobSystem.create_job(world, "fell", {
		"pos": pos,
		"target": tree_id,
		"skill": "felling",
		"tool": "axe",
		"stage": "to_tool",
		"work_needed": JobSystem.work_seconds(world, FELL_WORK_HOURS),
		"priority": 1.0,
		"timeout": _timeout_for(world, pos, FELL_WORK_HOURS),
	})


func _post_quarry(world: SimWorld, outcrop_id: int, outcrop: Dictionary) -> void:
	var pos := Items.vec(outcrop.get("pos", []))
	JobSystem.create_job(world, "quarry", {
		"pos": pos,
		"target": outcrop_id,
		"skill": "masonry",
		"tool": "pick",
		"stage": "to_tool",
		"work_needed": JobSystem.work_seconds(world, QUARRY_WORK_HOURS),
		"priority": 1.0,
		"timeout": _timeout_for(world, pos, QUARRY_WORK_HOURS),
	})


func _timeout_for(world: SimWorld, pos: Vector3, work_hours: float) -> int:
	var centre := CitizenSystem.settlement_pos(world)
	return JobSystem._timeout_for(world, JobSystem._flat_dist(centre, pos) + JOB_TRAVEL_SLACK, work_hours)


func _drop_job(world: SimWorld, job_id: int, reason: String) -> void:
	var jobs := world.store("jobs")
	if not jobs.has(job_id):
		return
	var kind := str((jobs[job_id] as Dictionary).get("kind", ""))
	JobSystem.release(world, job_id, reason)
	jobs.erase(job_id)
	world.emit("job_dropped", {"id": job_id, "kind": kind, "reason": reason})


# --- the wider forest: cutting, marking and planting ------------------------------

## The record standing for baked prop `prop`, or 0.
static func record_for_prop(world: SimWorld, prop: int) -> int:
	if prop < 0:
		return 0
	var trees := world.store("trees")
	for key in trees:
		if int((trees[key] as Dictionary).get("prop", -1)) == prop:
			return int(key)
	return 0


## A record for a baked forest tree, made the first time something touches it.
static func adopt_prop(world: SimWorld, prop: int) -> int:
	var existing := record_for_prop(world, prop)
	if existing != 0:
		return existing
	var info := prop_tree(prop)
	if info.is_empty():
		return 0
	var tree_id: int = world.ids.next()
	world.store("trees")[tree_id] = {
		"prop": prop, "model": str(info.model), "pos": Items.arr(info.pos),
		"state": "standing", "marked": false, "growth": 1.0, "regrow_at": 0, "wild": true,
	}
	return tree_id


## {model, pos} of a baked tree prop, or {} when it isn't a tree.
static func prop_tree(prop: int) -> Dictionary:
	var props := _props()
	var items: Array = props.get("items", [])
	var models: Array = props.get("models", [])
	if prop < 0 or prop >= items.size():
		return {}
	var v: Array = items[prop]
	var model := str(models[int(v[0])])
	if not _is_tree_model(model):
		return {}
	return {"model": model, "pos": Vector3(float(v[1]), float(v[2]), float(v[3]))}


## The closest tree that can be cut near pos, as {tree, prop, pos}; {} if none.
## Covers records (camp trees, planted trees, marked forest trees) and the
## untouched baked forest.
static func nearest_cuttable(world: SimWorld, pos: Vector3, max_dist: float) -> Dictionary:
	var best := {}
	var best_d := max_dist
	var claimed := {}
	var trees := world.store("trees")
	var keys: Array = trees.keys()
	keys.sort()
	for key in keys:
		var t: Dictionary = trees[key]
		claimed[int(t.get("prop", -1))] = true
		if str(t.get("state", "")) != "standing":
			continue
		var at := Items.vec(t.get("pos", []))
		var d := _flat_dist(pos, at) - trunk_radius(int(t.get("prop", -1)))
		if d <= best_d:
			best_d = d
			best = {"tree": int(key), "prop": int(t.get("prop", -1)), "pos": at}
	for prop in props_near(pos, max_dist + TRUNK_MAX):
		if claimed.has(prop):
			continue
		var info := prop_tree(prop)
		var d := _flat_dist(pos, info.pos) - trunk_radius(prop)
		if d < best_d:
			best_d = d
			best = {"tree": 0, "prop": prop, "pos": info.pos}
	return best


const TRUNK_MAX := 2.8


## How far a tree's trunk reaches from its centre (big forest trees have thick
## trunks Ethan can't walk into): matches World's trunk collision, plus his body.
static func trunk_radius(prop: int) -> float:
	if prop < 0:
		return 0.6
	var items: Array = _props().get("items", [])
	if prop >= items.size():
		return 0.6
	return minf(TRUNK_MAX, 0.8 * float((items[prop] as Array)[5])) + 0.4


## Baked tree prop indices within radius of pos (spatial grid, built once).
static func props_near(pos: Vector3, radius: float) -> Array[int]:
	_build_grid()
	var out: Array[int] = []
	var c0 := Vector2i(floori((pos.x - radius) / GRID), floori((pos.z - radius) / GRID))
	var c1 := Vector2i(floori((pos.x + radius) / GRID), floori((pos.z + radius) / GRID))
	var items: Array = _props().get("items", [])
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for prop in _tree_grid.get(Vector2i(cx, cz), []):
				var v: Array = items[prop]
				if Vector2(float(v[1]) - pos.x, float(v[3]) - pos.z).length() <= radius:
					out.append(int(prop))
	out.sort()
	return out


static func _build_grid() -> void:
	if _grid_built:
		return
	_grid_built = true
	var props := _props()
	var models: Array = props.get("models", [])
	var items: Array = props.get("items", [])
	for i in items.size():
		var v = items[i]
		if typeof(v) != TYPE_ARRAY or (v as Array).size() < 4:
			continue
		if not _is_tree_model(str(models[int(v[0])])):
			continue
		var cell := Vector2i(floori(float(v[1]) / GRID), floori(float(v[3]) / GRID))
		if not _tree_grid.has(cell):
			_tree_grid[cell] = []
		(_tree_grid[cell] as Array).append(i)


## Logs a tree gives: a full tree 3, a half-grown one 2, a young one 1.
static func logs_for(tree: Dictionary) -> int:
	var g := float(tree.get("growth", 1.0))
	return 3 if g >= 1.0 else (2 if g >= 0.5 else 1)


## Fell a tree for good: a stump stays, logs drop beside it.
static func fell(world: SimWorld, tree_id: int, by: int) -> int:
	var tree: Dictionary = world.store("trees")[tree_id]
	var logs := logs_for(tree)
	tree["state"] = "stump"
	tree["marked"] = false
	tree["growth"] = 0.0
	tree["regrow_at"] = 0
	tree["felled_by"] = by
	var pos := Items.vec(tree.get("pos", []))
	for i in logs:
		var ids := Items.spawn(world, "log", 1, JobSystem._spawn_spot(pos, i))
		# Haulers fetch logs from any tree the village felled (beyond the
		# usual 40 m scan); Ethan's own far-off logs are his to carry.
		if by != -1 or CitizenSystem._flat_dist(pos, CitizenSystem.settlement_pos(world)) <= 70.0:
			for item_id in ids:
				(world.store("items")[item_id] as Dictionary)["fetch"] = true
	world.emit("tree_felled", {"tree": tree_id, "by": by, "logs": logs})
	return logs


func _validate_wild(world: SimWorld, cmd: SimCommand) -> String:
	var prop := int(cmd.args.get("prop", -1))
	if prop_tree(prop).is_empty():
		return "that is not a tree"
	var rec := record_for_prop(world, prop)
	if rec != 0 and str((world.store("trees")[rec] as Dictionary).get("state", "")) != "standing":
		return "only standing trees can be marked"
	return ""


## Mark a forest tree beyond the camp ring for the villagers to fell.
func _apply_mark_wild(world: SimWorld, cmd: SimCommand) -> void:
	var tree_id := adopt_prop(world, int(cmd.args.get("prop", -1)))
	if tree_id != 0:
		(world.store("trees")[tree_id] as Dictionary)["marked"] = bool(cmd.args.get("marked", true))
		world.emit("tree_marked", {"tree": tree_id})


func _validate_cut(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != -1:
		return "cut_tree is a player command"
	var tree_id := int(cmd.args.get("tree", 0))
	var at := Vector3.INF
	var prop_of := int(cmd.args.get("prop", -1))
	if tree_id != 0:
		var t: Dictionary = world.store("trees").get(tree_id, {})
		if t.is_empty():
			return "no such tree"
		if str(t.get("state", "")) != "standing":
			return "that tree is already down"
		at = Items.vec(t.get("pos", []))
		prop_of = int(t.get("prop", -1))
	else:
		var prop := int(cmd.args.get("prop", -1))
		var info := prop_tree(prop)
		if info.is_empty():
			return "that is not a tree"
		var rec := record_for_prop(world, prop)
		if rec != 0 and str((world.store("trees")[rec] as Dictionary).get("state", "")) != "standing":
			return "that tree is already down"
		at = info.pos
	if cmd.args.has("from") and _flat_dist(Items.vec(cmd.args.get("from", [])), at) - trunk_radius(prop_of) > CUT_REACH + 0.5:
		return "too far away"
	return ""


## Ethan cuts a tree down himself.
func _apply_cut(world: SimWorld, cmd: SimCommand) -> void:
	var tree_id := int(cmd.args.get("tree", 0))
	if tree_id == 0:
		tree_id = adopt_prop(world, int(cmd.args.get("prop", -1)))
	fell(world, tree_id, -1)


## Why a fastwood sapling can't go at pos ("" when it can). The terrain test
## (soil, grass or forest floor, not rock, sand, water or a steep slope) is
## the caller's, since the sim has no terrain; this checks what the sim owns.
static func plant_blocked(world: SimWorld, pos: Vector3) -> String:
	var trees := world.store("trees")
	var claimed := {}
	for key in trees:
		var t: Dictionary = trees[key]
		claimed[int(t.get("prop", -1))] = true
		if _flat_dist(pos, Items.vec(t.get("pos", []))) < PLANT_SPACING:
			return "too close to another tree"
	for prop in props_near(pos, PLANT_SPACING):
		if not claimed.has(prop):
			return "too close to another tree"
	if ConstructionSystem.site_at(world, pos) != 0:
		return "something is built here"
	if FarmSystem.field_at(world, pos, 1.0) != 0:
		return "that's a field: crops grow here"
	if Items.stockpile_at(world, pos) != 0:
		return "the stores are here"
	return ""


func _validate_plant(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != -1:
		return "plant_tree is a player command"
	if (cmd.args.get("pos", []) as Array).size() < 3:
		return "no position"
	return plant_blocked(world, Items.vec(cmd.args.get("pos", [])))


func _apply_plant(world: SimWorld, cmd: SimCommand) -> void:
	var tree_id: int = world.ids.next()
	world.store("trees")[tree_id] = {
		"prop": -1, "model": "fastwood", "pos": cmd.args.get("pos", []),
		"state": "sapling", "marked": false, "growth": PLANT_START, "regrow_at": 0,
		"planted": true, "planted_tick": world.clock.tick,
	}
	world.emit("tree_planted", {"tree": tree_id})


# --- queries -----------------------------------------------------------------

## Closest tree in the given state within max_dist, or 0. Ties go to the lower id.
static func nearest_tree(world: SimWorld, pos: Vector3, max_dist: float, state: String = "standing") -> int:
	var best := 0
	var best_dist := float(max_dist)
	var trees := world.store("trees")
	var keys: Array = trees.keys()
	keys.sort()
	for key in keys:
		var tree: Dictionary = trees[key]
		if state != "" and str(tree.get("state", "")) != state:
			continue
		var dist := _flat_dist(pos, Items.vec(tree.get("pos", [])))
		if dist > max_dist:
			continue
		if best == 0 or dist < best_dist:
			best = int(key)
			best_dist = dist
	return best


## Closest outcrop that still holds stone within max_dist, or 0.
static func nearest_outcrop(world: SimWorld, pos: Vector3, max_dist: float) -> int:
	var best := 0
	var best_dist := float(max_dist)
	var outcrops := world.store("outcrops")
	var keys: Array = outcrops.keys()
	keys.sort()
	for key in keys:
		var outcrop: Dictionary = outcrops[key]
		if int(outcrop.get("remaining", 0)) <= 0:
			continue
		var dist := _flat_dist(pos, Items.vec(outcrop.get("pos", [])))
		if dist > max_dist:
			continue
		if best == 0 or dist < best_dist:
			best = int(key)
			best_dist = dist
	return best


## Tree ids within radius, nearest first (ties by id).
static func trees_near(world: SimWorld, pos: Vector3, radius: float) -> Array[int]:
	var found: Array = []
	var trees := world.store("trees")
	var keys: Array = trees.keys()
	keys.sort()
	for key in keys:
		var tree: Dictionary = trees[key]
		var dist := _flat_dist(pos, Items.vec(tree.get("pos", [])))
		if dist <= radius:
			found.append([dist, int(key)])
	found.sort_custom(func(a: Array, b: Array) -> bool:
		if float(a[0]) == float(b[0]):
			return int(a[1]) < int(b[1])
		return float(a[0]) < float(b[0]))
	var out: Array[int] = []
	for entry: Array in found:
		out.append(int(entry[1]))
	return out


# --- helpers -----------------------------------------------------------------

static func _props() -> Dictionary:
	if _props_loaded:
		return _props_cache
	_props_loaded = true
	if FileAccess.file_exists(PROPS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROPS_PATH))
		if typeof(parsed) == TYPE_DICTIONARY:
			_props_cache = parsed
	return _props_cache


static func _is_tree_model(model: String) -> bool:
	if model.contains("DeadTree"):
		return false
	return model.contains("Tree") or model.contains("Pine")


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return sqrt(dx * dx + dz * dz)

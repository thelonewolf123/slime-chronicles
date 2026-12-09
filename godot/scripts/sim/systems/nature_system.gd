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
	if not trees.is_empty() or not outcrops.is_empty():
		return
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


## Stumps become saplings at regrow_at; saplings grow until they stand again.
func _regrow(world: SimWorld) -> void:
	var tpd := maxf(1.0, float(world.clock.ticks_per_day))
	var growth := GROWTH_PER_DAY * float(DT) / tpd
	var now := world.clock.tick
	var trees := world.store("trees")
	var keys: Array = trees.keys()
	keys.sort()
	for key in keys:
		var tree: Dictionary = trees[key]
		match str(tree.get("state", "standing")):
			"stump":
				if now >= int(tree.get("regrow_at", 0)):
					tree["state"] = "sapling"
					tree["growth"] = SAPLING_GROWTH
			"sapling":
				var grown := float(tree.get("growth", 0.0)) + growth
				if grown >= 1.0:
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

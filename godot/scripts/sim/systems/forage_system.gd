class_name ForageSystem
extends SimSystem
## Wild finds (loose stone, deadwood, berry bushes) as part of the saved world.
## Before, they were scenery the Spawner re-created whenever Ethan walked back
## into range, so a taken stone came back: an infinite-stone glitch.
## Now each find is a record in store "forage":
##   {kind, pos, yield: {item_def: count}, regrow_days, taken, regrow_at, by}
## Taken stays taken (stone never comes back; deadwood falls again and bushes
## refruit after some days). Villagers forage them too when the camp is short,
## so a find can be gone because somebody else got there first.

const HOUR := 450
const FORAGE_RADIUS := 130.0      ## how far from camp villagers go foraging (finds keep 50 m+ off the village)
const MAX_OPEN := 2               ## forage jobs on the board at once
const WORK := 3.0                 ## work units to gather one find (~3 s)
const REACH := 1.6
const NEED_U := 0.4               ## firewood / food urgency that sends foragers
const KIND_FOR := {"firewood": "deadwood", "food": "wild_berries", "stone": "stone_chunk"}


func _init() -> void:
	id = "forage"
	cadence = HOUR
	JobSystem.register_step("forage", Callable(self, "_step"))


func register_commands(registry: CommandRegistry) -> void:
	registry.register("forage_seed", Callable(self, "_validate_seed"), Callable(self, "_apply_seed"))
	registry.register("forage_take", Callable(self, "_validate_take"), Callable(self, "_apply_take"))


# --- queries -------------------------------------------------------------------

static func is_taken(world: SimWorld, node_id: int) -> bool:
	var rec: Dictionary = world.store("forage").get(node_id, {})
	return rec.is_empty() or bool(rec.get("taken", false))


## The nearest untaken find of kind within radius of pos that no job targets.
static func nearest(world: SimWorld, kind: String, pos: Vector3, radius: float) -> int:
	var targeted := {}
	for job_id in JobSystem.jobs_of(world, "forage"):
		targeted[int((world.store("jobs")[job_id] as Dictionary).get("target", 0))] = true
	var best := 0
	var best_d := radius
	var store := world.store("forage")
	var keys: Array = store.keys()
	keys.sort()
	for key in keys:
		var rec: Dictionary = store[key]
		if bool(rec.get("taken", false)) or str(rec.get("kind", "")) != kind or targeted.has(int(key)):
			continue
		var p := Items.vec(rec.get("pos", []))
		var d := Vector2(p.x - pos.x, p.z - pos.z).length()
		if d < best_d:
			best_d = d
			best = int(key)
	return best


# --- commands ------------------------------------------------------------------

## The Spawner hands over the world's finds once (new game or an old save).
func _validate_seed(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != 0:
		return "forage_seed is a system command"
	if not world.store("forage").is_empty():
		return "already seeded"
	return ""


func _apply_seed(world: SimWorld, cmd: SimCommand) -> void:
	var store := world.store("forage")
	var i := 1   # 0 means "none" in nearest()
	for node in cmd.args.get("nodes", []):
		var n: Dictionary = node
		store[i] = {
			"kind": str(n.get("kind", "")),
			"pos": n.get("pos", []),
			"yield": n.get("yield", {}),
			"regrow_days": float(n.get("regrow_days", 0.0)),
			"taken": false,
			"regrow_at": 0,
			"by": 0,
		}
		i += 1


func _validate_take(world: SimWorld, cmd: SimCommand) -> String:
	var node_id := int(cmd.args.get("id", -1))
	if not world.store("forage").has(node_id):
		return "nothing here"
	if is_taken(world, node_id):
		return "someone already took it"
	return ""


## Ethan absorbing a find (actor -1); his Devourable drops the yield itself.
func _apply_take(world: SimWorld, cmd: SimCommand) -> void:
	_take(world, int(cmd.args.get("id", -1)), cmd.actor, false)


static func _take(world: SimWorld, node_id: int, by: int, drop_yield: bool) -> void:
	var rec: Dictionary = world.store("forage")[node_id]
	rec["taken"] = true
	rec["by"] = by
	var days := float(rec.get("regrow_days", 0.0))
	rec["regrow_at"] = world.clock.tick + int(days * world.clock.ticks_per_day) if days > 0.0 else -1
	if drop_yield:
		var pos := Items.vec(rec.get("pos", []))
		var yields: Dictionary = rec.get("yield", {})
		var defs: Array = yields.keys()
		defs.sort()
		for def_id in defs:
			for item_id in Items.spawn(world, str(def_id), int(yields[def_id]), pos):
				# Gathered out in the wild: carry it home even beyond the
				# usual haul radius around camp.
				(world.store("items")[item_id] as Dictionary)["fetch"] = true
	world.emit("forage_taken", {"id": node_id, "kind": str(rec.get("kind", "")), "by": by})


# --- tick ----------------------------------------------------------------------

func tick(world: SimWorld) -> void:
	_regrow(world)
	_post_jobs(world)


func _regrow(world: SimWorld) -> void:
	var store := world.store("forage")
	var keys: Array = store.keys()
	keys.sort()
	for key in keys:
		var rec: Dictionary = store[key]
		var at := int(rec.get("regrow_at", 0))
		if bool(rec.get("taken", false)) and at > 0 and world.clock.tick >= at:
			rec["taken"] = false
			rec["regrow_at"] = 0
			rec["by"] = 0
			world.emit("forage_regrown", {"id": int(key), "kind": str(rec.get("kind", ""))})


## When the camp runs short, villagers go out and gather what lies nearby.
func _post_jobs(world: SimWorld) -> void:
	if world.store("forage").is_empty() or world.flags.get("settlement", {}).is_empty():
		return
	var v := VillageSystem.state(world)
	if not bool(v.get("autonomy", false)):
		return
	var hour := world.clock.hour()
	if hour < 7 or hour >= 18:
		return
	var open := JobSystem.jobs_of(world, "forage").size()
	if open >= MAX_OPEN:
		return
	var wants: Array[String] = []
	var needs := VillageSystem.needs(world)
	for need in ["firewood", "food"]:
		if float((needs.get(need, {}) as Dictionary).get("u", 0.0)) >= NEED_U:
			wants.append(need)
	var totals := Items.stockpile_totals(world)
	var stone_short := 0
	for key in world.store("sites"):
		stone_short += int(ConstructionSystem.site_needs(world, int(key)).get("stone", 0))
	if stone_short > int(totals.get("stone", 0)):
		wants.append("stone")
	var centre := CitizenSystem.settlement_pos(world)
	for want in wants:
		if open >= MAX_OPEN:
			return
		var node := nearest(world, str(KIND_FOR[want]), centre, FORAGE_RADIUS)
		if node == 0:
			continue
		var rec: Dictionary = world.store("forage")[node]
		var pos := Items.vec(rec.get("pos", []))
		JobSystem.create_job(world, "forage", {
			"pos": pos,
			"target": node,
			"stage": "to_site",
			"skill": "hauling",
			"priority": 1.05,
			"work_needed": WORK,
		})
		open += 1


# --- the job -------------------------------------------------------------------

func _step(world: SimWorld, job_id: int, job: Dictionary, _citizen_id: int, record: Dictionary) -> void:
	var node_id := int(job.get("target", 0))
	if is_taken(world, node_id):
		JobSystem.complete(world, job_id)   # somebody (Ethan?) beat them to it
		return
	var pos := Items.vec((world.store("forage")[node_id] as Dictionary).get("pos", []))
	var here := Items.vec(record.get("pos", []))
	if Vector2(pos.x - here.x, pos.z - here.z).length() > REACH:
		job["stage"] = "to_site"
		JobSystem._walk_to(world, record, pos)
		return
	job["stage"] = "work"
	job["work"] = float(job.get("work", 0.0)) + float(JobSystem.DT) * 0.1
	if float(job.get("work", 0.0)) < WORK:
		return
	_take(world, node_id, int(job.get("claimant", 0)), true)
	JobSystem.complete(world, job_id)

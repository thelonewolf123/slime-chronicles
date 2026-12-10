class_name JobSystem
extends SimSystem

## M3 job board. Owns the world's "jobs" store and the generic claim / work /
## complete lifecycle. New job kinds plug in by adding a step Callable to
## _step_dispatch (and, if the board creates them itself, a creation pass).
##
## All state is plain data in the world stores, so a saved world resumes
## exactly where it left off.

const DT := 10
const SCAN_RADIUS := 40.0
const REACH := 1.6
const WALK_TARGET_SLACK := 0.75
const DEFAULT_TIMEOUT_HOURS := 1.0
const HOURS_PER_20M := 1.0
const SITE_REACH := 1.5
const RETURN_RADIUS := 4.0
## Baseline work per tick (power 1, skill 0): TICK_SECONDS × (0.5 + 0 / 20).
const BASELINE_WORK_PER_TICK := 0.05
const FELL_LOGS := 2
const FELL_LOGS_GROWN := 3
const QUARRY_STONE := 4
const REGROW_DAYS := 6
const WEAR_PRECISION := 6

## kind -> Callable(world, job_id, job, citizen_id, citizen_record)
var _step_dispatch: Dictionary = {}

## Job kinds owned by other systems (farming, ...): kind -> Callable with the
## same signature. Systems register in their _init so this file stays small.
static var _external_steps: Dictionary = {}


static func register_step(kind: String, step: Callable) -> void:
	_external_steps[kind] = step


func _init() -> void:
	id = "jobs"
	cadence = DT
	_step_dispatch = {
		"haul": Callable(self, "_step_haul"),
		"fell": Callable(self, "_step_nature"),
		"quarry": Callable(self, "_step_nature"),
		"supply": Callable(self, "_step_supply"),
		"craft": Callable(self, "_step_craft"),
		"deliver": Callable(self, "_step_deliver"),
		"build": Callable(self, "_step_build"),
		"repair": Callable(self, "_step_repair"),
	}


func tick(world: SimWorld) -> void:
	_prune_orphans(world)
	_check_timeouts(world)
	_scan_hauls(world)
	_return_idle_tools(world)
	_drive(world)


## Open jobs that point at an item which no longer exists (eaten, consumed,
## merged into another stack) can never be claimed, and the owning system will
## not post a replacement while they exist. Drop them so it re-posts.
func _prune_orphans(world: SimWorld) -> void:
	var jobs := world.store("jobs")
	var items := world.store("items")
	var dead: Array[int] = []
	for key in jobs:
		var job: Dictionary = jobs[key]
		if str(job.get("status", "open")) != "open":
			continue
		var item := int(job.get("item", 0))
		if item == 0:
			continue
		if not items.has(item):
			dead.append(int(key))
			continue
		var holder := int((items[item] as Dictionary).get("reserved", 0))
		if holder != 0 and holder != int(key):
			dead.append(int(key))   # reserved by another job: never claimable
	dead.sort()
	for job_id in dead:
		jobs.erase(job_id)
		world.emit("job_dropped", {"id": job_id, "reason": "item gone"})


# --- public helpers ----------------------------------------------------------

## Add a job to the board and return its id. fields mirrors the record fields:
## priority, skill, tool, pos, item, target, stage, work_needed, timeout.
static func create_job(world: SimWorld, kind: String, fields: Dictionary) -> int:
	var pos := Items.vec(fields.get("pos", []))
	if pos == Vector3.ZERO:
		pos = Items.slot_position(world, int(fields.get("item", 0)))
	var id: int = world.ids.next()
	var record: Dictionary = {
		"kind": kind,
		"status": "open",
		"claimant": 0,
		"priority": float(fields.get("priority", 1.0)),
		"skill": str(fields.get("skill", "")),
		"tool": str(fields.get("tool", "")),
		"pos": Items.arr(pos),
		"item": int(fields.get("item", 0)),
		"def": str(fields.get("def", "")),
		"target": int(fields.get("target", 0)),
		"stage": str(fields.get("stage", "to_item")),
		"index": int(fields.get("index", 0)),
		"work": float(fields.get("work", 0.0)),
		"work_needed": float(fields.get("work_needed", 0.0)),
		"created": world.clock.tick,
		"claimed_at": 0,
		"timeout": int(fields.get("timeout", 0)),
	}
	if int(record["timeout"]) <= 0:
		record["timeout"] = _default_timeout(world, pos, pos, 0.0)
	# Kind-specific data (a farm job's tiles, ...) rides along unchanged.
	for key in fields:
		if not record.has(key):
			record[key] = fields[key]
	world.store("jobs")[id] = record
	world.emit("job_created", {"id": id, "kind": kind})
	return id


## Ids of jobs of one kind, ascending.
static func jobs_of(world: SimWorld, kind: String) -> Array[int]:
	var out: Array[int] = []
	var jobs := world.store("jobs")
	for key in jobs:
		var record: Dictionary = jobs[key]
		if str(record.get("kind", "")) == kind:
			out.append(int(key))
	out.sort()
	return out


## The best open job for the citizen, or 0 when none can be claimed.
## Like best_job, but only jobs within radius of pos (a gathering party works
## where Ethan is).
static func best_job_near(world: SimWorld, citizen_id: int, pos: Vector3, radius: float) -> int:
	var best := 0
	var best_dist := radius
	var jobs := world.store("jobs")
	var keys: Array = jobs.keys()
	keys.sort()
	for key in keys:
		var job: Dictionary = jobs[key]
		if str(job.get("status", "open")) != "open" or not _reserved_ok(job, citizen_id):
			continue
		var tool_kind := str(job.get("tool", ""))
		if tool_kind != "" and not _tool_available(world, citizen_id, tool_kind) and not _bare_hands_ok(world, job):
			continue
		var item := int(job.get("item", 0))
		if item != 0 and not _item_reservable(world, item):
			continue
		var d := _flat_dist(pos, Items.vec(job.get("pos", [])))
		if d < best_dist:
			best_dist = d
			best = int(key)
	return best


static func best_job(world: SimWorld, citizen_id: int) -> int:
	var citizens := world.store("citizens")
	if not citizens.has(citizen_id):
		return 0
	var record: Dictionary = citizens[citizen_id]
	var pos := Items.vec(record.get("pos", []))
	var skills: Dictionary = record.get("skills", {})
	var jobs := world.store("jobs")
	var keys: Array = jobs.keys()
	keys.sort()
	var best := 0
	var best_score := -INF
	for key in keys:
		var job: Dictionary = jobs[key]
		if str(job.get("status", "open")) != "open":
			continue
		if not _reserved_ok(job, citizen_id):
			continue
		var tool_kind := str(job.get("tool", ""))
		if tool_kind != "" and not _tool_available(world, citizen_id, tool_kind) \
				and not _bare_hands_ok(world, job):
			continue
		var item := int(job.get("item", 0))
		if item != 0 and not _item_reservable(world, item):
			continue
		var level := float(skills.get(str(job.get("skill", "")), 0.0))
		var distance := _flat_dist(pos, Items.vec(job.get("pos", [])))
		var score := float(job.get("priority", 1.0)) * (0.5 + level / 20.0) / (1.0 + distance / 30.0)
		if score > best_score:
			best_score = score
			best = int(key)
	return best


## A job reserved for one citizen (a lesson's teacher or student) is only
## claimable by them.
static func _reserved_ok(job: Dictionary, citizen_id: int) -> bool:
	var reserved := int(job.get("reserved_for", 0))
	return reserved == 0 or reserved == citizen_id


## Claim a job for a citizen. Returns false when it is no longer claimable.
static func claim(world: SimWorld, job_id: int, citizen_id: int) -> bool:
	var jobs := world.store("jobs")
	var citizens := world.store("citizens")
	if not jobs.has(job_id) or not citizens.has(citizen_id):
		return false
	var job: Dictionary = jobs[job_id]
	if str(job.get("status", "open")) != "open":
		return false
	if not _reserved_ok(job, citizen_id):
		return false
	var tool_kind := str(job.get("tool", ""))
	if tool_kind != "" and not _tool_available(world, citizen_id, tool_kind) \
			and not _bare_hands_ok(world, job):
		return false
	var item := int(job.get("item", 0))
	if item != 0 and not Items.reserve(world, item, job_id):
		return false
	job["status"] = "claimed"
	job["claimant"] = citizen_id
	job["claimed_at"] = world.clock.tick
	(citizens[citizen_id] as Dictionary)["job"] = job_id
	return true


## Give a claimed job back: reopen it, release reservations and drop anything
## the claimant is carrying for it where they stand.
static func release(world: SimWorld, job_id: int, reason: String) -> void:
	var jobs := world.store("jobs")
	if not jobs.has(job_id):
		return
	var job: Dictionary = jobs[job_id]
	var citizen_id := int(job.get("claimant", 0))
	var item := int(job.get("item", 0))
	if item != 0:
		Items.release(world, item)
	if citizen_id != 0:
		var citizens := world.store("citizens")
		if citizens.has(citizen_id):
			var record: Dictionary = citizens[citizen_id]
			var carry := int(record.get("carry", 0))
			var pos := Items.vec(record.get("pos", []))
			if item != 0 and _in_container(world, item, carry):
				Items.move_to_ground(world, item, pos)
				# The item is loose again; the next claimant must collect it.
				job["stage"] = "to_item"
				job["pos"] = Items.arr(pos)
			record["job"] = 0
			record["target"] = []
			record["path"] = []
			record["activity"] = "idle"
			if str(record.get("status", "present")) == "present":
				world.emit("citizen_activity", {"id": citizen_id, "activity": "idle"})
	job["status"] = "open"
	job["claimant"] = 0
	job["claimed_at"] = 0
	world.emit("job_released", {"id": job_id, "reason": reason})


## Finish a job: award skill XP, erase it and announce it.
static func complete(world: SimWorld, job_id: int) -> void:
	var jobs := world.store("jobs")
	if not jobs.has(job_id):
		return
	var job: Dictionary = jobs[job_id]
	var kind := str(job.get("kind", ""))
	var citizen_id := int(job.get("claimant", 0))
	var item := int(job.get("item", 0))
	if item != 0:
		Items.release(world, item)
	if citizen_id != 0:
		_award_xp(world, citizen_id, str(job.get("skill", "")), float(job.get("work", 0.0)))
		var citizens := world.store("citizens")
		if citizens.has(citizen_id):
			var record: Dictionary = citizens[citizen_id]
			record["job"] = 0
			record["target"] = []
			record["path"] = []
			record["activity"] = "idle"
			_return_tool_if_near_stockpile(world, record, str(job.get("tool", "")))
			if str(record.get("status", "present")) == "present":
				world.emit("citizen_activity", {"id": citizen_id, "activity": "idle"})
	jobs.erase(job_id)
	world.emit("job_done", {"id": job_id, "kind": kind, "by": citizen_id})


## "" when the citizen holds a tool of the kind, "fetching" after starting to
## walk to a reserved stockpile tool, "none" when no such tool exists.
static func ensure_tool(world: SimWorld, citizen_id: int, tool_kind: String) -> String:
	var citizens := world.store("citizens")
	if not citizens.has(citizen_id):
		return "none"
	var record: Dictionary = citizens[citizen_id]
	CitizenSystem.ensure_containers(world, record, citizen_id)
	if _holds_tool(world, record, tool_kind):
		return ""
	if _fetch_tool(world, record, citizen_id, tool_kind):
		return "fetching"
	if _holds_tool(world, record, tool_kind):
		return ""
	# Drop a stale fetch left over from an older target.
	var fetch := int(record.get("tool_fetch", 0))
	if fetch != 0:
		Items.release(world, fetch)
		record["tool_fetch"] = 0
	var tool_item := _nearest_stockpiled_tool(world, record, tool_kind)
	if tool_item == 0:
		return "none"
	if not Items.reserve(world, tool_item, citizen_id):
		return "none"
	record["tool_fetch"] = tool_item
	_walk_to(world, record, Items.slot_position(world, tool_item))
	return "fetching"


## Work-seconds per tick: TICK_SECONDS × power × (0.5 + skill / 20).
static func work_rate(world: SimWorld, citizen_id: int, skill: String, tool_kind: String, bare_hands_ok: bool, bare_power := 0.35) -> float:
	var power := 0.0
	var tool := _held_tool_of_kind(world, citizen_id, tool_kind)
	if not tool.is_empty():
		power = float((tool.get("tool", {}) as Dictionary).get("power", 1.0))
	elif bare_hands_ok:
		power = bare_power
	var level := skill_level(world, citizen_id, skill)
	return Sim.TICK_SECONDS * power * (0.5 + level / 20.0)


## Work-seconds in one nominal work-hour: one game hour of baseline effort
## (power 1, skill 0), so it lines up with work_rate's per-tick work-seconds.
static func work_seconds_per_hour(world: SimWorld) -> float:
	return float(world.clock.ticks_per_day) / 24.0 * BASELINE_WORK_PER_TICK


## Convert a nominal number of work-hours into work_seconds units for the
## work_needed field, so a job takes the same game time it claims.
static func work_seconds(world: SimWorld, hours: float) -> float:
	return float(hours) * work_seconds_per_hour(world)


## Worn hours: one durability per work-hour × (1 / power). At durability the
## tool is destroyed and tool_broken is emitted.
static func add_wear(world: SimWorld, citizen_id: int, hours: float) -> void:
	var tool := _held_tool(world, citizen_id)
	if tool.is_empty():
		return
	var item_id := int(tool.get("item", 0))
	var items := world.store("items")
	if not items.has(item_id):
		return
	var record: Dictionary = items[item_id]
	var def_id := str(record.get("def", ""))
	var tool_def: Dictionary = tool.get("tool", {})
	var power := maxf(0.001, float(tool_def.get("power", 1.0)))
	var wear := float(record.get("wear", 0.0)) + float(hours) / power
	# Quantise so a saved world (JSON keeps ~14 significant digits) resumes
	# with the exact same wear and the craft/fell chain stays deterministic.
	wear = String.num(wear, WEAR_PRECISION).to_float()
	record["wear"] = wear
	if wear < float(tool_def.get("durability", INF)):
		return
	items.erase(item_id)
	world.emit("tool_broken", {"id": item_id, "def": def_id, "by": citizen_id})


static func skill_level(world: SimWorld, citizen_id: int, skill: String) -> float:
	var citizens := world.store("citizens")
	if not citizens.has(citizen_id) or skill == "":
		return 0.0
	var skills: Dictionary = (citizens[citizen_id] as Dictionary).get("skills", {})
	return float(skills.get(skill, 0.0))


# --- tick passes -------------------------------------------------------------

func _check_timeouts(world: SimWorld) -> void:
	var jobs := world.store("jobs")
	var keys: Array = jobs.keys()
	keys.sort()
	for key in keys:
		var job: Dictionary = jobs[key]
		if str(job.get("status", "open")) != "claimed":
			continue
		var claimed_at := int(job.get("claimed_at", 0))
		if world.clock.tick - claimed_at >= int(job.get("timeout", 0)):
			release(world, int(key), "timeout")


func _scan_hauls(world: SimWorld) -> void:
	var settlement: Dictionary = world.flags.get("settlement", {})
	if settlement.is_empty():
		return
	var centre := Items.vec(settlement.get("pos", []))
	var stockpiles := Items.stockpiles(world)
	if stockpiles.is_empty():
		return
	var items := world.store("items")
	var referenced := _haul_items(world)
	var keys: Array = items.keys()
	keys.sort()
	for key in keys:
		var item_id := int(key)
		var item: Dictionary = items[key]
		if str(item.get("loc", "")) != "ground":
			continue
		if int(item.get("reserved", 0)) != 0:
			continue
		if referenced.has(item_id):
			continue
		var pos := Items.vec(item.get("pos", []))
		# Items near a gathering party count too: the party carries them home.
		var near_party := not VillageSystem.party(world).is_empty() \
			and _flat_dist(pos, VillageSystem.party_pos(world)) <= VillageSystem.PARTY_RADIUS
		# Foraged out in the wild (ForageSystem): fetch it from any distance.
		if _flat_dist(pos, centre) > SCAN_RADIUS and not near_party and not bool(item.get("fetch", false)):
			continue
		var def_id := str(item.get("def", ""))
		var dest := _nearest_stockpile(world, pos, def_id)
		if dest == 0:
			continue
		var dest_pos := _container_pos(world, dest)
		var travel := _flat_dist(centre, pos) + _flat_dist(pos, dest_pos)
		var timeout := _timeout_for(world, travel, 0.0)
		create_job(world, "haul", {
			"pos": pos,
			"item": item_id,
			"target": dest,
			"stage": "to_item",
			"skill": "hauling",
			"priority": 1.0,
			"timeout": timeout,
		})
		referenced[item_id] = true


## Idle citizens (no job) who stand near a stockpile give back any held tool:
## nothing they can claim next needs it right now, and a borrowed axe should
## not travel forever.
func _return_idle_tools(world: SimWorld) -> void:
	var citizens := world.store("citizens")
	var ids := CitizenSystem.present(world)
	for citizen_id in ids:
		var record: Dictionary = citizens[citizen_id]
		if int(record.get("job", 0)) != 0:
			continue
		_return_tool_if_near_stockpile(world, record, "")


func _drive(world: SimWorld) -> void:
	var jobs := world.store("jobs")
	var citizens := world.store("citizens")
	var keys: Array = jobs.keys()
	keys.sort()
	for key in keys:
		# A step can finish another job (a lesson ends both partners' jobs).
		if not jobs.has(key):
			continue
		var job: Dictionary = jobs[key]
		if str(job.get("status", "open")) != "claimed":
			continue
		var citizen_id := int(job.get("claimant", 0))
		if not citizens.has(citizen_id):
			release(world, int(key), "claimant_gone")
			continue
		var record: Dictionary = citizens[citizen_id]
		if str(record.get("status", "present")) != "present":
			release(world, int(key), "claimant_gone")
			continue
		var kind := str(job.get("kind", ""))
		var step: Callable = _step_dispatch.get(kind, _external_steps.get(kind, Callable()))
		if step.is_valid():
			step.call(world, int(key), job, citizen_id, record)


# --- haul --------------------------------------------------------------------

func _step_haul(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	match str(job.get("stage", "to_item")):
		"to_item":
			_haul_to_item(world, job_id, job, citizen_id, record)
		"to_dest":
			_haul_to_dest(world, job_id, job, citizen_id, record)
		_:
			release(world, job_id, "bad_stage")


func _haul_to_item(world: SimWorld, job_id: int, job: Dictionary, _citizen_id: int, record: Dictionary) -> void:
	var items := world.store("items")
	var item_id := int(job.get("item", 0))
	if not items.has(item_id):
		release(world, job_id, "item_gone")
		return
	var pos := Items.slot_position(world, item_id)
	if _flat_dist(Items.vec(record.get("pos", [])), pos) > REACH:
		_walk_to(world, record, pos)
		return

	var carry := int(record.get("carry", 0))
	var def_id := str((items[item_id] as Dictionary).get("def", ""))
	if carry == 0 or Items.room_for(world, carry, def_id) <= 0:
		release(world, job_id, "hands_full")
		return
	Items.move_to_container(world, item_id, carry)
	Items.release(world, item_id)
	var carried := 0
	for id in Items.stacks_in(world, carry):
		if str((items[id] as Dictionary).get("def", "")) == def_id:
			carried = id
	if carried == 0:
		release(world, job_id, "pickup_failed")
		return
	Items.release(world, carried)
	job["item"] = carried
	job["stage"] = "to_dest"
	job["pos"] = Items.arr(Items.slot_position(world, carried))
	_walk_to(world, record, _container_pos(world, int(job.get("target", 0))))


func _haul_to_dest(world: SimWorld, job_id: int, job: Dictionary, _citizen_id: int, record: Dictionary) -> void:
	var items := world.store("items")
	var item_id := int(job.get("item", 0))
	if not items.has(item_id):
		complete(world, job_id)
		return
	var def_id := str((items[item_id] as Dictionary).get("def", ""))
	var dest := int(job.get("target", 0))
	var containers := world.store("containers")
	if not containers.has(dest) or Items.room_for(world, dest, def_id) <= 0:
		var elsewhere := _nearest_stockpile(world, Items.vec(record.get("pos", [])), def_id)
		if elsewhere != 0 and elsewhere != dest:
			job["target"] = elsewhere
			_walk_to(world, record, _container_pos(world, elsewhere))
			return
		if not containers.has(dest):
			Items.move_to_ground(world, item_id, Items.vec(record.get("pos", [])))
			complete(world, job_id)
			return

	var dest_pos := _container_pos(world, dest)
	if _flat_dist(Items.vec(record.get("pos", [])), dest_pos) > REACH + _container_radius(world, dest):
		_walk_to(world, record, dest_pos)
		return

	Items.move_to_container(world, item_id, dest)
	if items.has(item_id):
		# Overflow (or a full container) spills where the citizen stands.
		Items.move_to_ground(world, item_id, Items.vec(record.get("pos", [])))
	complete(world, job_id)


# --- supply -------------------------------------------------------------------

## Carries one recipe input unit from a stockpile stack into a workshop's input
## container. The stockpile stack is reserved by the job while it is in flight.
func _step_supply(world: SimWorld, job_id: int, job: Dictionary, _citizen_id: int, record: Dictionary) -> void:
	match str(job.get("stage", "to_item")):
		"to_item":
			_supply_to_item(world, job_id, job, record)
		"to_dest":
			_supply_to_dest(world, job_id, job, record)
		_:
			release(world, job_id, "bad_stage")


func _supply_to_item(world: SimWorld, job_id: int, job: Dictionary, record: Dictionary) -> void:
	var items := world.store("items")
	var item_id := int(job.get("item", 0))
	if not items.has(item_id):
		release(world, job_id, "item_gone")
		return
	if _workshop_input(world, int(job.get("target", 0))) == 0:
		release(world, job_id, "target_invalid")
		return
	var pos := Items.slot_position(world, item_id)
	if _flat_dist(Items.vec(record.get("pos", [])), pos) > REACH:
		_walk_to(world, record, pos)
		return
	var carry := int(record.get("carry", 0))
	var def_id := str((items[item_id] as Dictionary).get("def", ""))
	if carry == 0 or Items.room_for(world, carry, def_id) <= 0:
		release(world, job_id, "hands_full")
		return
	if Items.move_to_container(world, item_id, carry, 1) <= 0:
		release(world, job_id, "pickup_failed")
		return
	Items.release(world, item_id)
	var carried := 0
	for id in Items.stacks_in(world, carry):
		if str((items[id] as Dictionary).get("def", "")) == def_id:
			carried = id
	if carried == 0:
		release(world, job_id, "pickup_failed")
		return
	Items.release(world, carried)
	job["item"] = carried
	job["stage"] = "to_dest"
	job["pos"] = Items.arr(Items.slot_position(world, carried))
	_walk_to(world, record, _workshop_pos(world, int(job.get("target", 0))))


func _supply_to_dest(world: SimWorld, job_id: int, job: Dictionary, record: Dictionary) -> void:
	var items := world.store("items")
	var item_id := int(job.get("item", 0))
	if not items.has(item_id):
		complete(world, job_id)
		return
	var dest := _workshop_input(world, int(job.get("target", 0)))
	if dest == 0 or not world.store("containers").has(dest):
		Items.move_to_ground(world, item_id, Items.vec(record.get("pos", [])))
		complete(world, job_id)
		return
	if _flat_dist(Items.vec(record.get("pos", [])), _workshop_pos(world, int(job.get("target", 0)))) > REACH + SITE_REACH:
		_walk_to(world, record, _workshop_pos(world, int(job.get("target", 0))))
		return
	Items.move_to_container(world, item_id, dest)
	if items.has(item_id):
		# Overflow spills where the citizen stands; the next craft will find it.
		Items.move_to_ground(world, item_id, Items.vec(record.get("pos", [])))
	complete(world, job_id)


## The input container of a workshop, or 0 when the workshop is gone (or the id
## is the hand-work pseudo workshop).
static func _workshop_input(world: SimWorld, workshop_id: int) -> int:
	if workshop_id == 0:
		return 0
	var workshops := world.store("workshops")
	if not workshops.has(workshop_id):
		return 0
	return int((workshops[workshop_id] as Dictionary).get("input", 0))


static func _workshop_pos(world: SimWorld, workshop_id: int) -> Vector3:
	if workshop_id == 0:
		return CitizenSystem.settlement_pos(world)
	var workshops := world.store("workshops")
	if not workshops.has(workshop_id):
		return Vector3.ZERO
	return Items.vec((workshops[workshop_id] as Dictionary).get("pos", []))


# --- craft --------------------------------------------------------------------

## Works a recipe at a workshop (target != 0) or by hand at the camp stores
## (target 0). Inputs are consumed and outputs spawn on the ground beside the
## site; the existing haul jobs then carry them into a stockpile.
func _step_craft(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	match str(job.get("stage", "to_tool")):
		"to_tool":
			_craft_to_tool(world, job_id, job, citizen_id, record)
		"to_site":
			_craft_to_site(world, job_id, job, citizen_id, record)
		"work":
			_craft_work(world, job_id, job, citizen_id, record)
		_:
			release(world, job_id, "bad_stage")


func _craft_to_tool(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	if WorkshopSystem.recipe_of(world, int(job.get("target", 0))) == "":
		release(world, job_id, "target_invalid")
		return
	var tool_kind := str(job.get("tool", ""))
	var status := "" if tool_kind == "" else ensure_tool(world, citizen_id, tool_kind)
	if status == "fetching":
		return
	if status == "none":
		if _any_tool_exists(world, tool_kind):
			return   # Busy; wait for it rather than crafting bare-handed.
		release(world, job_id, "no_tool")
		return
	job["stage"] = "to_site"
	_craft_to_site(world, job_id, job, citizen_id, record)


func _craft_to_site(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	if WorkshopSystem.recipe_of(world, int(job.get("target", 0))) == "":
		release(world, job_id, "target_invalid")
		return
	var site := _workshop_pos(world, int(job.get("target", 0)))
	if _flat_dist(Items.vec(record.get("pos", [])), site) > _work_reach(world, site, record):
		_walk_to(world, record, site)
		return
	job["stage"] = "work"
	job["pos"] = Items.arr(site)
	_craft_work(world, job_id, job, citizen_id, record)


func _craft_work(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var workshop_id := int(job.get("target", 0))
	var recipe_id := WorkshopSystem.recipe_of(world, workshop_id)
	if recipe_id == "":
		release(world, job_id, "target_invalid")
		return
	var recipe: Dictionary = Defs.recipes.get(recipe_id, {})
	var site := _workshop_pos(world, workshop_id)
	if _flat_dist(Items.vec(record.get("pos", [])), site) > _work_reach(world, site, record) + 0.2:
		job["stage"] = "to_site"
		return
	# Inputs can only vanish through outside interference; drop the job so the
	# workshop can restock instead of hammering on an empty bench.
	if not _craft_has_inputs(world, workshop_id, recipe):
		release(world, job_id, "inputs_gone")
		return

	var skill := str(job.get("skill", ""))
	var tool_kind := str(job.get("tool", ""))
	var rate := work_rate(world, citizen_id, skill, tool_kind, false)
	if tool_kind == "":
		# Hand work (cooking, hanging meat): full power, no tool to wear.
		rate = Sim.TICK_SECONDS * (0.5 + skill_level(world, citizen_id, skill) / 20.0)
	var step := rate * float(DT)
	job["work"] = float(job.get("work", 0.0)) + step
	if tool_kind != "":
		add_wear(world, citizen_id, step / work_seconds_per_hour(world))
	if float(job.get("work", 0.0)) < _work_needed(job):
		return
	if not WorkshopSystem.take_inputs(world, workshop_id, recipe):
		release(world, job_id, "inputs_gone")
		return
	if not WorkshopSystem.start_curing(world, workshop_id, recipe_id):
		_craft_spawn_outputs(world, site, recipe)
	world.emit("crafted", {"recipe": recipe_id, "workshop": workshop_id, "by": citizen_id})
	complete(world, job_id)


## Outputs appear on the ground in a small ring beside the site, one stack per
## output def, so existing haul jobs carry them away.
func _craft_spawn_outputs(world: SimWorld, site: Vector3, recipe: Dictionary) -> void:
	var outputs: Dictionary = recipe.get("outputs", {})
	var ids: Array = outputs.keys()
	ids.sort()
	var index := 0
	for key in ids:
		var count := int(outputs[key])
		var per := Items.stack_max(str(key))
		var remaining := count
		while remaining > 0:
			var n := mini(per, remaining)
			Items.spawn(world, str(key), n, _spawn_spot(site, index))
			remaining -= n
			index += 1


static func _craft_has_inputs(world: SimWorld, workshop_id: int, recipe: Dictionary) -> bool:
	var inputs: Dictionary = recipe.get("inputs", {})
	if workshop_id == 0:
		var ids: Array = inputs.keys()
		ids.sort()
		for key in ids:
			if not _stockpiled_unreserved(world, str(key), int(inputs[key])):
				return false
		return true
	var container := _workshop_input(world, workshop_id)
	if container == 0 or not world.store("containers").has(container):
		return false
	return WorkshopSystem._missing_inputs(world, container, inputs).is_empty()


static func _stockpiled_unreserved(world: SimWorld, def_id: String, count: int) -> bool:
	var total := 0
	var items := world.store("items")
	for container_id in Items.stockpiles(world):
		for item_id in Items.stacks_in(world, container_id):
			var record: Dictionary = items[item_id]
			if str(record.get("def", "")) != def_id or int(record.get("reserved", 0)) != 0:
				continue
			total += int(record.get("count", 0))
	return total >= count


# --- deliver (construction materials) ----------------------------------------

## Carries building materials from a stockpile stack into a construction site's
## container. Like supply, but targeted at a "sites" record. One job carries as
## many units as the hands hold and the current stage still needs.
func _step_deliver(world: SimWorld, job_id: int, job: Dictionary, _citizen_id: int, record: Dictionary) -> void:
	match str(job.get("stage", "to_item")):
		"to_item":
			_deliver_to_item(world, job_id, job, record)
		"to_dest":
			_deliver_to_dest(world, job_id, job, record)
		_:
			release(world, job_id, "bad_stage")


func _deliver_to_item(world: SimWorld, job_id: int, job: Dictionary, record: Dictionary) -> void:
	var items := world.store("items")
	var item_id := int(job.get("item", 0))
	if not items.has(item_id):
		release(world, job_id, "item_gone")
		return
	var site_id := int(job.get("target", 0))
	var sites := world.store("sites")
	if not sites.has(site_id):
		release(world, job_id, "target_invalid")
		return
	var site: Dictionary = sites[site_id]
	if str(site.get("state", "")) == "complete" and not ConstructionSystem.needs_repair(world, site_id):
		release(world, job_id, "target_invalid")
		return
	var pos := Items.slot_position(world, item_id)
	if _flat_dist(Items.vec(record.get("pos", [])), pos) > REACH:
		_walk_to(world, record, pos)
		return
	var carry := int(record.get("carry", 0))
	var def_id := str((items[item_id] as Dictionary).get("def", ""))
	if carry == 0 or Items.room_for(world, carry, def_id) <= 0:
		release(world, job_id, "hands_full")
		return
	var need := int(ConstructionSystem.delivery_needs(world, site_id).get(def_id, 0))
	if need <= 0:
		release(world, job_id, "not_needed")
		return
	var take := mini(need, Items.room_for(world, carry, def_id))
	if Items.move_to_container(world, item_id, carry, take) <= 0:
		release(world, job_id, "pickup_failed")
		return
	Items.release(world, item_id)
	var carried := 0
	for id in Items.stacks_in(world, carry):
		if str((items[id] as Dictionary).get("def", "")) == def_id:
			carried = id
	if carried == 0:
		release(world, job_id, "pickup_failed")
		return
	Items.release(world, carried)
	job["item"] = carried
	job["stage"] = "to_dest"
	job["pos"] = Items.arr(Items.slot_position(world, carried))
	_walk_to(world, record, Items.vec(site.get("pos", [])))


func _deliver_to_dest(world: SimWorld, job_id: int, job: Dictionary, record: Dictionary) -> void:
	var items := world.store("items")
	var item_id := int(job.get("item", 0))
	if not items.has(item_id):
		complete(world, job_id)
		return
	var site_id := int(job.get("target", 0))
	var sites := world.store("sites")
	var site_pos := CitizenSystem.settlement_pos(world)
	var container := 0
	if sites.has(site_id):
		var site: Dictionary = sites[site_id]
		site_pos = Items.vec(site.get("pos", []))
		container = int(site.get("delivered", 0))
	if container == 0 or not world.store("containers").has(container):
		Items.move_to_ground(world, item_id, Items.vec(record.get("pos", [])))
		complete(world, job_id)
		return
	if _flat_dist(Items.vec(record.get("pos", [])), site_pos) > REACH + _container_radius(world, container):
		_walk_to(world, record, site_pos)
		return
	var def_id := str((items[item_id] as Dictionary).get("def", ""))
	var need := int(ConstructionSystem.delivery_needs(world, site_id).get(def_id, 0))
	if need > 0:
		Items.move_to_container(world, item_id, container, need)
	if items.has(item_id):
		# Overflow spills where the citizen stands; hauling brings it back.
		Items.move_to_ground(world, item_id, Items.vec(record.get("pos", [])))
	complete(world, job_id)


# --- build (construction work) ----------------------------------------------

func _step_build(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	match str(job.get("stage", "to_tool")):
		"to_tool":
			_build_to_tool(world, job_id, job, citizen_id, record)
		"to_site":
			_build_to_site(world, job_id, job, citizen_id, record)
		"work":
			_build_work(world, job_id, job, citizen_id, record)
		"to_item":
			_build_to_item(world, job_id, job, citizen_id, record)
		"to_dest":
			_build_to_dest(world, job_id, job, citizen_id, record)
		_:
			release(world, job_id, "bad_stage")


func _build_to_tool(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var tool_kind := str(job.get("tool", ""))
	if tool_kind != "":
		var status := ensure_tool(world, citizen_id, tool_kind)
		if status == "fetching":
			return
		if status == "none":
			if _any_tool_exists(world, tool_kind):
				return   # Busy; wait for it rather than working around it.
			if not _bare_hands_ok(world, job):
				release(world, job_id, "no_tool")
				return
	job["stage"] = "to_site"
	_build_to_site(world, job_id, job, citizen_id, record)


func _build_to_site(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var site_id := int(job.get("target", 0))
	var site := _build_site(world, site_id)
	if site.is_empty():
		release(world, job_id, "target_invalid")
		return
	var site_pos := Items.vec(site.get("pos", []))
	var reach := SITE_REACH + ConstructionSystem.site_radius(world, site_id)
	if _flat_dist(Items.vec(record.get("pos", [])), site_pos) > reach:
		_walk_to(world, record, site_pos)
		return
	job["stage"] = "work"
	job["pos"] = Items.arr(site_pos)
	_build_work(world, job_id, job, citizen_id, record)


func _build_work(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var site_id := int(job.get("target", 0))
	var site := _build_site(world, site_id)
	if site.is_empty():
		release(world, job_id, "target_invalid")
		return
	if int(site.get("stage", 0)) != int(job.get("index", 0)):
		release(world, job_id, "stage_changed")
		return
	if not ConstructionSystem.site_needs(world, site_id).is_empty():
		# The builder fetches the next batch themselves, so one worker carries
		# the job through every stage instead of idling between them.
		job["stage"] = "to_item"
		_build_to_item(world, job_id, job, citizen_id, record)
		return
	var site_pos := Items.vec(site.get("pos", []))
	var reach := SITE_REACH + ConstructionSystem.site_radius(world, site_id)
	if _flat_dist(Items.vec(record.get("pos", [])), site_pos) > reach:
		job["stage"] = "to_site"
		return
	var skill := str(job.get("skill", ""))
	var tool_kind := str(job.get("tool", ""))
	var rate := work_rate(world, citizen_id, skill, tool_kind, _bare_hands_ok(world, job),
		ConstructionSystem.BARE_HANDS_POWER)
	var step := rate * float(DT)
	job["work"] = float(job.get("work", 0.0)) + step
	add_wear(world, citizen_id, step / work_seconds_per_hour(world))
	if float(job.get("work", 0.0)) < _work_needed(job):
		return
	if not ConstructionSystem.complete_stage(world, site_id, int(job.get("index", 0))):
		release(world, job_id, "materials_gone")
		return
	if str(site.get("state", "")) == "complete":
		complete(world, job_id)
		return
	_build_next_stage(world, job_id, job, site, site_id)


## Carry the same build job into the next stage: new skill/tool/work, and a
## fresh timeout so a long session is not cut off mid-building.
func _build_next_stage(world: SimWorld, job_id: int, job: Dictionary, site: Dictionary, site_id: int) -> void:
	var design := Defs.design(str(site.get("design", "")))
	var stages: Array = design.get("stages", [])
	var next := int(site.get("stage", 0))
	if next < 0 or next >= stages.size():
		complete(world, job_id)
		return
	var stage_def: Dictionary = stages[next]
	var skill := str(stage_def.get("skill", ""))
	var hours := float(stage_def.get("work_hours", 1.0))
	var site_pos := Items.vec(site.get("pos", []))
	var travel := _flat_dist(CitizenSystem.settlement_pos(world), site_pos)
	job["index"] = next
	job["skill"] = skill
	job["tool"] = str(ConstructionSystem.TOOL_FOR_SKILL.get(skill, ""))
	job["work"] = 0.0
	job["work_needed"] = work_seconds(world, hours)
	job["stage"] = "to_tool"
	job["claimed_at"] = world.clock.tick
	job["timeout"] = _timeout_for(world, travel + ConstructionSystem.JOB_TRAVEL_SLACK, hours + 12.0)


## Fetch one batch of the site's missing materials. Build jobs call this from
## "work" when the current stage is short, so the builder keeps the job.
func _build_to_item(world: SimWorld, job_id: int, job: Dictionary, _citizen_id: int, record: Dictionary) -> void:
	var site_id := int(job.get("target", 0))
	var site := _build_site(world, site_id)
	if site.is_empty():
		release(world, job_id, "target_invalid")
		return
	var missing := ConstructionSystem.site_needs(world, site_id)
	if missing.is_empty():
		job["stage"] = "to_site"
		_build_to_site(world, job_id, job, _citizen_id, record)
		return
	var ids: Array = missing.keys()
	ids.sort()
	var defs: Array = []
	for key in ids:
		defs.append(str(key))
	var stack := WorkshopSystem._find_stockpiled(world, defs, Items.vec(record.get("pos", [])))
	if stack == 0:
		release(world, job_id, "no_materials")
		return
	var stack_pos := Items.slot_position(world, stack)
	if _flat_dist(Items.vec(record.get("pos", [])), stack_pos) > REACH:
		_walk_to(world, record, stack_pos)
		return
	var carry := int(record.get("carry", 0))
	var def_id := str((world.store("items")[stack] as Dictionary).get("def", ""))
	if carry == 0 or Items.room_for(world, carry, def_id) <= 0:
		release(world, job_id, "hands_full")
		return
	var need := int(missing.get(def_id, 0))
	var take := mini(need, Items.room_for(world, carry, def_id))
	if Items.move_to_container(world, stack, carry, take) <= 0:
		release(world, job_id, "pickup_failed")
		return
	Items.release(world, stack)
	var carried := 0
	for id in Items.stacks_in(world, carry):
		if str((world.store("items")[id] as Dictionary).get("def", "")) == def_id:
			carried = id
	if carried == 0:
		release(world, job_id, "pickup_failed")
		return
	Items.release(world, carried)
	job["item"] = carried
	job["def"] = def_id
	job["stage"] = "to_dest"
	job["pos"] = Items.arr(Items.slot_position(world, carried))
	_walk_to(world, record, Items.vec(site.get("pos", [])))


func _build_to_dest(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var items := world.store("items")
	var item_id := int(job.get("item", 0))
	if not items.has(item_id):
		job["item"] = 0
		job["stage"] = "to_site"
		return
	var site_id := int(job.get("target", 0))
	var site := _build_site(world, site_id)
	if site.is_empty():
		Items.move_to_ground(world, item_id, Items.vec(record.get("pos", [])))
		job["item"] = 0
		release(world, job_id, "target_invalid")
		return
	var container := int(site.get("delivered", 0))
	var site_pos := Items.vec(site.get("pos", []))
	if container == 0 or not world.store("containers").has(container):
		Items.move_to_ground(world, item_id, Items.vec(record.get("pos", [])))
		job["item"] = 0
		release(world, job_id, "target_invalid")
		return
	if _flat_dist(Items.vec(record.get("pos", [])), site_pos) > REACH + _container_radius(world, container):
		_walk_to(world, record, site_pos)
		return
	var def_id := str((items[item_id] as Dictionary).get("def", ""))
	var need := int(ConstructionSystem.site_needs(world, site_id).get(def_id, 0))
	if need > 0:
		Items.move_to_container(world, item_id, container, need)
	if items.has(item_id):
		Items.move_to_ground(world, item_id, Items.vec(record.get("pos", [])))
	job["item"] = 0
	job["def"] = ""
	job["claimed_at"] = world.clock.tick
	job["stage"] = "to_site"
	_build_to_site(world, job_id, job, citizen_id, record)


## The site a build job works on, or {} when it is gone or finished.
static func _build_site(world: SimWorld, site_id: int) -> Dictionary:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return {}
	var site: Dictionary = sites[site_id]
	if str(site.get("state", "")) == "complete":
		return {}
	return site


# --- repair (complete buildings worn below 60) ------------------------------

func _step_repair(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	match str(job.get("stage", "to_tool")):
		"to_tool":
			_repair_to_tool(world, job_id, job, citizen_id, record)
		"to_site":
			_repair_to_site(world, job_id, job, citizen_id, record)
		"work":
			_repair_work(world, job_id, job, citizen_id, record)
		_:
			release(world, job_id, "bad_stage")


func _repair_to_tool(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var tool_kind := str(job.get("tool", ""))
	if tool_kind != "":
		var status := ensure_tool(world, citizen_id, tool_kind)
		if status == "fetching":
			return
		if status == "none":
			if _any_tool_exists(world, tool_kind):
				return   # Busy; wait for it rather than working around it.
			if not _bare_hands_ok(world, job):
				release(world, job_id, "no_tool")
				return
	job["stage"] = "to_site"
	_repair_to_site(world, job_id, job, citizen_id, record)


func _repair_to_site(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var site_id := int(job.get("target", 0))
	var site := _repair_site(world, site_id)
	if site.is_empty():
		release(world, job_id, "target_invalid")
		return
	var site_pos := Items.vec(site.get("pos", []))
	var reach := SITE_REACH + ConstructionSystem.site_radius(world, site_id)
	if _flat_dist(Items.vec(record.get("pos", [])), site_pos) > reach:
		_walk_to(world, record, site_pos)
		return
	job["stage"] = "work"
	job["pos"] = Items.arr(site_pos)
	_repair_work(world, job_id, job, citizen_id, record)


func _repair_work(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var site_id := int(job.get("target", 0))
	var site := _repair_site(world, site_id)
	if site.is_empty():
		release(world, job_id, "target_invalid")
		return
	var site_pos := Items.vec(site.get("pos", []))
	var reach := SITE_REACH + ConstructionSystem.site_radius(world, site_id)
	if _flat_dist(Items.vec(record.get("pos", [])), site_pos) > reach:
		job["stage"] = "to_site"
		return
	if not ConstructionSystem.repair_needs(world, site_id).is_empty():
		# The materials were pulled away; let deliver jobs refill the site.
		release(world, job_id, "materials_gone")
		return
	var skill := str(job.get("skill", ""))
	var tool_kind := str(job.get("tool", ""))
	var rate := work_rate(world, citizen_id, skill, tool_kind, _bare_hands_ok(world, job),
		ConstructionSystem.BARE_HANDS_POWER)
	var step := rate * float(DT)
	job["work"] = float(job.get("work", 0.0)) + step
	add_wear(world, citizen_id, step / work_seconds_per_hour(world))
	if float(job.get("work", 0.0)) < _work_needed(job):
		return
	if not ConstructionSystem.finish_repair(world, site_id):
		release(world, job_id, "materials_gone")
		return
	complete(world, job_id)


## The complete, worn site a repair job works on, or {} when it needs no repair.
static func _repair_site(world: SimWorld, site_id: int) -> Dictionary:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return {}
	var site: Dictionary = sites[site_id]
	if str(site.get("state", "")) != "complete":
		return {}
	if not ConstructionSystem.needs_repair(world, site_id):
		return {}
	return site


# --- fell and quarry ---------------------------------------------------------

## Both nature jobs share the same lifecycle and differ only in tool, work and
## what finishing produces.
func _step_nature(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	match str(job.get("stage", "to_tool")):
		"to_tool":
			_nature_to_tool(world, job_id, job, citizen_id, record)
		"to_site":
			_nature_to_site(world, job_id, job, citizen_id, record)
		"work":
			_nature_work(world, job_id, job, citizen_id, record)
		_:
			release(world, job_id, "bad_stage")


func _nature_to_tool(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var tool_kind := str(job.get("tool", ""))
	var status := ensure_tool(world, citizen_id, tool_kind)
	if status == "fetching":
		return
	# Bare hands only when no such tool exists anywhere; a fetching citizen
	# would otherwise have kept this job at power 0.35 for a tool in flight.
	if status == "none" and _any_tool_exists(world, tool_kind):
		# A tool exists but is busy; wait for it rather than falling back.
		return
	job["stage"] = "to_site"
	_nature_to_site(world, job_id, job, citizen_id, record)


func _nature_to_site(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var site := _nature_site(world, job)
	if site.is_empty():
		release(world, job_id, "target_invalid")
		return
	var site_pos := Items.vec(site.get("pos", []))
	if _flat_dist(Items.vec(record.get("pos", [])), site_pos) > SITE_REACH:
		_walk_to(world, record, site_pos)
		return
	# Work already done survives interruptions (needs, timeouts), so a re-claim
	# continues rather than restarting the job.
	job["stage"] = "work"
	job["pos"] = Items.arr(site_pos)
	_nature_work(world, job_id, job, citizen_id, record)


func _nature_work(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var site := _nature_site(world, job)
	if site.is_empty():
		release(world, job_id, "target_invalid")
		return
	if _flat_dist(Items.vec(record.get("pos", [])), Items.vec(site.get("pos", []))) > SITE_REACH:
		job["stage"] = "to_site"
		return
	var skill := str(job.get("skill", ""))
	var tool_kind := str(job.get("tool", ""))
	var rate := work_rate(world, citizen_id, skill, tool_kind, _bare_hands_ok(world, job))
	var step := rate * float(DT)
	job["work"] = float(job.get("work", 0.0)) + step
	add_wear(world, citizen_id, step / work_seconds_per_hour(world))
	if float(job.get("work", 0.0)) < _work_needed(job):
		return
	if str(job.get("kind", "")) == "fell":
		_fell_done(world, job, site, citizen_id)
	else:
		_quarry_done(world, job, site, citizen_id)
	complete(world, job_id)


## The record a nature job works on, or {} when it is missing or no longer
## workable (the tree left "standing", the outcrop ran dry).
func _nature_site(world: SimWorld, job: Dictionary) -> Dictionary:
	var target := int(job.get("target", 0))
	if str(job.get("kind", "")) == "fell":
		var trees := world.store("trees")
		if not trees.has(target):
			return {}
		var tree: Dictionary = trees[target]
		if str(tree.get("state", "")) != "standing":
			return {}
		return tree
	var outcrops := world.store("outcrops")
	if not outcrops.has(target):
		return {}
	var outcrop: Dictionary = outcrops[target]
	if int(outcrop.get("remaining", 0)) <= 0:
		return {}
	return outcrop


func _work_needed(job: Dictionary) -> float:
	return maxf(1.0, float(job.get("work_needed", 1.0)))


func _fell_done(world: SimWorld, job: Dictionary, tree: Dictionary, citizen_id: int) -> void:
	var logs := FELL_LOGS_GROWN if float(tree.get("growth", 1.0)) >= 1.0 else FELL_LOGS
	tree["state"] = "stump"
	tree["marked"] = false
	tree["growth"] = 0.0
	tree["regrow_at"] = world.clock.tick + REGROW_DAYS * maxi(1, world.clock.ticks_per_day)
	var pos := Items.vec(tree.get("pos", []))
	for i in logs:
		Items.spawn(world, "log", 1, _spawn_spot(pos, i))
	world.emit("tree_felled", {"tree": int(job.get("target", 0)), "by": citizen_id, "logs": logs})


func _quarry_done(world: SimWorld, job: Dictionary, outcrop: Dictionary, citizen_id: int) -> void:
	var remaining := maxi(0, int(outcrop.get("remaining", 0)) - QUARRY_STONE)
	outcrop["remaining"] = remaining
	if remaining <= 0:
		outcrop["marked"] = false
	var pos := Items.vec(outcrop.get("pos", []))
	Items.spawn(world, "stone", QUARRY_STONE, _spawn_spot(pos, 0))
	world.emit("stone_quarried", {"outcrop": int(job.get("target", 0)), "by": citizen_id, "stone": QUARRY_STONE})


## A deterministic spot on the ground near pos, spread around a small ring so
## several stacks do not share a slot.
static func _spawn_spot(pos: Vector3, index: int) -> Vector3:
	var angle := float(index) * TAU / 3.0
	return Vector3(
		pos.x + cos(angle) * 0.9,
		pos.y,
		pos.z + sin(angle) * 0.9)


# --- creation and selection helpers -----------------------------------------

## Items already referenced by any haul job, open or claimed.
func _haul_items(world: SimWorld) -> Dictionary:
	var out: Dictionary = {}
	var jobs := world.store("jobs")
	for key in jobs:
		var job: Dictionary = jobs[key]
		if str(job.get("kind", "")) != "haul":
			continue
		var item := int(job.get("item", 0))
		if item != 0:
			out[item] = true
	return out


static func _nearest_stockpile(world: SimWorld, pos: Vector3, def_id: String) -> int:
	var best := 0
	var best_dist := INF
	var containers := world.store("containers")
	for id in Items.stockpiles(world):
		if Items.room_for(world, id, def_id) <= 0:
			continue
		var centre := Items.vec((containers[id] as Dictionary).get("pos", []))
		var dist := _flat_dist(pos, centre)
		if dist < best_dist:
			best_dist = dist
			best = id
	return best


static func _timeout_for(world: SimWorld, travel_m: float, work_hours: float) -> int:
	var tph := float(world.clock.ticks_per_day) / 24.0
	var travel_hours := float(travel_m) / 20.0 * HOURS_PER_20M
	var hours := maxf(DEFAULT_TIMEOUT_HOURS, travel_hours + float(work_hours))
	return maxi(1, int(ceil(hours * tph)))


static func _default_timeout(world: SimWorld, from: Vector3, to: Vector3, work_hours: float) -> int:
	return _timeout_for(world, _flat_dist(from, to), work_hours)


static func _container_pos(world: SimWorld, container_id: int) -> Vector3:
	var containers := world.store("containers")
	if not containers.has(container_id):
		return Vector3.ZERO
	return Items.vec((containers[container_id] as Dictionary).get("pos", []))


static func _container_radius(world: SimWorld, container_id: int) -> float:
	var containers := world.store("containers")
	if not containers.has(container_id):
		return 0.0
	return float((containers[container_id] as Dictionary).get("radius", 0.0))


# --- tools and items ---------------------------------------------------------

static func _tool_available(world: SimWorld, citizen_id: int, tool_kind: String) -> bool:
	var citizens := world.store("citizens")
	if citizens.has(citizen_id):
		if _holds_tool(world, citizens[citizen_id], tool_kind):
			return true
	var items := world.store("items")
	for container_id in Items.stockpiles(world):
		for item_id in Items.stacks_in(world, container_id):
			var record: Dictionary = items[item_id]
			if int(record.get("reserved", 0)) != 0:
				continue
			var tool: Dictionary = Defs.item(str(record.get("def", ""))).get("tool", {})
			if not tool.is_empty() and str(tool.get("kind", "")) == tool_kind:
				return true
	return false


## True when an item of the kind exists anywhere (a stockpile or a hand), even
## if it is reserved. Bare hands are only allowed when none exists at all.
static func _any_tool_exists(world: SimWorld, tool_kind: String) -> bool:
	var items := world.store("items")
	for item_id in items:
		var tool: Dictionary = Defs.item(str((items[item_id] as Dictionary).get("def", ""))).get("tool", {})
		if not tool.is_empty() and str(tool.get("kind", "")) == tool_kind:
			return true
	return false


## Crude work allows bare hands, but only while no such tool exists at all.
## Build stages allow it for masonry and digging (a pick), never for carpentry.
static func _bare_hands_ok(world: SimWorld, job: Dictionary) -> bool:
	var kind := str(job.get("kind", ""))
	if kind == "build" or kind == "repair":
		if str(job.get("tool", "")) != "pick":
			return false
		return not _any_tool_exists(world, "pick")
	if kind != "fell" and kind != "quarry":
		return false
	return not _any_tool_exists(world, str(job.get("tool", "")))


static func _item_reservable(world: SimWorld, item_id: int) -> bool:
	var items := world.store("items")
	if not items.has(item_id):
		return false
	return int((items[item_id] as Dictionary).get("reserved", 0)) == 0


static func _in_container(world: SimWorld, item_id: int, container_id: int) -> bool:
	if container_id == 0:
		return false
	var items := world.store("items")
	if not items.has(item_id):
		return false
	var record: Dictionary = items[item_id]
	return str(record.get("loc", "")) == "container" and int(record.get("container", 0)) == container_id


static func _held_tool(world: SimWorld, citizen_id: int) -> Dictionary:
	var citizens := world.store("citizens")
	if not citizens.has(citizen_id):
		return {}
	var record: Dictionary = citizens[citizen_id]
	var slot := int(record.get("tool_slot", 0))
	if slot == 0:
		return {}
	var items := world.store("items")
	for item_id in Items.stacks_in(world, slot):
		var item: Dictionary = items[item_id]
		var tool: Dictionary = Defs.item(str(item.get("def", ""))).get("tool", {})
		if not tool.is_empty():
			return {"item": item_id, "def": str(item.get("def", "")), "tool": tool}
	return {}


static func _held_tool_of_kind(world: SimWorld, citizen_id: int, tool_kind: String) -> Dictionary:
	var held := _held_tool(world, citizen_id)
	if held.is_empty():
		return {}
	if tool_kind != "" and str((held.get("tool", {}) as Dictionary).get("kind", "")) != tool_kind:
		return {}
	return held


static func _holds_tool(world: SimWorld, record: Dictionary, tool_kind: String) -> bool:
	var slot := int(record.get("tool_slot", 0))
	if slot == 0:
		return false
	var items := world.store("items")
	for item_id in Items.stacks_in(world, slot):
		var tool: Dictionary = Defs.item(str((items[item_id] as Dictionary).get("def", ""))).get("tool", {})
		if not tool.is_empty() and str(tool.get("kind", "")) == tool_kind:
			return true
	return false


## Continue an in-flight tool fetch, returning true while it is still ongoing.
static func _fetch_tool(world: SimWorld, record: Dictionary, citizen_id: int, tool_kind: String) -> bool:
	var fetch := int(record.get("tool_fetch", 0))
	if fetch == 0:
		return false
	var items := world.store("items")
	if not items.has(fetch):
		record["tool_fetch"] = 0
		return false
	var def_id := str((items[fetch] as Dictionary).get("def", ""))
	var tool: Dictionary = Defs.item(def_id).get("tool", {})
	if str(tool.get("kind", "")) != tool_kind:
		Items.release(world, fetch)
		record["tool_fetch"] = 0
		return false
	var pos := Items.slot_position(world, fetch)
	if _flat_dist(Items.vec(record.get("pos", [])), pos) > REACH:
		_walk_to(world, record, pos)
		return true
	var slot := int(record.get("tool_slot", 0))
	if slot == 0:
		record["tool_fetch"] = 0
		return false
	if Items.room_for(world, slot, def_id) <= 0:
		# A tool of another kind is in the hand: put it back in the store we
		# are standing at before taking the new one.
		_stow_slot_tool(world, record, def_id, pos)
	if Items.room_for(world, slot, def_id) <= 0:
		Items.release(world, fetch)
		record["tool_fetch"] = 0
		return false
	Items.move_to_container(world, fetch, slot)
	Items.release(world, fetch)
	record["tool_fetch"] = 0
	return false


## Move a held tool that is not keep_def into the stockpile under at_pos.
static func _stow_slot_tool(world: SimWorld, record: Dictionary, keep_def: String, at_pos: Vector3) -> void:
	var slot := int(record.get("tool_slot", 0))
	if slot == 0:
		return
	var container := Items.stockpile_at(world, at_pos)
	if container == 0:
		return
	var items := world.store("items")
	for item_id in Items.stacks_in(world, slot):
		var def_id := str((items[item_id] as Dictionary).get("def", ""))
		if def_id == keep_def:
			continue
		if Items.move_to_container(world, item_id, container) > 0:
			return


static func _nearest_stockpiled_tool(world: SimWorld, record: Dictionary, tool_kind: String) -> int:
	var pos := Items.vec(record.get("pos", []))
	var items := world.store("items")
	var best := 0
	var best_dist := INF
	for container_id in Items.stockpiles(world):
		for item_id in Items.stacks_in(world, container_id):
			var item: Dictionary = items[item_id]
			if int(item.get("reserved", 0)) != 0:
				continue
			var tool: Dictionary = Defs.item(str(item.get("def", ""))).get("tool", {})
			if tool.is_empty() or str(tool.get("kind", "")) != tool_kind:
				continue
			var dist := _flat_dist(pos, Items.slot_position(world, item_id))
			if dist < best_dist:
				best_dist = dist
				best = item_id
	return best


## Finished a job that did not need the held tool: give it back when near a
## store. A tool the job itself needed stays in hand for the next job.
static func _return_tool_if_near_stockpile(world: SimWorld, record: Dictionary, job_tool: String) -> void:
	var slot := int(record.get("tool_slot", 0))
	if slot == 0:
		return
	var items := world.store("items")
	var ids := Items.stacks_in(world, slot)
	if ids.is_empty():
		return
	var citizen_pos := Items.vec(record.get("pos", []))
	for container_id in Items.stockpiles(world):
		var centre := _container_pos(world, container_id)
		if _flat_dist(citizen_pos, centre) > _container_radius(world, container_id) + RETURN_RADIUS:
			continue
		for item_id in ids:
			var def_id := str((items[item_id] as Dictionary).get("def", ""))
			var held_kind := str(Defs.item(def_id).get("tool", {}).get("kind", ""))
			if job_tool != "" and held_kind == job_tool:
				continue
			if Items.room_for(world, container_id, def_id) <= 0:
				continue
			Items.move_to_container(world, item_id, container_id)
			Items.release(world, item_id)
			return


## Put a held tool back into a stockpile when the citizen is within 4 m of one
## and their next job needs no tool at all. Called when a non-tool job is
## assigned or the citizen idles, so a borrowed axe does not travel forever.
static func return_unused_tool(world: SimWorld, citizen_id: int) -> void:
	var citizens := world.store("citizens")
	if not citizens.has(citizen_id):
		return
	_return_tool_if_near_stockpile(world, citizens[citizen_id], "")


static func _award_xp(world: SimWorld, citizen_id: int, skill: String, work: float) -> void:
	if skill == "" or work <= 0.0:
		return
	var citizens := world.store("citizens")
	if not citizens.has(citizen_id):
		return
	var record: Dictionary = citizens[citizen_id]
	var skills: Dictionary = record.get("skills", {})
	var hours := float(work) / maxf(1.0, work_seconds_per_hour(world))
	var level := float(skills.get(skill, 0.0)) + 0.05 * hours
	level = minf(level, float(Defs.skill_max))
	skills[skill] = String.num(level, 4).to_float()
	record["skills"] = skills


# --- geometry ----------------------------------------------------------------

## How close a citizen must be to work at site: SITE_REACH, plus the distance
## walk_to keeps them back from a fire (they tend a hearth from its edge).
static func _work_reach(world: SimWorld, site: Vector3, record: Dictionary) -> float:
	var spot := ConstructionSystem.clear_spot(world, site, Items.vec(record.get("pos", [])), true)
	return SITE_REACH + _flat_dist(site, spot)


static func _walk_to(world: SimWorld, record: Dictionary, pos: Vector3) -> void:
	var target_arr: Array = record.get("target", [])
	# Compare against where walk_to would really send them (outside a fire),
	# or a cook re-plans the walk every tick and never arrives.
	var spot := ConstructionSystem.clear_spot(world, pos, Items.vec(record.get("pos", [])), true)
	if target_arr.size() >= 3 and _flat_dist(Items.vec(target_arr), spot) <= WALK_TARGET_SLACK:
		return
	CitizenSystem.walk_to(world, record, pos)


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return sqrt(dx * dx + dz * dz)

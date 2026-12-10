class_name FarmSystem
extends SimSystem

## M5 fields. Owns the "fields" store: a designated rectangle of 2 x 2 m tiles,
## each with its own fertility, moisture, crop state, growth and health. Keeps
## farm jobs (till, sow, water, harvest, pull_pests) on the board and runs
## their steps for the JobSystem, so a field only changes when a citizen walks
## to a tile and works it. Weather moves moisture (WeatherSystem).
##
## Tile: {fert, moist, state, growth, health, pest, ripe_at}
## state: wild | tilled | sown | growing | ripe | dead

const DT := 90
const TILE := 2.0
const MIN_SIDE := 4.0
const MAX_SIDE := 16.0
const CHUNK := 4                      ## tiles per job
const REACH := 1.4

const GROW_DAYS := 5.0
const GROWING_AT := 0.15
const SOW_DRY_GRACE_DAYS := 2         ## sowing allowed in the first days of dry
const WATER_BELOW := 35.0
const WATER_GAIN := 45.0
const DROUGHT_BELOW := 20.0
const DROUGHT_DAMAGE := 25.0          ## health per day (a dry week kills a crop)
const PEST_DAMAGE := 20.0             ## health per day
const PEST_SPREAD := 0.15             ## chance per day per infested tile
const RIPE_ROT_DAYS := 3.0
const FERT_DRAIN := 6.0
const FALLOW_GAIN := 2.0              ## fertility per day on bare tilled soil
const ROOTWORM_DAY := 2               ## day of the wet season

const HOURS := {"till": 0.25, "sow": 0.1, "water": 0.05, "harvest": 0.15, "pull_pests": 0.2}
const PRIORITY := {"harvest": 1.4, "pull_pests": 1.3, "water": 1.25, "sow": 1.1, "till": 1.0}
const TOOL := {"till": "hoe"}
const KINDS := ["till", "sow", "water", "harvest", "pull_pests"]
const MAX_OPEN := {"water": 2}        ## concurrent jobs per field (default 1)


func _init() -> void:
	id = "farms"
	cadence = DT
	for kind in KINDS:
		JobSystem.register_step(kind, Callable(self, "_step"))


# --- geometry -------------------------------------------------------------------

static func cols_of(field: Dictionary) -> int:
	return maxi(1, int(round(float(field.get("w", TILE)) / TILE)))


static func rows_of(field: Dictionary) -> int:
	return maxi(1, int(round(float(field.get("d", TILE)) / TILE)))


## World position of tile index (row-major, cols across w). rot is 0 or 90°.
static func tile_pos(field: Dictionary, index: int) -> Vector3:
	var cols := cols_of(field)
	var c := index % cols
	var r := index / cols
	var local := Vector3((float(c) + 0.5) * TILE - float(field.get("w", 0.0)) * 0.5, 0.0,
		(float(r) + 0.5) * TILE - float(field.get("d", 0.0)) * 0.5)
	return Items.vec(field.get("pos", [])) + local.rotated(Vector3.UP, deg_to_rad(float(field.get("rot", 0.0))))


## Half extents on the ground (x, z) after rotation.
static func half_extents(field: Dictionary) -> Vector2:
	var w := float(field.get("w", 0.0)) * 0.5
	var d := float(field.get("d", 0.0)) * 0.5
	if int(round(float(field.get("rot", 0.0)) / 90.0)) % 2 != 0:
		return Vector2(d, w)
	return Vector2(w, d)


static func field_at(world: SimWorld, pos: Vector3, margin := 0.0) -> int:
	var fields := world.store("fields")
	for key in fields:
		var field: Dictionary = fields[key]
		var half := half_extents(field) + Vector2(margin, margin)
		var c := Items.vec(field.get("pos", []))
		if absf(pos.x - c.x) <= half.x and absf(pos.z - c.z) <= half.y:
			return int(key)
	return 0


## Axis-aligned overlap test against every field (rect given by centre/half).
static func overlaps_field(world: SimWorld, centre: Vector3, half: Vector2, skip := 0) -> int:
	var fields := world.store("fields")
	for key in fields:
		if int(key) == skip:
			continue
		var field: Dictionary = fields[key]
		var other := half_extents(field)
		var c := Items.vec(field.get("pos", []))
		if absf(centre.x - c.x) < half.x + other.x and absf(centre.z - c.z) < half.y + other.y:
			return int(key)
	return 0


# --- commands -------------------------------------------------------------------

func register_commands(registry: CommandRegistry) -> void:
	registry.register("designate_field", _validate_designate, _apply_designate)
	registry.register("remove_field", _validate_remove, _apply_remove)


func _validate_designate(world: SimWorld, cmd: SimCommand) -> String:
	var w := float(cmd.args.get("w", 0.0))
	var d := float(cmd.args.get("d", 0.0))
	if w < MIN_SIDE or d < MIN_SIDE or w > MAX_SIDE or d > MAX_SIDE:
		return "a field is %d–%d m per side" % [int(MIN_SIDE), int(MAX_SIDE)]
	var probe := {"pos": cmd.args.get("pos", []), "w": snappedf(w, TILE), "d": snappedf(d, TILE),
		"rot": snappedf(float(cmd.args.get("rot", 0.0)), 90.0)}
	var nav := SimNav.shared()
	for index in cols_of(probe) * rows_of(probe):
		if not nav.is_walkable(tile_pos(probe, index)):
			return "field ground is not walkable"
	var centre := Items.vec(probe["pos"])
	var half := half_extents(probe)
	var other := overlaps_field(world, centre, half)
	if other != 0:
		return "field overlaps field %d" % other
	var sites := world.store("sites")
	for key in sites:
		var site: Dictionary = sites[key]
		if ConstructionSystem._rects_overlap(centre, half, 0.0, Items.vec(site.get("pos", [])),
				ConstructionSystem._site_half(site), float(site.get("rot", 0.0))):
			return "field overlaps site %d" % int(key)
	var containers := world.store("containers")
	for container_id in Items.stockpiles(world):
		var record: Dictionary = containers[container_id]
		if ConstructionSystem._rect_circle_overlap(centre, half, 0.0, Items.vec(record.get("pos", [])),
				float(record.get("radius", 0.0))):
			return "field overlaps stockpile %d" % container_id
	# Planted trees (and saplings) are Ethan's: a field doesn't swallow them.
	var trees := world.store("trees")
	for key in trees:
		var t: Dictionary = trees[key]
		if bool(t.get("planted", false)) and str(t.get("state", "")) != "stump" \
				and ConstructionSystem._rect_circle_overlap(centre, half, 0.0, Items.vec(t.get("pos", [])), 1.0):
			return "field overlaps a planted tree"
	return ""


func _apply_designate(world: SimWorld, cmd: SimCommand) -> void:
	var field := {
		"pos": Items.arr(Items.vec(cmd.args.get("pos", []))),
		"w": snappedf(float(cmd.args.get("w", 0.0)), TILE),
		"d": snappedf(float(cmd.args.get("d", 0.0)), TILE),
		"rot": snappedf(float(cmd.args.get("rot", 0.0)), 90.0),
		"crop": str(cmd.args.get("crop", "grain")),
		"tiles": [],
	}
	var id: int = world.ids.next()
	var rng := world.rng("soil")
	var tiles: Array = []
	for _i in cols_of(field) * rows_of(field):
		tiles.append({
			"fert": snappedf(clampf(55.0 + rng.randf_range(-15.0, 15.0), 0.0, 100.0), 0.01),
			"moist": 40.0, "state": "wild", "growth": 0.0, "health": 100.0,
			"pest": false, "ripe_at": 0,
		})
	field["tiles"] = tiles
	world.store("fields")[id] = field
	world.emit("field_designated", {"id": id, "pos": field["pos"], "w": field["w"], "d": field["d"]})


func _validate_remove(world: SimWorld, cmd: SimCommand) -> String:
	if not world.store("fields").has(int(cmd.args.get("field", 0))):
		return "no such field"
	return ""


func _apply_remove(world: SimWorld, cmd: SimCommand) -> void:
	var field_id := int(cmd.args.get("field", 0))
	for job_id in _jobs_for(world, field_id):
		var job: Dictionary = world.store("jobs")[job_id]
		if str(job.get("status", "")) == "claimed":
			JobSystem.release(world, job_id, "field_removed")
		_drop_leftover_seed(world, job)
		world.store("jobs").erase(job_id)
	world.store("fields").erase(field_id)
	world.emit("field_removed", {"id": field_id})


# --- tick -----------------------------------------------------------------------

func tick(world: SimWorld) -> void:
	var fields := world.store("fields")
	if fields.is_empty():
		return
	_rootworm(world)
	var keys: Array = fields.keys()
	keys.sort()
	for key in keys:
		_grow(world, int(key), fields[key])
		_post_jobs(world, int(key), fields[key])


func _grow(world: SimWorld, field_id: int, field: Dictionary) -> void:
	var days := float(DT) / float(world.clock.ticks_per_day)
	var rng := world.rng("farm")
	var tiles: Array = field.get("tiles", [])
	var spread: Array[int] = []
	for index in tiles.size():
		var t: Dictionary = tiles[index]
		var state := str(t.get("state", "wild"))
		var moist := float(t.get("moist", 40.0))
		var fert := float(t.get("fert", 55.0))
		if state == "tilled":
			t["fert"] = snappedf(minf(100.0, fert + FALLOW_GAIN * days), 0.01)
			continue
		if state != "sown" and state != "growing" and state != "ripe":
			continue
		var health := float(t.get("health", 100.0))
		if moist < DROUGHT_BELOW:
			health -= DROUGHT_DAMAGE * days
		if bool(t.get("pest", false)):
			health -= PEST_DAMAGE * days
			if rng.randf() < PEST_SPREAD * days:
				spread.append(index)
		t["health"] = snappedf(maxf(0.0, health), 0.01)
		if health <= 0.0:
			_kill(world, field_id, t, index, "withered")
			continue
		if state == "ripe":
			var ripe_for := float(world.clock.tick - int(t.get("ripe_at", 0))) / float(world.clock.ticks_per_day)
			if ripe_for >= RIPE_ROT_DAYS:
				_kill(world, field_id, t, index, "rotted")
			continue
		var growth := float(t.get("growth", 0.0)) + days / GROW_DAYS * (fert / 55.0) * moisture_factor(moist)
		t["growth"] = snappedf(growth, 0.0001)
		if growth >= 1.0:
			t["state"] = "ripe"
			t["ripe_at"] = world.clock.tick
			world.emit("tile_ripe", {"field": field_id, "tile": index})
		elif growth >= GROWING_AT and state == "sown":
			t["state"] = "growing"
	for index in spread:
		var target := _neighbour(field, index, rng.randi_range(0, 3))
		if target >= 0:
			var n: Dictionary = tiles[target]
			if str(n.get("state", "")) in ["sown", "growing", "ripe"] and not bool(n.get("pest", false)):
				n["pest"] = true
				world.emit("pest_spread", {"field": field_id, "tile": target})


static func harvest_yield(t: Dictionary) -> int:
	return maxi(1, roundi(1.0 + 3.0 * clampf(float(t.get("health", 100.0)), 0.0, 100.0) / 100.0))


static func moisture_factor(moist: float) -> float:
	if moist > 90.0:
		return 0.7
	if moist >= 40.0:
		return 1.0
	if moist >= 20.0:
		return 0.5
	return 0.2


func _kill(world: SimWorld, field_id: int, t: Dictionary, index: int, why: String) -> void:
	t["state"] = "dead"
	t["growth"] = 0.0
	t["pest"] = false
	world.emit("tile_died", {"field": field_id, "tile": index, "why": why})


static func _neighbour(field: Dictionary, index: int, dir: int) -> int:
	var cols := cols_of(field)
	var rows := rows_of(field)
	var c := index % cols
	var r := index / cols
	match dir:
		0: c += 1
		1: c -= 1
		2: r += 1
		_: r -= 1
	if c < 0 or r < 0 or c >= cols or r >= rows:
		return -1
	return r * cols + c


## Once per wet season, on its second day, rootworm finds one planted tile.
func _rootworm(world: SimWorld) -> void:
	if world.clock.season() != "wet":
		return
	var per := world.clock.days_per_season
	var day := world.clock.day()
	if day % per != ROOTWORM_DAY:
		return
	var season_index := day / per
	if int(world.flags.get("rootworm_season", -1)) == season_index:
		return
	var candidates: Array = []
	var fields := world.store("fields")
	var keys: Array = fields.keys()
	keys.sort()
	for key in keys:
		var tiles: Array = (fields[key] as Dictionary).get("tiles", [])
		for index in tiles.size():
			if str((tiles[index] as Dictionary).get("state", "")) in ["sown", "growing"]:
				candidates.append([int(key), index])
	if candidates.is_empty():
		return
	world.flags["rootworm_season"] = season_index
	var pick: Array = candidates[world.rng("farm").randi_range(0, candidates.size() - 1)]
	var tile: Dictionary = (fields[pick[0]] as Dictionary)["tiles"][pick[1]]
	tile["pest"] = true
	world.emit("pest_outbreak", {"field": pick[0], "tile": pick[1], "pest": "rootworm"})


# --- job posting ----------------------------------------------------------------

## Does tile t need work of kind right now?
static func needs(world: SimWorld, kind: String, t: Dictionary) -> bool:
	var state := str(t.get("state", "wild"))
	match kind:
		"till":
			return state == "wild" or state == "dead"
		"sow":
			return state == "tilled" and sow_window(world)
		"water":
			return state in ["sown", "growing", "ripe"] and float(t.get("moist", 40.0)) < WATER_BELOW
		"harvest":
			return state == "ripe"
		"pull_pests":
			return bool(t.get("pest", false))
	return false


static func sow_window(world: SimWorld) -> bool:
	if world.clock.season() == "wet":
		return true
	return world.clock.day() % world.clock.days_per_season < SOW_DRY_GRACE_DAYS


func _post_jobs(world: SimWorld, field_id: int, field: Dictionary) -> void:
	var taken := {}
	var open_kinds := {}
	for job_id in _jobs_for(world, field_id):
		var job: Dictionary = world.store("jobs")[job_id]
		var k := str(job.get("kind", ""))
		open_kinds[k] = int(open_kinds.get(k, 0)) + 1
		for index in job.get("tiles", []):
			taken["%s:%d" % [str(job.get("kind", "")), int(index)]] = true
	var tiles: Array = field.get("tiles", [])
	for kind in KINDS:
		if int(open_kinds.get(kind, 0)) >= int(MAX_OPEN.get(kind, 1)):
			continue
		if kind == "water" and (bool(world.flags.get("no_watering", false)) or not world.flags.has("water_pos")):
			continue
		var picked: Array = []
		for index in tiles.size():
			if taken.has("%s:%d" % [kind, index]):
				continue
			if needs(world, kind, tiles[index]):
				picked.append(index)
		if picked.is_empty():
			continue
		if kind == "water":
			picked.sort_custom(func(a: int, b: int) -> bool:
				return float(tiles[a].get("moist", 0.0)) < float(tiles[b].get("moist", 0.0)))
		picked = picked.slice(0, CHUNK)
		picked.sort()
		_create(world, field_id, field, kind, picked)


func _create(world: SimWorld, field_id: int, field: Dictionary, kind: String, tiles: Array) -> void:
	var first := tile_pos(field, int(tiles[0]))
	var fields := {
		"pos": first,
		"target": field_id,
		"tiles": tiles,
		"index": 0,
		"stage": "to_tool" if TOOL.has(kind) else "to_site",
		"skill": "farming",
		"tool": str(TOOL.get(kind, "")),
		"priority": float(PRIORITY.get(kind, 1.0)),
		"work_needed": JobSystem.work_seconds(world, float(HOURS.get(kind, 0.1))),
	}
	var travel := JobSystem._flat_dist(CitizenSystem.settlement_pos(world), first) + TILE * tiles.size() * 2.0
	if kind == "sow":
		var seed := WorkshopSystem._find_stockpiled(world, [seed_of(field)], first)
		if seed == 0:
			return
		fields["item"] = seed
		fields["stage"] = "to_item"
	elif kind == "water":
		var water: Variant = WeatherSystem.water_pos(world)
		if water == null:
			return
		fields["stage"] = "to_water"
		travel += JobSystem._flat_dist(first, water) * 2.0
	fields["timeout"] = JobSystem._timeout_for(world, travel + 30.0,
		float(HOURS.get(kind, 0.1)) * float(tiles.size()))
	JobSystem.create_job(world, kind, fields)


static func seed_of(field: Dictionary) -> String:
	return "seed_%s" % str(field.get("crop", "grain"))


static func _jobs_for(world: SimWorld, field_id: int) -> Array[int]:
	var out: Array[int] = []
	var jobs := world.store("jobs")
	var keys: Array = jobs.keys()
	keys.sort()
	for key in keys:
		var job: Dictionary = jobs[key]
		if int(job.get("target", 0)) == field_id and KINDS.has(str(job.get("kind", ""))):
			out.append(int(key))
	return out


# --- job steps (called by JobSystem._drive every 10 ticks) ------------------------

func _step(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var fields := world.store("fields")
	if not fields.has(int(job.get("target", 0))):
		JobSystem.release(world, job_id, "target_invalid")
		return
	var field: Dictionary = fields[int(job.get("target", 0))]
	match str(job.get("stage", "to_site")):
		"to_tool":
			var status := JobSystem.ensure_tool(world, citizen_id, str(job.get("tool", "")))
			if status == "fetching":
				return
			if status == "none":
				JobSystem.release(world, job_id, "no_tool")
				return
			job["stage"] = "to_site"
		"to_item":
			_pick_up_seed(world, job_id, job, record)
		"to_water":
			var water: Variant = WeatherSystem.water_pos(world)
			if water == null:
				JobSystem.release(world, job_id, "no_water")
				return
			if JobSystem._flat_dist(Items.vec(record.get("pos", [])), water) > REACH + 1.0:
				JobSystem._walk_to(world, record, water)
				return
			job["water"] = true
			job["stage"] = "to_site"
		"to_site", "work":
			_work_tiles(world, job_id, job, citizen_id, record, field)
		_:
			JobSystem.release(world, job_id, "bad_stage")


func _pick_up_seed(world: SimWorld, job_id: int, job: Dictionary, record: Dictionary) -> void:
	var items := world.store("items")
	var item_id := int(job.get("item", 0))
	if not items.has(item_id):
		JobSystem.release(world, job_id, "item_gone")
		return
	var pos := Items.slot_position(world, item_id)
	if JobSystem._flat_dist(Items.vec(record.get("pos", [])), pos) > JobSystem.REACH:
		JobSystem._walk_to(world, record, pos)
		return
	var carry := int(record.get("carry", 0))
	var def_id := str((items[item_id] as Dictionary).get("def", ""))
	var want := (job.get("tiles", []) as Array).size()
	if carry == 0 or Items.move_to_container(world, item_id, carry, want) <= 0:
		JobSystem.release(world, job_id, "hands_full")
		return
	Items.release(world, item_id)
	var carried := 0
	for id in Items.stacks_in(world, carry):
		if str((items[id] as Dictionary).get("def", "")) == def_id:
			carried = id
	if carried == 0:
		JobSystem.release(world, job_id, "pickup_failed")
		return
	job["item"] = carried
	job["stage"] = "to_site"


func _work_tiles(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary, field: Dictionary) -> void:
	var kind := str(job.get("kind", ""))
	var tiles: Array = job.get("tiles", [])
	var all: Array = field.get("tiles", [])
	var index := int(job.get("index", 0))
	# Skip tiles that no longer need this work (rain watered them, pests died).
	while index < tiles.size() and not _still_needed(world, kind, all[int(tiles[index])], job):
		index += 1
	job["index"] = index
	if index >= tiles.size():
		_finish(world, job_id, job)
		return
	var tile_index := int(tiles[index])
	var at := tile_pos(field, tile_index)
	if JobSystem._flat_dist(Items.vec(record.get("pos", [])), at) > REACH:
		job["stage"] = "to_site"
		JobSystem._walk_to(world, record, at)
		return
	job["stage"] = "work"
	job["pos"] = Items.arr(at)
	var tool_kind := str(job.get("tool", ""))
	var rate := JobSystem.work_rate(world, citizen_id, "farming", tool_kind, tool_kind == "", 1.0)
	var step := rate * float(JobSystem.DT)
	job["work"] = float(job.get("work", 0.0)) + step
	job["work_total"] = float(job.get("work_total", 0.0)) + step
	if tool_kind != "":
		JobSystem.add_wear(world, citizen_id, step / JobSystem.work_seconds_per_hour(world))
	if float(job.get("work", 0.0)) < maxf(1.0, float(job.get("work_needed", 1.0))):
		return
	job["work"] = 0.0
	if not _apply(world, kind, field, all[tile_index], tile_index, job, citizen_id):
		_finish(world, job_id, job)
		return
	job["index"] = index + 1
	if int(job["index"]) >= tiles.size():
		_finish(world, job_id, job)


static func _still_needed(world: SimWorld, kind: String, t: Dictionary, job: Dictionary) -> bool:
	if kind == "sow":
		return str(t.get("state", "")) == "tilled"   # the season check is for posting only
	if kind == "water":
		return str(t.get("state", "")) in ["sown", "growing", "ripe"] and bool(job.get("water", false))
	return needs(world, kind, t)


## Change one tile. False when the job cannot continue (out of seed).
func _apply(world: SimWorld, kind: String, field: Dictionary, t: Dictionary, index: int, job: Dictionary, citizen_id: int) -> bool:
	var field_id := int(job.get("target", 0))
	match kind:
		"till":
			t["state"] = "tilled"
			t["growth"] = 0.0
			t["health"] = 100.0
		"sow":
			var items := world.store("items")
			var seed := int(job.get("item", 0))
			if not items.has(seed):
				return false
			var record: Dictionary = items[seed]
			record["count"] = int(record.get("count", 0)) - 1
			world.emit("item_consumed", {"id": seed, "def": str(record.get("def", "")), "count": 1})
			if int(record["count"]) <= 0:
				items.erase(seed)
				job["item"] = 0
			t["state"] = "sown"
			t["growth"] = 0.0
			t["health"] = 100.0
		"water":
			t["moist"] = snappedf(minf(100.0, float(t.get("moist", 0.0)) + WATER_GAIN), 0.01)
		"harvest":
			var at := tile_pos(field, index)
			var crop := str(field.get("crop", "grain"))
			# Healthy plants yield 4 as before; stressed ones less (M6).
			var grain := harvest_yield(t)
			Items.spawn(world, crop, grain, at)
			Items.spawn(world, seed_of(field), 2 if float(t.get("health", 0.0)) > 80.0 else 1, at + Vector3(0.4, 0.0, 0.0))
			Items.spawn(world, "thatch", 1, at + Vector3(-0.4, 0.0, 0.0))
			t["state"] = "tilled"
			t["growth"] = 0.0
			t["fert"] = snappedf(maxf(0.0, float(t.get("fert", 55.0)) - FERT_DRAIN), 0.01)
			world.emit("harvested", {"field": field_id, "tile": index, "crop": crop, "by": citizen_id, "count": grain})
		"pull_pests":
			t["pest"] = false
	world.emit("tile_worked", {"field": field_id, "tile": index, "kind": kind, "by": citizen_id})
	return true


func _finish(world: SimWorld, job_id: int, job: Dictionary) -> void:
	_drop_leftover_seed(world, job)
	job["work"] = float(job.get("work_total", 0.0))
	JobSystem.complete(world, job_id)


## Seed still in hand after sowing goes on the ground; a haul job returns it.
static func _drop_leftover_seed(world: SimWorld, job: Dictionary) -> void:
	if str(job.get("kind", "")) != "sow" or str(job.get("stage", "")) == "to_item":
		return
	var seed := int(job.get("item", 0))
	var items := world.store("items")
	if seed == 0 or not items.has(seed):
		return
	var citizen_id := int(job.get("claimant", 0))
	var citizens := world.store("citizens")
	var pos := Items.vec(job.get("pos", []))
	if citizens.has(citizen_id):
		pos = Items.vec((citizens[citizen_id] as Dictionary).get("pos", []))
	Items.release(world, seed)
	Items.move_to_ground(world, seed, pos)
	job["item"] = 0

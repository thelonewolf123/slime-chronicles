extends Node

## Headless checks for M3 sub-step 1: nav, hauling and the job board.

var failures: int = 0


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


## The legacy kingdom spot from meta.json places.spawn, offset like the rest of
## the settlement tests.
func base_pos() -> Vector3:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/meta.json"))
	var at: Array = (parsed as Dictionary)["places"]["spawn"]["at"]
	return Vector3(float(at[0]) - 12.0, 0.0, float(at[1]) + 8.0)


func found(seed_value: int) -> void:
	SimSetup.install()
	Sim.new_world(seed_value)
	SimSetup.prepare_world()
	var reason := Sim.execute(SimCommand.new("found_settlement", {"pos": Items.arr(base_pos()), "food": true, "sawpit": false}, 0))
	if reason != "":
		failures += 1
		print("T FAIL founding_rejected: %s" % reason)


func spawn(def_id: String, offset: Vector3) -> void:
	var pos := base_pos() + offset
	Sim.execute(SimCommand.new("spawn_item", {"def": def_id, "count": 1, "pos": Items.arr(pos)}, 0))


## Six single stacks, 15-25 m from the settlement.
func spawn_loose() -> void:
	var offsets := [
		Vector3(18.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 19.0),
		Vector3(-17.0, 0.0, 9.0),
		Vector3(14.0, 0.0, -16.0),
		Vector3(-15.0, 0.0, -14.0),
		Vector3(22.0, 0.0, 10.0),
	]
	var defs := ["plank", "stone", "plank", "stone", "plank", "stone"]  # planks: nothing consumes them, so conservation is exact
	for i in offsets.size():
		spawn(defs[i], offsets[i])


func totals() -> Dictionary:
	var out: Dictionary = {}
	var items := Sim.world.store("items")
	for key in items:
		var record: Dictionary = items[key]
		var def_id := str(record.get("def", ""))
		out[def_id] = int(out.get(def_id, 0)) + int(record.get("count", 0))
	return out


## Items are conserved except for food, which citizens legitimately eat.
func totals_equal(a: Dictionary, b: Dictionary) -> bool:
	for key in a:
		if str(Defs.item(str(key)).get("category", "")) == "food":
			continue
		if not b.has(key) or int(a[key]) != int(b[key]):
			return false
	for key in b:
		if str(Defs.item(str(key)).get("category", "")) == "food":
			continue
		if not a.has(key):
			return false
	return true


# --- nav ----------------------------------------------------------------------

func check_nav_paths() -> void:
	var nav := SimNav.shared()
	var from := base_pos()
	var to := from + Vector3(60.0, 0.0, 0.0)
	var path := nav.find_path(from, to)
	var ok := path.size() >= 1
	var detail := "waypoints=%d" % path.size()
	for wp in path:
		var p := Vector3(float((wp as Array)[0]), 0.0, float((wp as Array)[1]))
		if not nav.is_walkable(p):
			ok = false
			detail = "unwalkable waypoint %s" % str(p)
			break
	var again := nav.find_path(from, to)
	if path != again:
		ok = false
		detail = "paths differ: %s vs %s" % [str(path), str(again)]
	check("nav_paths", ok, detail)


# --- hauling ------------------------------------------------------------------

## No item is reserved by two jobs, and no two claimed jobs share an item.
func double_claim_problem() -> String:
	var jobs := Sim.world.store("jobs")
	var items := Sim.world.store("items")
	var claimed_items: Dictionary = {}
	var job_status: Dictionary = {}
	for key in jobs:
		var job: Dictionary = jobs[key]
		job_status[int(key)] = str(job.get("status", "open"))
	for key in jobs:
		var job: Dictionary = jobs[key]
		if str(job.get("status", "open")) != "claimed":
			continue
		var item_id := int(job.get("item", 0))
		if item_id == 0:
			continue
		if claimed_items.has(item_id):
			return "item %d claimed by jobs %d and %d" % [item_id, int(claimed_items[item_id]), int(key)]
		claimed_items[item_id] = int(key)
		if items.has(item_id):
			var record: Dictionary = items[item_id]
			if str(record.get("loc", "")) == "ground":
				var reserved := int(record.get("reserved", 0))
				if reserved != 0 and reserved != int(key):
					return "ground item %d reserved by %d, claimed by %d" % [item_id, reserved, int(key)]
	for key in items:
		var item_id := int(key)
		var reserved := int((items[key] as Dictionary).get("reserved", 0))
		if reserved != 0 and job_status.has(reserved) and str(job_status[reserved]) != "claimed":
			return "item %d reserved by non-claimed job %d" % [item_id, reserved]
	return ""


func check_haul_loose_items() -> void:
	found(41)
	spawn_loose()
	var before := totals()
	var problem := ""
	var remaining := Sim.world.clock.ticks_per_day
	while remaining > 0:
		var chunk := mini(50, remaining)
		Sim.step(chunk)
		remaining -= chunk
		problem = double_claim_problem()
		if problem != "":
			break
	check("no_double_claims", problem == "", problem)

	var errors := Items.check_invariants(Sim.world)
	var stored := Items.stockpile_total(Sim.world, "plank") + Items.stockpile_total(Sim.world, "stone")
	var after := totals()
	var conserved := totals_equal(before, after)
	var ok := errors.is_empty() and stored == 6 and conserved
	check("haul_loose_items", ok,
		"errors=%s stored=%d conserved=%s before=%s after=%s" % [
			", ".join(errors), stored, str(conserved), str(before), str(after)])


func check_timeout_releases() -> void:
	found(43)
	spawn("log", Vector3(18.0, 0.0, 0.0))
	Sim.step(10)

	var haul := JobSystem.jobs_of(Sim.world, "haul")
	if haul.is_empty():
		check("timeout_releases", false, "no haul job was created")
		return
	var job_id: int = haul[0]
	var citizen_id: int = CitizenSystem.present(Sim.world)[0]
	if not JobSystem.claim(Sim.world, job_id, citizen_id):
		check("timeout_releases", false, "claim failed")
		return

	# Put the item in the claimant's hands so release has something to drop.
	var jobs := Sim.world.store("jobs")
	var job: Dictionary = jobs[job_id]
	var items := Sim.world.store("items")
	var item_id := int(job.get("item", 0))
	var citizen: Dictionary = Sim.world.store("citizens")[citizen_id]
	var carry := int(citizen.get("carry", 0))
	Items.move_to_container(Sim.world, item_id, carry)
	var carried := 0
	var in_carry := Items.stacks_in(Sim.world, carry)
	if not in_carry.is_empty():
		carried = in_carry[0]
	if carried == 0:
		check("timeout_releases", false, "could not pick the item up")
		return
	job["item"] = carried
	job["stage"] = "to_dest"
	job["claimed_at"] = Sim.world.clock.tick - 100000

	Sim.step(10)
	var after_job: Dictionary = jobs[job_id]
	var dropped := false
	if items.has(carried):
		var record: Dictionary = items[carried]
		dropped = str(record.get("loc", "")) == "ground" and int(record.get("reserved", 0)) == 0
	var errors := Items.check_invariants(Sim.world)
	var ok := str(after_job.get("status", "")) == "open" \
		and int(after_job.get("claimant", -1)) == 0 \
		and int(citizen.get("job", -1)) == 0 \
		and dropped and errors.is_empty()
	check("timeout_releases", ok,
		"status=%s claimant=%d citizen_job=%d dropped=%s errors=%s" % [
			str(after_job.get("status", "")), int(after_job.get("claimant", -1)),
			int(citizen.get("job", -1)), str(dropped), ", ".join(errors)])


func check_tools_in_stores() -> void:
	found(44)
	var totals_now := Items.stockpile_totals(Sim.world)
	var ok := int(totals_now.get("axe_iron", 0)) == 2 \
		and int(totals_now.get("pick_iron", 0)) == 1 \
		and int(totals_now.get("saw_iron", 0)) == 1 \
		and int(totals_now.get("axe_stone", 0)) == 1
	check("tools_in_stores", ok, str(totals_now))


# --- determinism --------------------------------------------------------------

func run_day(seed_value: int, ticks: int) -> String:
	found(seed_value)
	spawn_loose()
	Sim.step(ticks)
	return Sim.world.state_hash()


func check_jobs_determinism() -> void:
	var day := 10800
	var first := run_day(45, day)
	var second := run_day(45, day)
	check("jobs_determinism", first == second, "%s != %s" % [first, second])


func check_save_continuity() -> void:
	var half := 10800 / 2
	var reference := run_day(46, 2 * half)

	found(46)
	spawn_loose()
	Sim.step(half)
	var data: Dictionary = JSON.parse_string(JSON.stringify(Sim.save_data()))
	Sim.load_world(data)
	SimSetup.prepare_world()
	Sim.step(half)
	var after := Sim.world.state_hash()
	check("jobs_save_continuity", reference == after, "%s != %s" % [reference, after])


func on_rejected(_cmd: SimCommand, reason: String) -> void:
	if reason != "":
		failures += 1
		print("T FAIL command_rejected: %s" % reason)


func _ready() -> void:
	Sim.command_rejected.connect(on_rejected)
	check_nav_paths()
	check_haul_loose_items()
	check_timeout_releases()
	check_tools_in_stores()
	check_jobs_determinism()
	check_save_continuity()
	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

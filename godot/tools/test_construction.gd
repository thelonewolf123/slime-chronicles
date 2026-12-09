extends Node

## Headless checks for M4 sub-step 1: designs and construction (sites, deliver
## and build jobs, provides, player delivery and cancellation).

const LONGHOUSE_COST := {"plank": 46, "log": 6, "stone": 10}

var failures: int = 0
var stage_events: Array = []
var built_events: Array = []
var repaired_events: Array = []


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


func found(seed_value: int, sawpit: bool = true) -> void:
	SimSetup.install()
	Sim.new_world(seed_value)
	SimSetup.prepare_world()
	var reason := Sim.execute(SimCommand.new("found_settlement", {
		"pos": Items.arr(base_pos()), "food": true, "sawpit": sawpit,
	}, 0))
	if reason != "":
		failures += 1
		print("T FAIL founding_rejected: %s" % reason)
	stage_events.clear()
	built_events.clear()
	repaired_events.clear()


func tpd() -> int:
	return Sim.world.clock.ticks_per_day


func camp_stockpile() -> int:
	return int(Sim.world.flags.get("settlement", {}).get("stockpile", 0))


func grant(def_id: String, count: int) -> void:
	var reason := Sim.execute(SimCommand.new("spawn_in_container", {
		"container": camp_stockpile(), "def": def_id, "count": count,
	}, 0))
	if reason != "":
		failures += 1
		print("T FAIL grant_rejected %s x%d: %s" % [def_id, count, reason])


func sites() -> Dictionary:
	return Sim.world.store("sites")


func site_record(site_id: int) -> Dictionary:
	return sites().get(site_id, {})


func site_state(site_id: int) -> String:
	return str(site_record(site_id).get("state", ""))


func stake(design: String, pos: Vector3, rot := 0.0) -> String:
	return Sim.execute(SimCommand.new("stake_site", {
		"design": design, "pos": Items.arr(pos), "rot": rot,
	}, -1))


func stake_last(design: String, pos: Vector3, rot := 0.0) -> int:
	var reason := stake(design, pos, rot)
	if reason != "":
		failures += 1
		print("T FAIL stake_rejected %s: %s" % [design, reason])
		return 0
	var ids := ConstructionSystem.sites_of(Sim.world, design)
	return ids[ids.size() - 1] if not ids.is_empty() else 0


## Step in chunks until the site is complete (or the budget runs out).
func step_until_complete(site_id: int, chunks: int, chunk: int) -> bool:
	for _i in chunks:
		Sim.step(chunk)
		if site_state(site_id) == "complete":
			return true
	return site_state(site_id) == "complete"


## A walkable spot dist metres from centre along dir, rotating a little when the
## straight line lands on a blocked cell.
func walkable_spot(centre: Vector3, dir: Vector3, dist: float) -> Vector3:
	var nav := SimNav.shared()
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() < 0.001:
		flat = Vector3(1.0, 0.0, 0.0)
	flat = flat.normalized()
	for i in 8:
		var angle := float(i) * TAU / 8.0
		var turned := Vector3(
			flat.x * cos(angle) - flat.z * sin(angle), 0.0,
			flat.x * sin(angle) + flat.z * cos(angle))
		var spot := centre + turned * dist
		if nav.is_walkable(spot):
			return spot
	return centre + flat * dist


func ground_total(def_id: String) -> int:
	var total := 0
	var items := Sim.world.store("items")
	for key in items:
		var record: Dictionary = items[key]
		if str(record.get("loc", "")) == "ground" and str(record.get("def", "")) == def_id:
			total += int(record.get("count", 0))
	return total


func carry_item(def_id: String) -> int:
	var carry := Items.player_carry(Sim.world)
	for item_id in Items.stacks_in(Sim.world, carry):
		var record: Dictionary = Sim.world.store("items")[item_id]
		if str(record.get("def", "")) == def_id:
			return item_id
	return 0


# --- founding ----------------------------------------------------------------

func check_camp_sawpit() -> void:
	found(71)
	var ids := ConstructionSystem.sites_of(Sim.world, "sawpit", "complete")
	var workshop_ok := false
	if ids.size() == 1:
		var site_pos := Items.vec(site_record(ids[0]).get("pos", []))
		var workshops := Sim.world.store("workshops")
		for key in workshops:
			var workshop: Dictionary = workshops[key]
			if str(workshop.get("kind", "")) == "sawpit" \
					and Items.vec(workshop.get("pos", [])).distance_to(site_pos) < 2.0:
				workshop_ok = true
	check("camp_sawpit_is_building", ids.size() == 1 and workshop_ok,
		"sites=%d workshop=%s" % [ids.size(), str(workshop_ok)])


func check_stake_validation() -> void:
	found(72)
	var sawpit_ids := ConstructionSystem.sites_of(Sim.world, "sawpit", "complete")
	var sawpit_pos := Items.vec(site_record(sawpit_ids[0]).get("pos", []))
	var overlap := stake("hearth", sawpit_pos)
	var unknown := stake("no_such_design", base_pos() + Vector3(30.0, 0.0, 0.0))
	check("stake_validation", overlap != "" and unknown != "",
		"overlap=%s unknown=%s" % [overlap, unknown])


# --- a whole building --------------------------------------------------------

func check_longhouse() -> void:
	found(73, false)
	grant("plank", 120)
	grant("log", 60)
	grant("stone", 40)
	grant("firewood", 40)
	var before := Items.stockpile_totals(Sim.world)
	var site_id := stake_last("longhouse", walkable_spot(base_pos(), Vector3(1.0, 0.0, 0.4), 14.0))
	if site_id == 0:
		check("longhouse_rises", false, "could not stake")
		return
	var done := step_until_complete(site_id, 16, tpd() / 4)
	var after := Items.stockpile_totals(Sim.world)

	var consumed_ok := true
	var detail := "state=%s" % site_state(site_id)
	for def_id in LONGHOUSE_COST:
		var got := int(before.get(def_id, 0)) - int(after.get(def_id, 0))
		detail += " %s=%d/%d" % [def_id, got, LONGHOUSE_COST[def_id]]
		if got != int(LONGHOUSE_COST[def_id]):
			consumed_ok = false

	var stages: Array[int] = []
	var stage_ticks: Array[int] = []
	for event in stage_events:
		if int(event.get("site", 0)) == site_id:
			stages.append(int(event.get("stage", 0)))
			stage_ticks.append(int(event.get("tick", 0)))
	var ordered := stages.size() == 5
	for i in stages.size():
		if i > 0 and stages[i] <= stages[i - 1]:
			ordered = false
	var built := 0
	for event in built_events:
		if int(event.get("site", 0)) == site_id:
			built += 1
	detail += " stages=%s ticks=%s built=%d" % [str(stages), str(stage_ticks), built]
	check("longhouse_rises", done and consumed_ok and ordered and built == 1, detail)


func check_storage_shed() -> void:
	found(74, false)
	grant("plank", 100)
	var site_id := stake_last("storage_shed", walkable_spot(base_pos(), Vector3(-1.0, 0.0, 0.5), 12.0))
	if site_id == 0:
		check("storage_shed_stockpile", false, "could not stake")
		return
	var done := step_until_complete(site_id, 12, tpd() / 4)
	var containers := Sim.world.store("containers")
	var label := str(Defs.design("storage_shed").get("name", "storage_shed"))
	var found_shed := false
	var found_stacks := 0
	for key in containers:
		var record: Dictionary = containers[key]
		if str(record.get("kind", "")) != "stockpile" or str(record.get("label", "")) != label:
			continue
		found_shed = true
		found_stacks = int(record.get("max_stacks", 0))
	check("storage_shed_stockpile", done and found_shed and found_stacks == 30,
		"complete=%s label=%s stacks=%d" % [str(done), label, found_stacks])


# --- player interaction ------------------------------------------------------

func check_player_delivery() -> void:
	found(75, false)
	var carry := Items.player_carry(Sim.world)
	Sim.execute(SimCommand.new("spawn_in_container", {
		"container": carry, "def": "stone", "count": 8,
	}, 0))
	var pos := walkable_spot(base_pos(), Vector3(0.0, 0.0, -1.0), 10.0)
	var site_id := stake_last("hearth", pos)
	if site_id == 0:
		check("player_delivery", false, "could not stake")
		return
	var item_id := carry_item("stone")
	var reason := Sim.execute(SimCommand.new("drop", {
		"item": item_id, "pos": Items.arr(pos),
	}, -1))
	var container := ConstructionSystem.site_container(Sim.world, site_id)
	var delivered := Items.total_in(Sim.world, container, "stone")
	var needs := ConstructionSystem.site_needs(Sim.world, site_id)
	check("player_delivery", reason == "" and delivered == 8 and int(needs.get("stone", 0)) == 0,
		"reason=%s delivered=%d needs=%s" % [reason, delivered, str(needs)])


## A deliver job whose source stack disappears (eaten, consumed elsewhere) must
## not block the site forever: the board drops it and a fresh job is posted.
func check_orphan_deliver() -> void:
	found(77, false)
	grant("stone", 30)
	var pos := walkable_spot(base_pos(), Vector3(1.0, 0.0, 0.0), 12.0)
	var site_id := stake_last("hearth", pos)
	Sim.step(20)
	var victim := 0
	for key in Sim.world.store("jobs"):
		var job: Dictionary = Sim.world.store("jobs")[key]
		if str(job.get("kind", "")) == "deliver" and str(job.get("status", "")) == "open":
			victim = int(job.get("item", 0))
			break
	if victim != 0:
		Sim.world.store("items").erase(victim)   # the stack vanishes under the job
	Sim.step(tpd())
	var site: Dictionary = Sim.world.store("sites").get(site_id, {})
	var progressed := str(site.get("state", "")) == "complete" or int(site.get("stage", 0)) >= 1
	check("orphan_deliver_reposted", victim != 0 and progressed,
		"victim=%d state=%s stage=%s" % [victim, str(site.get("state")), str(site.get("stage"))])


func check_cancel_spills() -> void:
	found(76, false)
	var carry := Items.player_carry(Sim.world)
	Sim.execute(SimCommand.new("spawn_in_container", {
		"container": carry, "def": "stone", "count": 8,
	}, 0))
	var pos := walkable_spot(base_pos(), Vector3(0.0, 0.0, -1.0), 10.0)
	var site_id := stake_last("hearth", pos)
	if site_id == 0:
		check("cancel_spills", false, "could not stake")
		return
	Sim.execute(SimCommand.new("drop", {"item": carry_item("stone"), "pos": Items.arr(pos)}, -1))
	var reason := Sim.execute(SimCommand.new("cancel_site", {"site": site_id}, -1))
	var gone := not sites().has(site_id)
	var spilled := ground_total("stone")
	var errors := Items.check_invariants(Sim.world)
	check("cancel_spills", reason == "" and gone and spilled == 8 and errors.is_empty(),
		"reason=%s gone=%s spilled=%d errors=%s" % [reason, str(gone), spilled, ", ".join(errors)])


# --- decay, repair and sleep -------------------------------------------------

## True when pos is inside the site's footprint, with an extra margin.
func inside_site(site_id: int, pos: Vector3, margin: float) -> bool:
	var site := site_record(site_id)
	if site.is_empty():
		return false
	var centre := Items.vec(site.get("pos", []))
	var fp: Array = site.get("footprint", [1.0, 1.0])
	if fp.size() < 2:
		return false
	var half := Vector2(float(fp[0]), float(fp[1])) * 0.5
	var rot := float(site.get("rot", 0.0))
	var c := cos(rot)
	var s := sin(rot)
	var dx := pos.x - centre.x
	var dz := pos.z - centre.z
	var local_x := dx * c + dz * s
	var local_z := -dx * s + dz * c
	return absf(local_x) <= half.x + margin and absf(local_z) <= half.y + margin


func check_sleep_in_longhouse() -> void:
	found(79, false)
	grant("plank", 120)
	grant("log", 60)
	grant("stone", 40)
	grant("firewood", 40)
	var site_id := stake_last("longhouse", walkable_spot(base_pos(), Vector3(1.0, 0.0, 0.4), 14.0))
	if site_id == 0:
		check("sleep_in_longhouse", false, "could not stake")
		return
	var done := step_until_complete(site_id, 16, tpd() / 4)
	# Let any sleep session that started before the longhouse finished end, so
	# the next decision sees real beds.
	var guard := 0
	while Sim.world.clock.hour() != 6 and guard < 48:
		Sim.step(450)
		guard += 1
	guard = 0
	while Sim.world.clock.hour() != 23 and guard < 48:
		Sim.step(450)
		guard += 1
	var in_bed := 0
	var detail := ""
	for id in CitizenSystem.present(Sim.world):
		var record: Dictionary = Sim.world.store("citizens")[id]
		if int(record.get("bed", 0)) != site_id:
			continue
		if str(record.get("activity", "")) != "sleep":
			detail += " awake:%d" % id
			continue
		if inside_site(site_id, Items.vec(record.get("pos", [])), 2.0):
			in_bed += 1
		else:
			detail += " out:%d" % id
	check("sleep_in_longhouse", done and in_bed >= 6,
		"complete=%s in_bed=%d hour=%d%s" % [str(done), in_bed, Sim.world.clock.hour(), detail])


func check_decay_repair() -> void:
	found(80, false)
	grant("plank", 120)
	grant("log", 60)
	grant("stone", 40)
	grant("firewood", 40)
	var site_id := stake_last("longhouse", walkable_spot(base_pos(), Vector3(1.0, 0.0, 0.4), 14.0))
	if site_id == 0:
		check("decay_repair", false, "could not stake")
		return
	var done := step_until_complete(site_id, 16, tpd() / 4)
	if not done:
		check("decay_repair", false, "longhouse did not complete")
		return
	site_record(site_id)["condition"] = 55.0
	var repair_seen := false
	var guard := 0
	while repaired_events.is_empty() and guard < 48:
		Sim.step(tpd() / 48)
		guard += 1
		if not JobSystem.jobs_of(Sim.world, "repair").is_empty():
			repair_seen = true
	var repaired := 0
	for event in repaired_events:
		if int(event.get("site", 0)) == site_id:
			repaired += 1
	var condition := float(site_record(site_id).get("condition", 0.0))
	check("decay_repair", repair_seen and repaired == 1 and condition >= 99.0,
		"repair_job=%s repaired=%d condition=%.2f" % [str(repair_seen), repaired, condition])


func check_suspended_below_20() -> void:
	found(81, false)
	grant("plank", 100)
	var site_id := stake_last("storage_shed", walkable_spot(base_pos(), Vector3(-1.0, 0.0, 0.5), 12.0))
	if site_id == 0:
		check("suspended_below_20", false, "could not stake")
		return
	var done := step_until_complete(site_id, 12, tpd() / 4)
	if not done:
		check("suspended_below_20", false, "shed did not complete")
		return
	var site := site_record(site_id)
	var stockpile := int(site.get("stockpile", 0))
	site["condition"] = 15.0
	# Run exactly one ConstructionSystem cadence from the current tick.
	var dt := ConstructionSystem.DT
	var wait := (dt - Sim.world.clock.tick % dt) % dt + 1
	Sim.step(wait)
	var containers := Sim.world.store("containers")
	var max_stacks := int((containers[stockpile] as Dictionary).get("max_stacks", -1))
	var used := Items.stacks_in(Sim.world, stockpile).size()
	var room := Items.room_for(Sim.world, stockpile, "stone")
	var suspended := bool(site.get("suspended", false))
	check("suspended_below_20", suspended and max_stacks == used and room == 0,
		"suspended=%s max_stacks=%d used=%d room=%d" % [str(suspended), max_stacks, used, room])


# --- determinism and save continuity ----------------------------------------

func run_construction(seed_value: int) -> String:
	found(seed_value, false)
	grant("plank", 120)
	grant("log", 60)
	grant("stone", 40)
	grant("firewood", 40)
	stake_last("longhouse", walkable_spot(base_pos(), Vector3(1.0, 0.0, 0.4), 14.0))
	Sim.step(tpd() / 4)
	return Sim.world.state_hash()


func check_determinism() -> void:
	var first := run_construction(77)
	var second := run_construction(77)
	check("construction_determinism", first == second, "%s != %s" % [first, second])


func check_save_continuity() -> void:
	var reference := run_construction(78)
	found(78, false)
	grant("plank", 120)
	grant("log", 60)
	grant("stone", 40)
	grant("firewood", 40)
	stake_last("longhouse", walkable_spot(base_pos(), Vector3(1.0, 0.0, 0.4), 14.0))
	Sim.step(tpd() / 8)
	var data: Dictionary = JSON.parse_string(JSON.stringify(Sim.save_data()))
	Sim.load_world(data)
	SimSetup.prepare_world()
	Sim.step(tpd() / 8)
	var after := Sim.world.state_hash()
	check("construction_save_continuity", reference == after, "%s != %s" % [reference, after])


func on_event(event: Dictionary) -> void:
	match str(event.get("type", "")):
		"site_stage":
			stage_events.append(event)
		"building_built":
			built_events.append(event)
		"building_repaired":
			repaired_events.append(event)


func _ready() -> void:
	Sim.sim_event.connect(on_event)
	check_camp_sawpit()
	check_stake_validation()
	check_longhouse()
	check_storage_shed()
	check_player_delivery()
	check_orphan_deliver()
	check_cancel_spills()
	check_sleep_in_longhouse()
	check_decay_repair()
	check_suspended_below_20()
	check_determinism()
	check_save_continuity()
	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

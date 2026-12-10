extends Node

## Headless checks for M3 sub-step 3: workshops, supply and crafting (the
## WorkshopSystem and the supply / craft job kinds).

var failures: int = 0
var crafted_events: int = 0
var crafted_sawpit_events: int = 0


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
	crafted_events = 0
	crafted_sawpit_events = 0


func tpd() -> int:
	return Sim.world.clock.ticks_per_day


func trees() -> Dictionary:
	return Sim.world.store("trees")


func workshops() -> Dictionary:
	return Sim.world.store("workshops")


func settlement() -> Dictionary:
	return Sim.world.flags.get("settlement", {})


func stockpile_id() -> int:
	return int(settlement().get("stockpile", 0))


func mark_tree(tree_id: int, marked: bool = true) -> String:
	return Sim.execute(SimCommand.new("mark_tree", {"tree": tree_id, "marked": marked}, -1))


func tree_state(tree_id: int) -> String:
	return str((trees()[tree_id] as Dictionary).get("state", ""))


## Mark the count nearest standing trees to the settlement.
func mark_nearest(count: int) -> Array[int]:
	var near := NatureSystem.trees_near(Sim.world, base_pos(), 500.0)
	var marked: Array[int] = []
	for tree_id in near:
		if marked.size() >= count:
			break
		if tree_state(tree_id) != "standing":
			continue
		var reason := mark_tree(tree_id)
		if reason != "":
			failures += 1
			print("T FAIL mark_tree_rejected: %s" % reason)
			continue
		marked.append(tree_id)
	return marked


func centroid(ids: Array[int]) -> Vector3:
	var sum := Vector3.ZERO
	for tree_id in ids:
		sum += Items.vec((trees()[tree_id] as Dictionary).get("pos", []))
	return Vector3(sum.x / float(ids.size()), sum.y, sum.z / float(ids.size()))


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


func remove_camp_stockpile() -> void:
	var reason := Sim.execute(SimCommand.new("remove_stockpile", {"id": stockpile_id()}, -1))
	if reason != "":
		failures += 1
		print("T FAIL remove_stockpile_rejected: %s" % reason)


func stake(pos: Vector3) -> void:
	var reason := Sim.execute(SimCommand.new("stake_stockpile", {"pos": Items.arr(pos), "radius": 4.0}, -1))
	if reason != "":
		failures += 1
		print("T FAIL stake_rejected: %s" % reason)


## All units of def_id anywhere in the world.
func def_total(def_id: String) -> int:
	var total := 0
	var items := Sim.world.store("items")
	for key in items:
		var record: Dictionary = items[key]
		if str(record.get("def", "")) == def_id:
			total += int(record.get("count", 0))
	return total


# --- placement ---------------------------------------------------------------

func check_sawpit_placed() -> void:
	found(61)
	var sawpits := 0
	for key in workshops():
		if str((workshops()[key] as Dictionary).get("kind", "")) == "sawpit":
			sawpits += 1
	check("sawpit_placed", sawpits == 1, "sawpits=%d" % sawpits)


# --- the timber chain --------------------------------------------------------

func check_timber_chain() -> void:
	found(62)
	var marked := mark_nearest(6)
	if marked.size() < 6:
		check("timber_chain", false, "only %d trees could be marked" % marked.size())
		return
	# Nothing but time: fell -> haul -> supply -> craft -> haul.
	var chunk := tpd() / 4
	for _i in 12:
		Sim.step(chunk)
	var stored := Items.stockpile_total(Sim.world, "plank")
	var total := def_total("plank")
	var errors := Items.check_invariants(Sim.world)
	var accounted := total == 6 * crafted_sawpit_events
	var ok := stored > 0 and crafted_sawpit_events > 0 and accounted and errors.is_empty()
	check("timber_chain", ok,
		"stored=%d total=%d crafts=%d accounted=%s errors=%s" % [
			stored, total, crafted_sawpit_events, str(accounted), ", ".join(errors)])


# --- logistics distance ------------------------------------------------------

## Same seed, no sawpit (so no crafting eats the logs): world A stakes a store
## 8 m from four marked trees, world B 45 m away, after both drop the camp
## store. After one game day A must hold strictly more logs.
func check_logistics_distance() -> void:
	found(63, false)
	var marked_a := mark_nearest(4)
	if marked_a.size() < 4:
		check("logistics_distance", false, "only %d trees could be marked" % marked_a.size())
		return
	var centre_a := centroid(marked_a)
	remove_camp_stockpile()
	stake(walkable_spot(centre_a, base_pos() - centre_a, 8.0))
	# Measure how fast logs reach the pile, not how many after a fixed time:
	# busy villagers now finish every tree with either pile inside two days.
	var time_a := ticks_to_store(LOGISTICS_LOGS, tpd() * 2)

	found(63, false)
	var marked_b := mark_nearest(4)
	var centre_b := centroid(marked_b) if marked_b.size() == marked_a.size() else centre_a
	remove_camp_stockpile()
	stake(walkable_spot(centre_b, centre_b - base_pos(), 45.0))
	var time_b := ticks_to_store(LOGISTICS_LOGS, tpd() * 2)

	print("T INFO logistics_distance ticks to store %d logs: near=%d far=%d" % [LOGISTICS_LOGS, time_a, time_b])
	check("logistics_distance", time_a >= 0 and (time_b < 0 or time_a < time_b),
		"near=%d far=%d ticks" % [time_a, time_b])


const LOGISTICS_LOGS := 6

## Ticks until the stockpiles hold `count` logs, or -1 if not within `limit`.
func ticks_to_store(count: int, limit: int) -> int:
	var start: int = Sim.world.clock.tick
	while Sim.world.clock.tick - start < limit:
		Sim.step(30)
		if Items.stockpile_total(Sim.world, "log") >= count:
			return Sim.world.clock.tick - start
	return -1


# --- determinism ---------------------------------------------------------------

func run_timber_day(seed_value: int) -> String:
	found(seed_value)
	mark_nearest(6)
	Sim.step(tpd())
	return Sim.world.state_hash()


func check_timber_determinism() -> void:
	var first := run_timber_day(64)
	var second := run_timber_day(64)
	check("timber_determinism", first == second, "%s != %s" % [first, second])


func check_save_continuity() -> void:
	var half := tpd() / 2
	var reference := run_timber_day(65)
	found(65)
	mark_nearest(6)
	Sim.step(half)
	var data: Dictionary = JSON.parse_string(JSON.stringify(Sim.save_data()))
	Sim.load_world(data)
	SimSetup.prepare_world()
	Sim.step(half)
	var after := Sim.world.state_hash()
	check("timber_save_continuity", reference == after, "%s != %s" % [reference, after])


func on_event(event: Dictionary) -> void:
	match str(event.get("type", "")):
		"crafted":
			crafted_events += 1
			if str(event.get("recipe", "")) == "sawpit_planks":
				crafted_sawpit_events += 1


func on_rejected(_cmd: SimCommand, reason: String) -> void:
	if reason != "":
		failures += 1
		print("T FAIL command_rejected: %s" % reason)


func _ready() -> void:
	Sim.sim_event.connect(on_event)
	Sim.command_rejected.connect(on_rejected)
	check_sawpit_placed()
	check_timber_chain()
	check_logistics_distance()
	check_timber_determinism()
	check_save_continuity()
	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

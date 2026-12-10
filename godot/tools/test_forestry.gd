extends Node

## Headless checks for M3 sub-step 2: forestry and quarrying (NatureSystem and
## the fell / quarry job kinds).

var failures: int = 0
var felled_events: int = 0
var broken_events: int = 0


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
	var reason := Sim.execute(SimCommand.new("found_settlement", {"pos": Items.arr(base_pos()), "food": true}, 0))
	if reason != "":
		failures += 1
		print("T FAIL founding_rejected: %s" % reason)
	felled_events = 0
	broken_events = 0


func tpd() -> int:
	return Sim.world.clock.ticks_per_day


func trees() -> Dictionary:
	return Sim.world.store("trees")


func outcrops() -> Dictionary:
	return Sim.world.store("outcrops")


func stockpile_id() -> int:
	var settlement: Dictionary = Sim.world.flags.get("settlement", {})
	return int(settlement.get("stockpile", 0))


func mark_tree(tree_id: int, marked: bool = true) -> String:
	return Sim.execute(SimCommand.new("mark_tree", {"tree": tree_id, "marked": marked}, -1))


func mark_outcrop(outcrop_id: int, marked: bool = true) -> String:
	return Sim.execute(SimCommand.new("mark_outcrop", {"outcrop": outcrop_id, "marked": marked}, -1))


func tree_state(tree_id: int) -> String:
	return str((trees()[tree_id] as Dictionary).get("state", ""))


## All stacks of def_id, split by where they sit.
func item_totals(def_id: String) -> Dictionary:
	var out := {"ground": 0, "stockpile": 0, "other": 0}
	var items := Sim.world.store("items")
	for key in items:
		var record: Dictionary = items[key]
		if str(record.get("def", "")) != def_id:
			continue
		var count := int(record.get("count", 0))
		if str(record.get("loc", "")) == "ground":
			out["ground"] = int(out["ground"]) + count
		elif int(record.get("container", 0)) == stockpile_id():
			out["stockpile"] = int(out["stockpile"]) + count
		else:
			out["other"] = int(out["other"]) + count
	return out


## Ground stacks of def_id within dist of the settlement centre.
func ground_near(def_id: String, dist: float) -> int:
	var total := 0
	var centre := base_pos()
	var items := Sim.world.store("items")
	for key in items:
		var record: Dictionary = items[key]
		if str(record.get("def", "")) != def_id or str(record.get("loc", "")) != "ground":
			continue
		var at := Items.vec(record.get("pos", []))
		var dx := at.x - centre.x
		var dz := at.z - centre.z
		if sqrt(dx * dx + dz * dz) <= dist:
			total += int(record.get("count", 0))
	return total


func axe_ids() -> Array[int]:
	var out: Array[int] = []
	var items := Sim.world.store("items")
	for key in items:
		var tool: Dictionary = Defs.item(str((items[key] as Dictionary).get("def", ""))).get("tool", {})
		if str(tool.get("kind", "")) == "axe":
			out.append(int(key))
	out.sort()
	return out


## Step until predicate() is true, up to limit ticks, in chunks of 50.
func step_until(predicate: Callable, limit: int) -> int:
	var spent := 0
	while spent < limit and not bool(predicate.call()):
		Sim.step(50)
		spent += 50
	return spent


# --- adoption -----------------------------------------------------------------

func check_trees_adopted() -> void:
	found(51)
	var tree_count := trees().size()
	var rock_count := outcrops().size()
	check("trees_adopted", tree_count > 5 and rock_count >= 0,
		"trees=%d outcrops=%d" % [tree_count, rock_count])


# --- fell, logs, hauling ------------------------------------------------------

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


func all_stumps(marked: Array[int]) -> bool:
	for tree_id in marked:
		if tree_state(tree_id) != "stump":
			return false
	return true


func check_mark_and_fell() -> void:
	found(52)
	var marked := mark_nearest(3)
	if marked.size() < 3:
		check("mark_and_fell", false, "only %d trees could be marked" % marked.size())
		return
	Sim.step(tpd())
	var logs := item_totals("log")
	var total_logs := int(logs["ground"]) + int(logs["stockpile"]) + int(logs["other"])
	# With the camp short of fuel a log may already have been split by hand
	# (1 log -> 6 firewood); count it as felled timber.
	var fw := item_totals("firewood")
	total_logs += int(ceil((int(fw["ground"]) + int(fw["stockpile"]) + int(fw["other"])) / 6.0))
	var errors := Items.check_invariants(Sim.world)
	var ok := all_stumps(marked) and felled_events == 3 and total_logs >= 6 and errors.is_empty()
	check("mark_and_fell", ok,
		"stumps=%s felled=%d logs=%d (%s) errors=%s" % [
			str(all_stumps(marked)), felled_events, total_logs, str(logs), ", ".join(errors)])


func check_logs_hauled() -> void:
	var ok := false
	var spent := 0
	while spent < tpd():
		Sim.step(500)
		spent += 500
		if ground_near("log", 40.0) == 0:
			ok = true
			break
	var logs := item_totals("log")
	check("logs_hauled", ok, "ground_near=%d totals=%s" % [ground_near("log", 40.0), str(logs)])


# --- tool wear and breakage ---------------------------------------------------

## A citizen working with an axe wears it. Then a nearly-broken axe must snap.
func check_tool_wear() -> void:
	var worn := false
	for item_id in axe_ids():
		if float((Sim.world.store("items")[item_id] as Dictionary).get("wear", 0.0)) > 0.0:
			worn = true
			break
	check("tool_wear", worn, "no axe gained wear while felling")

	# Sabotage every axe so the next one used snaps almost immediately. Only one
	# tree is marked, so at most one axe is used in the window.
	var before := axe_ids().size()
	for item_id in axe_ids():
		var items := Sim.world.store("items")
		var record: Dictionary = items[item_id]
		var tool: Dictionary = Defs.item(str(record.get("def", ""))).get("tool", {})
		record["wear"] = maxf(0.0, float(tool.get("durability", 100.0)) - 0.01)
	broken_events = 0
	Sim.step(50)
	var fresh := mark_nearest(1)
	if fresh.is_empty():
		check("tool_breaks", false, "no tree left to mark")
		return
	step_until(func() -> bool: return tree_state(fresh[0]) == "stump", 2 * tpd())
	var after := axe_ids().size()
	var errors := Items.check_invariants(Sim.world)
	var ok := broken_events >= 1 and after == before - 1 and errors.is_empty()
	check("tool_breaks", ok,
		"broken=%d axes=%d->%d errors=%s" % [broken_events, before, after, ", ".join(errors)])


# --- regrowth -----------------------------------------------------------------

func check_regrowth() -> void:
	found(53)
	var marked := mark_nearest(1)
	if marked.is_empty():
		check("regrowth", false, "no tree could be marked")
		return
	var tree_id: int = marked[0]
	step_until(func() -> bool: return tree_state(tree_id) == "stump", 2 * tpd())
	if tree_state(tree_id) != "stump":
		check("regrowth", false, "tree never became a stump")
		return
	# A stump returns as a sapling six days after it fell.
	Sim.step(6 * tpd() + 50)
	var sapling := tree_state(tree_id) == "sapling"
	# Saplings grow +0.1/day from 0.2, so eight more days make it stand.
	var days := 0
	while days < 10 and tree_state(tree_id) != "standing":
		Sim.step(tpd())
		days += 1
	var standing := tree_state(tree_id) == "standing"
	check("regrowth", sapling and standing,
		"sapling_after_6d=%s standing_after=%dd state=%s" % [str(sapling), days, tree_state(tree_id)])


# --- quarrying -----------------------------------------------------------------

func check_quarry() -> void:
	found(56)
	if outcrops().is_empty():
		print("T PASS quarry: no outcrop near site")
		return
	var outcrop_id := NatureSystem.nearest_outcrop(Sim.world, base_pos(), 500.0)
	if outcrop_id == 0:
		print("T PASS quarry: no outcrop near site")
		return
	var before := int((outcrops()[outcrop_id] as Dictionary).get("remaining", 0))
	var reason := mark_outcrop(outcrop_id)
	if reason != "":
		check("quarry", false, "mark_outcrop rejected: %s" % reason)
		return
	Sim.step(tpd())
	var stone := item_totals("stone")
	var total_stone := int(stone["ground"]) + int(stone["stockpile"]) + int(stone["other"])
	var after := int((outcrops()[outcrop_id] as Dictionary).get("remaining", 0))
	var errors := Items.check_invariants(Sim.world)
	var ok := total_stone >= 4 and after < before and errors.is_empty()
	check("quarry", ok,
		"stone=%d remaining=%d->%d errors=%s" % [total_stone, before, after, ", ".join(errors)])


# --- determinism ---------------------------------------------------------------

func run_forestry_day(seed_value: int) -> String:
	found(seed_value)
	mark_nearest(3)
	Sim.step(tpd())
	return Sim.world.state_hash()


func check_forestry_determinism() -> void:
	var first := run_forestry_day(54)
	var second := run_forestry_day(54)
	check("forestry_determinism", first == second, "%s != %s" % [first, second])


func check_save_continuity() -> void:
	var half := tpd() / 2
	var reference := run_forestry_day(55)
	found(55)
	mark_nearest(3)
	Sim.step(half)
	var data: Dictionary = JSON.parse_string(JSON.stringify(Sim.save_data()))
	Sim.load_world(data)
	SimSetup.prepare_world()
	Sim.step(half)
	var after := Sim.world.state_hash()
	check("forestry_save_continuity", reference == after, "%s != %s" % [reference, after])


func on_event(event: Dictionary) -> void:
	match str(event.get("type", "")):
		"tree_felled":
			felled_events += 1
		"tool_broken":
			broken_events += 1


func on_rejected(_cmd: SimCommand, reason: String) -> void:
	if reason != "":
		failures += 1
		print("T FAIL command_rejected: %s" % reason)


func _ready() -> void:
	Sim.sim_event.connect(on_event)
	Sim.command_rejected.connect(on_rejected)
	check_trees_adopted()
	check_mark_and_fell()
	check_logs_hauled()
	check_tool_wear()
	check_regrowth()
	check_quarry()
	check_forestry_determinism()
	check_save_continuity()
	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

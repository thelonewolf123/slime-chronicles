extends Node

## Headless checks for the M1 physical item model (Items, ItemsSystem, SimSetup).

var failures: int = 0
var rejected: int = 0


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


func cmd(kind: String, args: Dictionary, actor: int = -1) -> void:
	var c := SimCommand.new(kind, args, actor)
	Sim.submit(c)
	Sim.step(1)


func fresh(seed_value: int) -> void:
	SimSetup.install()
	Sim.new_world(seed_value)
	SimSetup.prepare_world()
	rejected = 0


func all_ids() -> Array[int]:
	var out: Array[int] = []
	for key in Sim.world.store("items"):
		out.append(int(key))
	out.sort()
	return out


func ground_ids() -> Array[int]:
	var out: Array[int] = []
	var items := Sim.world.store("items")
	for key in items:
		var record: Dictionary = items[key]
		if str(record.get("loc", "")) == "ground":
			out.append(int(key))
	out.sort()
	return out


func carried_ids() -> Array[int]:
	var out: Array[int] = []
	var carry := Items.player_carry(Sim.world)
	var items := Sim.world.store("items")
	for key in items:
		var record: Dictionary = items[key]
		if str(record.get("loc", "")) == "container" and int(record.get("container", 0)) == carry:
			out.append(int(key))
	out.sort()
	return out


func def_totals() -> Dictionary:
	var totals: Dictionary = {}
	var items := Sim.world.store("items")
	for key in items:
		var record: Dictionary = items[key]
		var def_id := str(record.get("def", ""))
		totals[def_id] = int(totals.get(def_id, 0)) + int(record.get("count", 0))
	return totals


func totals_equal(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key in a:
		if not b.has(key):
			return false
		if int(a[key]) != int(b[key]):
			return false
	return true


func check_spawn_splits_stacks() -> void:
	fresh(1)
	cmd("spawn_item", {"def": "stone", "count": 25, "pos": [0.0, 0.0, 0.0]}, 0)
	var counts: Array[int] = []
	var items := Sim.world.store("items")
	for id in all_ids():
		var record: Dictionary = items[id]
		counts.append(int(record.get("count", 0)))
	counts.sort()
	check("spawn_splits_stacks", counts == [5, 10, 10], "expected [5, 10, 10], got %s" % str(counts))


func check_pickup_and_carry_limit() -> void:
	fresh(10)
	for def_id in ["log", "stone", "plank", "berries", "thatch"]:
		cmd("spawn_item", {"def": def_id, "count": 1, "pos": [0.0, 0.0, 0.0]}, 0)
	rejected = 0
	var ids := all_ids()
	for id in ids:
		cmd("pickup", {"item": id, "from": [0.0, 0.0, 0.0]})
	var carry := Items.player_carry(Sim.world)
	var carried := Items.stacks_in(Sim.world, carry).size()
	check("pickup_and_carry_limit", carried == 4 and rejected == 1, "carried=%d rejected=%d (expected 4, 1)" % [carried, rejected])


func check_pickup_range() -> void:
	fresh(11)
	cmd("spawn_item", {"def": "stone", "count": 1, "pos": [10.0, 0.0, 0.0]}, 0)
	var ids := all_ids()
	rejected = 0
	cmd("pickup", {"item": ids[0], "from": [0.0, 0.0, 0.0]})
	var record: Dictionary = Sim.world.store("items")[ids[0]]
	check("pickup_range", rejected == 1 and str(record.get("loc", "")) == "ground", "rejected=%d loc=%s" % [rejected, str(record.get("loc", ""))])


func check_drop_into_stockpile() -> void:
	fresh(12)
	cmd("stake_stockpile", {"pos": [5.0, 0.0, 5.0], "radius": 3.0})
	cmd("spawn_item", {"def": "stone", "count": 5, "pos": [0.0, 0.0, 0.0]}, 0)
	var ground := ground_ids()
	cmd("pickup", {"item": ground[0], "from": [0.0, 0.0, 0.0]})
	var carry := Items.player_carry(Sim.world)
	var carried := Items.stacks_in(Sim.world, carry)
	cmd("drop", {"item": carried[0], "pos": [5.5, 0.0, 5.0]})
	var total := Items.stockpile_total(Sim.world, "stone")
	var empty := Items.stacks_in(Sim.world, carry).is_empty()
	check("drop_into_stockpile", total == 5 and empty, "stockpile_total=%d carry_empty=%s" % [total, str(empty)])


func check_drop_outside_is_ground() -> void:
	fresh(13)
	cmd("spawn_item", {"def": "stone", "count": 3, "pos": [0.0, 0.0, 0.0]}, 0)
	var ground := ground_ids()
	cmd("pickup", {"item": ground[0], "from": [0.0, 0.0, 0.0]})
	var carry := Items.player_carry(Sim.world)
	var carried := Items.stacks_in(Sim.world, carry)
	cmd("drop", {"item": carried[0], "pos": [30.0, 0.0, 30.0]})
	var record: Dictionary = Sim.world.store("items")[carried[0]]
	var p := Items.vec(record.get("pos", []))
	var ok := str(record.get("loc", "")) == "ground" and int(record.get("container", 0)) == 0 and p.is_equal_approx(Vector3(30.0, 0.0, 30.0))
	check("drop_outside_is_ground", ok, "loc=%s container=%d pos=%s" % [str(record.get("loc", "")), int(record.get("container", 0)), str(p)])


func check_stockpile_overlap_rejected() -> void:
	fresh(14)
	cmd("stake_stockpile", {"pos": [0.0, 0.0, 0.0], "radius": 3.0})
	rejected = 0
	cmd("stake_stockpile", {"pos": [4.0, 0.0, 0.0], "radius": 3.0})
	var count := Items.stockpiles(Sim.world).size()
	check("stockpile_overlap_rejected", count == 1 and rejected == 1, "stockpiles=%d rejected=%d (expected 1, 1)" % [count, rejected])


func check_consume() -> void:
	fresh(15)
	cmd("stake_stockpile", {"pos": [0.0, 0.0, 0.0], "radius": 3.0})
	var stockpile := Items.stockpiles(Sim.world)[0]
	var leftover := Items.spawn_in(Sim.world, stockpile, "stone", 10)
	var first := Items.consume_from_stockpiles(Sim.world, "stone", 4)
	var after_first := Items.stockpile_total(Sim.world, "stone")
	var second := Items.consume_from_stockpiles(Sim.world, "stone", 7)
	var after_second := Items.stockpile_total(Sim.world, "stone")
	var ok := leftover == 0 and first and after_first == 6 and not second and after_second == 6
	check("consume", ok, "leftover=%d first=%s total=%d second=%s after=%d" % [leftover, str(first), after_first, str(second), after_second])


func check_remove_stockpile_spills() -> void:
	fresh(16)
	cmd("stake_stockpile", {"pos": [0.0, 0.0, 0.0], "radius": 3.0})
	var stockpile := Items.stockpiles(Sim.world)[0]
	Items.spawn_in(Sim.world, stockpile, "stone", 10)
	cmd("remove_stockpile", {"id": stockpile})
	var containers := Sim.world.store("containers")
	var spilled := 0
	var items := Sim.world.store("items")
	for id in all_ids():
		var record: Dictionary = items[id]
		if str(record.get("loc", "")) == "ground":
			spilled += 1
	var ok := not containers.has(stockpile) and spilled == 1 and Items.stockpile_total(Sim.world, "stone") == 0
	check("remove_stockpile_spills", ok, "container_gone=%s spilled=%d total=%d" % [str(not containers.has(stockpile)), spilled, Items.stockpile_total(Sim.world, "stone")])


func run_fuzz() -> void:
	SimSetup.install()
	Sim.new_world(99)
	SimSetup.prepare_world()
	rejected = 0
	var rng := Sim.world.rng("fuzz")
	cmd("stake_stockpile", {"pos": [-4.0, 0.0, 0.0], "radius": 3.0})
	cmd("stake_stockpile", {"pos": [4.0, 0.0, 0.0], "radius": 3.0})
	var defs: Array[String] = ["stone", "log", "plank", "berries", "thatch"]
	for _i in range(40):
		var def_id := defs[rng.randi_range(0, defs.size() - 1)]
		var count := rng.randi_range(1, 5)
		var x := rng.randf_range(-8.0, 8.0)
		var z := rng.randf_range(-8.0, 8.0)
		cmd("spawn_item", {"def": def_id, "count": count, "pos": [x, 0.0, z]}, 0)
	var baseline := def_totals()
	var ok := true
	var detail := ""
	for iteration in range(3000):
		var op := rng.randi_range(0, 2)
		if op == 0:
			var ground := ground_ids()
			if not ground.is_empty():
				var item_id: int = ground[rng.randi_range(0, ground.size() - 1)]
				var record: Dictionary = Sim.world.store("items")[item_id]
				var p := Items.vec(record.get("pos", []))
				cmd("pickup", {"item": item_id, "from": Items.arr(p)})
		elif op == 1:
			var carried := carried_ids()
			if not carried.is_empty():
				var item_id: int = carried[rng.randi_range(0, carried.size() - 1)]
				var pos: Vector3
				var stockpile_ids := Items.stockpiles(Sim.world)
				if rng.chance(0.5) and not stockpile_ids.is_empty():
					var stockpile: int = stockpile_ids[rng.randi_range(0, stockpile_ids.size() - 1)]
					var container: Dictionary = Sim.world.store("containers")[stockpile]
					var centre := Items.vec(container.get("pos", []))
					var spread := float(container.get("radius", 1.0)) * 0.7
					pos = Vector3(centre.x + rng.randf_range(-spread, spread), centre.y, centre.z + rng.randf_range(-spread, spread))
				else:
					pos = Vector3(rng.randf_range(-10.0, 10.0), 0.0, rng.randf_range(-10.0, 10.0))
				cmd("drop", {"item": item_id, "pos": Items.arr(pos)})
		else:
			var ids := all_ids()
			var open_stockpiles := Items.stockpiles(Sim.world)
			if not ids.is_empty() and not open_stockpiles.is_empty():
				var transfer_id: int = ids[rng.randi_range(0, ids.size() - 1)]
				var target_stockpile: int = open_stockpiles[rng.randi_range(0, open_stockpiles.size() - 1)]
				cmd("transfer", {"item": transfer_id, "to": target_stockpile, "count": rng.randi_range(1, 5)})
		if (iteration + 1) % 100 == 0:
			var errors := Items.check_invariants(Sim.world)
			if not errors.is_empty():
				ok = false
				detail = "iteration %d invariants: %s" % [iteration + 1, ", ".join(errors)]
				break
			if not totals_equal(def_totals(), baseline):
				ok = false
				detail = "iteration %d totals %s expected %s" % [iteration + 1, str(def_totals()), str(baseline)]
				break
	check("fuzz_conservation", ok, detail)


func check_save_load_items() -> void:
	# Continues the world left behind by run_fuzz().
	var before := Sim.world.state_hash()
	var data: Dictionary = JSON.parse_string(JSON.stringify(Sim.save_data()))
	Sim.load_world(data)
	SimSetup.prepare_world()
	var after := Sim.world.state_hash()
	var errors := Items.check_invariants(Sim.world)
	var ok := before == after and errors.is_empty()
	var detail := ""
	if before != after:
		detail = "hash %s != %s" % [before, after]
	if not errors.is_empty():
		detail += " invariants: %s" % ", ".join(errors)
	if ok:
		var ground := ground_ids()
		if not ground.is_empty():
			var carry := Items.player_carry(Sim.world)
			var carry_record: Dictionary = Sim.world.store("containers")[carry]
			var max_stacks := int(carry_record.get("max_stacks", 0))
			if Items.stacks_in(Sim.world, carry).size() >= max_stacks:
				var carried := carried_ids()
				if not carried.is_empty():
					cmd("drop", {"item": carried[0], "pos": [100.0, 0.0, 100.0]})
			ground = ground_ids()
			var target: int = ground[0]
			var p := Items.vec(Sim.world.store("items")[target].get("pos", []))
			rejected = 0
			cmd("pickup", {"item": target, "from": Items.arr(p)})
			if rejected != 0:
				ok = false
				detail += " pickup rejected after load"
	check("save_load_items", ok, detail)


func on_rejected(_cmd: SimCommand, _reason: String) -> void:
	rejected += 1


func _ready() -> void:
	Sim.command_rejected.connect(on_rejected)
	check_spawn_splits_stacks()
	check_pickup_and_carry_limit()
	check_pickup_range()
	check_drop_into_stockpile()
	check_drop_outside_is_ground()
	check_stockpile_overlap_rejected()
	check_consume()
	check_remove_stockpile_spills()
	run_fuzz()
	check_save_load_items()
	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

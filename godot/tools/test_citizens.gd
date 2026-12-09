extends Node

## Headless checks for the M2 citizen agents (CitizenSystem).

var failures: int = 0
var rejected: int = 0
var ate_events: int = 0


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


func found(seed_value: int, food: bool) -> void:
	SimSetup.install()
	Sim.new_world(seed_value)
	SimSetup.prepare_world()
	Sim.execute(SimCommand.new("found_settlement", {"pos": [0.0, 0.0, 0.0], "food": food}, 0))
	rejected = 0


func step(count: int) -> void:
	Sim.step(count)


func tpd() -> int:
	return Sim.world.clock.ticks_per_day


func stockpile_id() -> int:
	var settlement: Dictionary = Sim.world.flags.get("settlement", {})
	return int(settlement.get("stockpile", 0))


func food_total() -> int:
	var total := 0
	var items := Sim.world.store("items")
	for item_id in Items.stacks_in(Sim.world, stockpile_id()):
		var record: Dictionary = items[item_id]
		var definition: Dictionary = Defs.item(str(record.get("def", "")))
		if str(definition.get("category", "")) == "food":
			total += int(record.get("count", 0))
	return total


func citizens() -> Dictionary:
	return Sim.world.store("citizens")


func check_founded() -> void:
	found(0, true)
	var present := CitizenSystem.present(Sim.world)
	var total := food_total()
	check("founded_11", present.size() == 11 and total == 90,
		"present=%d food=%d (expected 11, 90)" % [present.size(), total])


func check_needs_decay() -> void:
	found(1, false)
	var start: Dictionary = {}
	for id in CitizenSystem.present(Sim.world):
		var record: Dictionary = citizens()[id]
		start[id] = float((record.get("needs", {}) as Dictionary).get("food", 0.0))
	step(tpd() / 4)
	var ok := true
	var detail := ""
	for id in CitizenSystem.present(Sim.world):
		var record: Dictionary = citizens()[id]
		var now := float((record.get("needs", {}) as Dictionary).get("food", 0.0))
		var drop := float(start[id]) - now
		if drop < 10.0 or drop > 20.0:
			ok = false
			detail = "citizen %d food drop %.3f (expected 10..20)" % [id, drop]
			break
	check("needs_decay", ok, detail)


func check_eat_real_food() -> void:
	found(2, true)
	ate_events = 0
	var before := food_total()
	step(tpd())
	var consumed := before - food_total()
	var critical := float(Defs.need("food").get("critical", 15.0))
	var starving := false
	for id in CitizenSystem.present(Sim.world):
		var record: Dictionary = citizens()[id]
		if float((record.get("needs", {}) as Dictionary).get("food", 0.0)) < critical:
			starving = true
			break
	var ok := consumed == ate_events and consumed > 0 and not starving
	check("eat_real_food", ok,
		"consumed=%d events=%d starving=%s" % [consumed, ate_events, str(starving)])


func check_sleep_at_night() -> void:
	found(3, true)
	var guard := 0
	while Sim.world.clock.hour() != 23 and guard < 48:
		step(450)
		guard += 1
	var sleeping := 0
	for id in CitizenSystem.present(Sim.world):
		var record: Dictionary = citizens()[id]
		if str(record.get("activity", "")) == "sleep":
			sleeping += 1
	check("sleep_at_night", sleeping >= 8, "sleeping=%d of 11 at hour %d" % [sleeping, Sim.world.clock.hour()])


func check_socialise() -> void:
	found(4, true)
	step(2 * tpd())
	var with_opinion := 0
	var has_talk := false
	var max_opinion := 0.0
	for id in CitizenSystem.present(Sim.world):
		var record: Dictionary = citizens()[id]
		var opinions: Dictionary = record.get("opinions", {})
		for other in opinions:
			max_opinion = maxf(max_opinion, float(opinions[other]))
		for other in opinions:
			if float(opinions[other]) > 0.0:
				with_opinion += 1
				break
		for note in record.get("memory", []):
			if str((note as Dictionary).get("text", "")).begins_with("talked with"):
				has_talk = true
	check("socialise", with_opinion >= 3 and has_talk,
		"with_opinion=%d has_talk=%s" % [with_opinion, str(has_talk)])
	# Shared time builds opinion slowly: one gain per half-hour conversation.
	check("opinion_growth_bounded", max_opinion > 0.0 and max_opinion <= 12.0, "max opinion after 2 days = %.1f" % max_opinion)


func check_starving_leave() -> void:
	found(5, false)
	step(6 * tpd())
	var departed: Array[int] = []
	for key in citizens():
		var record: Dictionary = citizens()[key]
		if str(record.get("status", "present")) == "departed":
			departed.append(int(key))
	var ok := not departed.is_empty()
	var detail := "departed=%d (expected at least 1)" % departed.size()
	if ok:
		var target: int = departed[0]
		var pos := Items.vec((citizens()[target] as Dictionary).get("pos", []))
		step(tpd())
		var after := Items.vec((citizens()[target] as Dictionary).get("pos", []))
		if not pos.is_equal_approx(after):
			ok = false
			detail = "departed citizen %d moved from %s to %s" % [target, str(pos), str(after)]
	check("starving_leave", ok, detail)


func check_determinism() -> void:
	found(6, true)
	step(2 * tpd())
	var first := Sim.world.state_hash()
	found(6, true)
	step(2 * tpd())
	var second := Sim.world.state_hash()
	check("determinism", first == second, "%s != %s" % [first, second])


func check_save_continuity() -> void:
	found(7, true)
	step(2 * tpd())
	var reference := Sim.world.state_hash()

	found(7, true)
	step(tpd())
	var data: Dictionary = JSON.parse_string(JSON.stringify(Sim.save_data()))
	Sim.load_world(data)
	SimSetup.prepare_world()
	step(tpd())
	var after := Sim.world.state_hash()
	check("save_continuity", reference == after, "%s != %s" % [reference, after])


func check_item_invariants() -> void:
	found(8, true)
	step(2 * tpd())
	var errors := Items.check_invariants(Sim.world)
	check("item_invariants", errors.is_empty(), ", ".join(errors))


func on_event(event: Dictionary) -> void:
	if str(event.get("type", "")) == "citizen_ate":
		ate_events += 1


func on_rejected(_cmd: SimCommand, _reason: String) -> void:
	rejected += 1


func _ready() -> void:
	Sim.sim_event.connect(on_event)
	Sim.command_rejected.connect(on_rejected)
	check_founded()
	check_needs_decay()
	check_eat_real_food()
	check_sleep_at_night()
	check_socialise()
	check_starving_leave()
	check_determinism()
	check_save_continuity()
	check_item_invariants()
	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

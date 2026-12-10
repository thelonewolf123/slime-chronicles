extends Node

## Headless checks for M6 (docs/specs/m6-engineering.md §6): the irrigation
## concept from drought to a known, taught design; failure modes with findings;
## measured moisture and yield; loss and records; the sawpit retrofit;
## determinism and save continuity.

var failures: int = 0
var events: Array = []


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


func info(text: String) -> void:
	print("T INFO %s" % text)


func base_pos() -> Vector3:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/meta.json"))
	var at: Array = (parsed as Dictionary)["places"]["spawn"]["at"]
	return Vector3(float(at[0]) - 12.0, 0.0, float(at[1]) + 8.0)


func tpd() -> int:
	return Sim.world.clock.ticks_per_day


func found(seed_value: int) -> void:
	SimSetup.install()
	Sim.new_world(seed_value)
	SimSetup.prepare_world()
	var reason := Sim.execute(SimCommand.new("found_settlement", {
		"pos": Items.arr(base_pos()), "food": true, "sawpit": false,
	}, 0))
	if reason != "":
		failures += 1
		print("T FAIL founding_rejected: %s" % reason)
	# Irrigation is a big idea: the village has to trust Ethan before they try
	# it. This test is about the knowledge pipeline, so start them Trusted.
	VillageSystem.add_trust(Sim.world, 50.0, "test: trusted village")
	grant("dried_meat", 400)
	grant("plank", 80)
	grant("stone", 60)
	grant("pick_iron", 2)
	grant("saw_iron", 1)
	events.clear()


func camp_stockpile() -> int:
	return int(Sim.world.flags.get("settlement", {}).get("stockpile", 0))


func grant(def_id: String, count: int) -> void:
	Sim.execute(SimCommand.new("spawn_in_container", {
		"container": camp_stockpile(), "def": def_id, "count": count,
	}, 0))


func cid(key: String) -> int:
	return CitizenSystem.by_key(Sim.world, key)


func concept_state() -> Dictionary:
	return KnowledgeSystem.concept(Sim.world, "concept_irrigation")


## Designate a w x d field at the first spot (from a list of offsets) that validates.
func designate_near(centre: Vector3, w: float, d: float, min_dist := 12.0) -> int:
	for dist in [min_dist, min_dist + 6.0, min_dist + 12.0, min_dist + 18.0, min_dist + 26.0]:
		for i in 16:
			var angle := TAU * float(i) / 16.0
			var pos := centre + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
			var cmd := SimCommand.new("designate_field", {
				"pos": Items.arr(pos), "w": w, "d": d, "rot": 0.0, "crop": "grain",
			}, -1)
			if Sim.validate(cmd) == "" and Sim.execute(cmd) == "":
				var keys: Array = Sim.world.store("fields").keys()
				keys.sort()
				return int(keys[keys.size() - 1])
	failures += 1
	print("T FAIL designate: no valid spot")
	return 0


func tiles(field_id: int) -> Array:
	return (Sim.world.store("fields").get(field_id, {}) as Dictionary).get("tiles", [])


func set_tiles(field_id: int, values: Dictionary) -> void:
	for t in tiles(field_id):
		for k in values:
			(t as Dictionary)[k] = values[k]


func avg(field_id: int, key: String) -> float:
	var all := tiles(field_id)
	var total := 0.0
	for t in all:
		total += float((t as Dictionary).get(key, 0.0))
	return total / maxf(1.0, float(all.size()))


func hold_dry() -> void:
	Sim.world.flags["weather"] = {"rain": false, "since": Sim.world.clock.tick, "day": Sim.world.clock.day()}


## Step in quarter-hour chunks, holding dry weather, until an event of type
## (matching filter) is seen after `since`, or the time runs out. -1 = timeout.
func step_until(type: String, days: float, filter := {}) -> int:
	var start_index := events.size()
	var limit := Sim.world.clock.tick + int(days * float(tpd()))
	while Sim.world.clock.tick < limit:
		hold_dry()
		Sim.step(225)
		for i in range(start_index, events.size()):
			var e: Dictionary = events[i]
			if str(e.get("type", "")) != type:
				continue
			var ok := true
			for k in filter:
				if str(e.get(k, "")) != str(filter[k]):
					ok = false
			if ok:
				return int(e.get("tick", Sim.world.clock.tick))
	return -1


func step_days(days: float) -> void:
	var total := int(days * float(tpd()))
	var done := 0
	while done < total:
		hold_dry()
		var n := mini(450, total - done)
		Sim.step(n)
		done += n


func depart(citizen_id: int) -> void:
	# Through the real path: two days of misery and they leave on their own.
	var record: Dictionary = Sim.world.store("citizens")[citizen_id]
	record["unhappy"] = 3 * tpd()
	for need in ["food", "rest", "social", "safety", "purpose"]:
		(record["needs"] as Dictionary)[need] = 0.0
	for _i in 8:
		Sim.step(90)
		if str(record.get("status", "")) != "present":
			return


## End point just outside the field's edge nearest to `from`.
func field_edge_point(field_id: int, from: Vector3, gap := 1.5) -> Vector3:
	var field: Dictionary = Sim.world.store("fields")[field_id]
	var c := Items.vec(field.get("pos", []))
	var half := FarmSystem.half_extents(field)
	var p := Vector3(clampf(from.x, c.x - half.x, c.x + half.x), 0.0, clampf(from.z, c.z - half.y, c.z + half.y))
	var out := Vector3(from.x - p.x, 0.0, from.z - p.z)
	if out.length() < 0.01:
		out = Vector3(1, 0, 0)
	return p + out.normalized() * gap


## Search intake points around the field: one whose line to the field falls
## within [lo, hi] (per metre) and validates once the brook is moved there.
func find_line(field_id: int, lo: float, hi: float) -> Dictionary:
	var c := Items.vec((Sim.world.store("fields")[field_id] as Dictionary).get("pos", []))
	var saved: Dictionary = (Sim.world.flags.get("river", {}) as Dictionary).duplicate(true)
	for dist in [12.0, 15.0, 18.0, 22.0, 26.0]:
		for i in 24:
			var angle := TAU * float(i) / 24.0
			var from := c + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
			var to := field_edge_point(field_id, from)
			var fall := KnowledgeSystem.fall_of(from, to)
			if is_nan(fall) or fall < lo or fall > hi:
				continue
			Sim.world.flags["river"] = {"pos": Items.arr(from), "flow": 1.0}
			var reason := KnowledgeSystem.validate_line(Sim.world, "test_channel", from, to)
			if reason == "":
				Sim.world.flags["river"] = saved
				return {"from": from, "to": to, "fall": fall}
	Sim.world.flags["river"] = saved
	return {}


func stake_line(design: String, line: Dictionary) -> String:
	return Sim.execute(SimCommand.new("stake_site", {
		"design": design, "from": Items.arr(line["from"]), "to": Items.arr(line["to"]),
	}, -1))


func move_river(pos: Vector3) -> void:
	Sim.execute(SimCommand.new("set_river", {"pos": Items.arr(pos), "flow": 1.0}, 0))


func last_history(event: String) -> Dictionary:
	var history: Array = concept_state().get("history", [])
	for i in range(history.size() - 1, -1, -1):
		if str((history[i] as Dictionary).get("event", "")) == event:
			return history[i]
	return {}


# --- the irrigation pipeline -----------------------------------------------------

func check_pipeline() -> void:
	found(301)
	Sim.world.flags["no_watering"] = true   # measure the channel, not buckets
	check("river_located_at_founding", IrrigationSystem.river_pos(Sim.world) != null,
		"no brook intake found above the camp")
	var field := designate_near(base_pos(), 8.0, 8.0, 14.0)
	var control := designate_near(base_pos(), 8.0, 8.0, 30.0)
	info("field=%d control=%d day=%d season=%s" % [field, control, Sim.world.clock.day(), Sim.world.clock.season()])

	# 1. A drought wilt in the dry season brings the idea back.
	check("concept_latent_at_start", KnowledgeSystem.state_of(Sim.world, "concept_irrigation") == "latent")
	set_tiles(field, {"state": "growing", "growth": 0.4, "health": 55.0, "moist": 12.0})
	Sim.step(90)
	check("concept_remembered_on_wilt", KnowledgeSystem.state_of(Sim.world, "concept_irrigation") == "remembered",
		KnowledgeSystem.state_of(Sim.world, "concept_irrigation"))

	# 2. Pitching: the craft angle leaves Bek cold, the puzzle wins him.
	var bek := cid("garth")
	var trust_before := float(Sim.world.store("citizens")[bek].get("trust", 0.0))
	var craft := KnowledgeSystem.pitch_score(Sim.world, "concept_irrigation", bek, "craft")
	var puzzle := KnowledgeSystem.pitch_score(Sim.world, "concept_irrigation", bek, "puzzle")
	info("pitch scores bek: craft=%.3f puzzle=%.3f" % [craft, puzzle])
	Sim.execute(SimCommand.new("pitch_concept", {"concept": "concept_irrigation", "citizen": bek, "approach": "craft"}, -1))
	var trust_after := float(Sim.world.store("citizens")[bek].get("trust", 0.0))
	check("craft_pitch_refused", KnowledgeSystem.state_of(Sim.world, "concept_irrigation") == "remembered"
		and trust_after < trust_before, "state=%s trust %.1f -> %.1f" % [KnowledgeSystem.state_of(Sim.world, "concept_irrigation"), trust_before, trust_after])
	var again := Sim.validate(SimCommand.new("pitch_concept", {"concept": "concept_irrigation", "citizen": bek, "approach": "puzzle"}, -1))
	check("refusal_cooldown", again != "", "re-pitch the same day was allowed")
	var harl := cid("nina")
	var unskilled := Sim.validate(SimCommand.new("pitch_concept", {"concept": "concept_irrigation", "citizen": harl, "approach": "puzzle"}, -1))
	check("unskilled_cannot_take_it", unskilled != "", "Harl accepted irrigation without engineering")
	step_days(1.0)
	Sim.execute(SimCommand.new("pitch_concept", {"concept": "concept_irrigation", "citizen": bek, "approach": "puzzle"}, -1))
	check("puzzle_pitch_accepted", KnowledgeSystem.state_of(Sim.world, "concept_irrigation") == "accepted"
		and int(concept_state().get("specialist", 0)) == bek, KnowledgeSystem.state_of(Sim.world, "concept_irrigation"))
	var reqs: Dictionary = (Defs.concepts["concept_irrigation"] as Dictionary).get("requirements", {})
	check("requirements_derived", str(reqs.get("text", "")) != "" and not (reqs.get("materials", {}) as Dictionary).is_empty())
	check("channel_not_stakeable_yet", KnowledgeSystem.can_stake(Sim.world, "channel") != "")

	# 3. First attempt: a line with no fall to speak of silts up.
	var flat := find_line(field, -0.05, 0.002)
	check("flat_line_found", not flat.is_empty(), "no level or uphill line near the field")
	if flat.is_empty():
		return
	move_river(flat["from"])
	var reason := stake_line("test_channel", flat)
	check("test_channel_staked", reason == "", reason)
	check("second_experiment_blocked", KnowledgeSystem.can_stake(Sim.world, "test_channel") != "")
	var t1 := step_until("experiment_failed", 4.0)
	var h1 := last_history("experiment")
	info("attempt 1: fall=%.4f %s" % [float(flat["fall"]), str(h1)])
	check("first_attempt_fails_too_shallow", t1 >= 0 and str(h1.get("mode", "")) == "too_shallow",
		"t=%d history=%s" % [t1, str(h1)])
	check("finding_steeper_fall", "steeper_fall" in (concept_state().get("findings", []) as Array))

	# 4. A surveyed intake higher up: good fall, but Bek fits the gate himself.
	var good := find_line(field, 0.01, 0.03)
	check("good_line_found", not good.is_empty(), "no line with a 1-3% fall near the field")
	if good.is_empty():
		return
	move_river(good["from"])
	reason = stake_line("test_channel", good)
	check("retry_staked", reason == "", reason)
	var t2 := step_until("experiment_failed", 4.0)
	var h2 := last_history("experiment")
	info("attempt 2: fall=%.4f %s" % [float(good["fall"]), str(h2)])
	check("second_attempt_gate_leaks", t2 >= 0 and str(h2.get("mode", "")) == "gate_leaks", str(h2))
	check("finding_better_joinery", "better_joinery" in (concept_state().get("findings", []) as Array))

	# 5. Sabine fits the gate: it works, and the test period measures it.
	reason = stake_line("test_channel", good)
	check("third_attempt_staked", reason == "", reason)
	var t3 := step_until("experiment_worked", 4.0)
	var h3 := last_history("experiment")
	info("attempt 3: %s" % str(h3))
	check("retry_succeeds", t3 >= 0 and str(h3.get("result", "")) == "success", str(h3))
	check("concept_testing", KnowledgeSystem.state_of(Sim.world, "concept_irrigation") == "testing")
	var granted := step_until("design_granted", 4.0, {"design": "channel"})
	var test: Dictionary = concept_state().get("test", {})
	info("test gain=%s samples=%d" % [str(test.get("gain", "?")), (test.get("samples", []) as Array).size()])
	check("test_period_passes", granted >= 0 and KnowledgeSystem.state_of(Sim.world, "concept_irrigation") == "known",
		"state=%s gain=%s" % [KnowledgeSystem.state_of(Sim.world, "concept_irrigation"), str(test.get("gain", "?"))])
	check("bek_knows_channel", KnowledgeSystem.proficiency(Sim.world, bek, "channel") >= 1.0)
	check("channel_stakeable", KnowledgeSystem.can_stake(Sim.world, "channel") == "",
		KnowledgeSystem.can_stake(Sim.world, "channel"))

	# 6. Measurably wetter: fed field against the unfed control.
	var fed_m := avg(field, "moist")
	var control_m := avg(control, "moist")
	info("moisture fed=%.1f control=%.1f" % [fed_m, control_m])
	check("irrigated_field_wetter", fed_m >= control_m + 15.0, "fed %.1f control %.1f" % [fed_m, control_m])
	check("field_marked_irrigated", float(Sim.world.store("fields")[field].get("irrigated", 0.0)) > 0.0)
	var flows := IrrigationSystem.flowing(Sim.world)
	check("test_channel_flows", flows.size() >= 1, str(flows))

	# 7. A branch channel from the working one (the design in use).
	var test_site := int(concept_state().get("site", 0))
	var e := IrrigationSystem.ends(Sim.world.store("sites")[test_site])
	var branch_from: Vector3 = e[0].lerp(e[1], 0.5)
	var branch_ok := false
	for i in 8:
		var a := TAU * float(i) / 8.0
		var to := branch_from + Vector3(cos(a), 0.0, sin(a)) * 8.0
		var cmd := SimCommand.new("stake_site", {"design": "channel", "from": Items.arr(branch_from), "to": Items.arr(to)}, -1)
		if Sim.validate(cmd) == "":
			branch_ok = Sim.execute(cmd) == ""
			break
	check("branch_channel_staked", branch_ok, "no valid branch from the test channel")

	# 8. Bek teaches Harl.
	reason = Sim.execute(SimCommand.new("teach", {"teacher": bek, "student": harl, "design": "channel"}, -1))
	check("lesson_planned", reason == "", reason)
	var taught := step_until("design_taught", 3.0, {"student": harl})
	check("bek_teaches_harl", taught >= 0 and KnowledgeSystem.proficiency(Sim.world, harl, "channel") > 0.0,
		"lessons=%s" % str(Sim.world.store("lessons")))

	# 9. A master with a curious mind proposes something Wren never thought of.
	# (It may already have come while the lesson ran.)
	var proposed := 0 if events.any(func(ev): return str(ev.get("type", "")) == "concept_proposed") \
		else step_until("concept_proposed", 3.0, {"concept": "concept_lift_wheel"})
	var since := int(Sim.world.store("citizens")[bek].get("knows_since_channel", 0))
	info("lift-wheel state=%s, bek learned channel at %d" % [KnowledgeSystem.state_of(Sim.world, "concept_lift_wheel"), since])
	check("bek_proposes_lift_wheel", proposed >= 0 and
		int(KnowledgeSystem.concept(Sim.world, "concept_lift_wheel").get("specialist", 0)) == bek,
		KnowledgeSystem.state_of(Sim.world, "concept_lift_wheel"))
	check("invariants_hold", Items.check_invariants(Sim.world).is_empty(), str(Items.check_invariants(Sim.world)))


# --- yield ---------------------------------------------------------------------

func grain_from(field_id: int) -> int:
	var total := 0
	for e in events:
		if str(e.get("type", "")) == "harvested" and int(e.get("field", 0)) == field_id:
			total += int(e.get("count", 0))
	return total


func check_yield() -> void:
	found(302)
	Sim.world.flags["no_watering"] = true
	var fed := designate_near(base_pos(), 8.0, 8.0, 14.0)
	var control := designate_near(base_pos(), 8.0, 8.0, 30.0)
	# The pipeline is proven in check_pipeline; here the irrigation concept is
	# pitched with its findings already learned so the first test channel works.
	var c := concept_state()
	c["state"] = "remembered"
	c["findings"] = ["steeper_fall", "better_joinery"]
	Sim.execute(SimCommand.new("pitch_concept", {"concept": "concept_irrigation", "citizen": cid("garth"), "approach": "puzzle"}, -1))
	var good := find_line(fed, 0.01, 0.03)
	if good.is_empty():
		check("yield_line_found", false, "no line with a good fall")
		return
	move_river(good["from"])
	var reason := stake_line("test_channel", good)
	check("yield_channel_staked", reason == "", reason)
	step_days(9.0)
	var a := grain_from(fed)
	var b := grain_from(control)
	info("yield over 9 dry days: fed=%d control=%d fed_health=%.1f control_health=%.1f" % [a, b, avg(fed, "health"), avg(control, "health")])
	check("irrigation_raises_yield", a >= 24 and float(a) >= float(b) * 1.6 + 8.0, "fed %d control %d" % [a, b])


# --- loss, records, the sawpit retrofit ---------------------------------------

func check_loss_and_records() -> void:
	found(303)
	var sabine := cid("clara")
	check("sabine_holds_sawpit", KnowledgeSystem.proficiency(Sim.world, sabine, "sawpit") >= 1.0)
	check("sawpit_stakeable_with_sabine", KnowledgeSystem.can_stake(Sim.world, "sawpit") == "",
		KnowledgeSystem.can_stake(Sim.world, "sawpit"))
	var bek := cid("garth")
	Sim.execute(SimCommand.new("grant_design", {"citizen": bek, "design": "channel"}, 0))
	check("granted_channel_stakeable", KnowledgeSystem.can_stake(Sim.world, "channel") == "")
	depart(bek)
	Sim.step(90)
	check("bek_departed", str(Sim.world.store("citizens")[bek].get("status", "")) != "present")
	check("untaught_design_lost", KnowledgeSystem.can_stake(Sim.world, "channel") != ""
		and events.any(func(ev): return str(ev.get("type", "")) == "design_lost" and str(ev.get("design", "")) == "channel"),
		"can_stake=%s" % KnowledgeSystem.can_stake(Sim.world, "channel"))
	check("lost_concept_remembered", KnowledgeSystem.state_of(Sim.world, "concept_irrigation") == "remembered")
	depart(sabine)
	Sim.step(90)
	check("sawpit_lost_with_sabine", KnowledgeSystem.can_stake(Sim.world, "sawpit") != "")
	var stake := Sim.validate(SimCommand.new("stake_site", {"design": "sawpit", "pos": Items.arr(base_pos() + Vector3(10, 0, 10)), "rot": 0.0}, -1))
	check("sawpit_stake_rejected", stake != "", "stake validated without a holder")

	# The same story with Nessa writing it down first.
	found(304)
	bek = cid("garth")
	var nessa := cid("ivy")
	Sim.execute(SimCommand.new("grant_design", {"citizen": bek, "design": "channel"}, 0))
	var reason := Sim.execute(SimCommand.new("record_design", {"design": "channel", "scribe": nessa}, -1))
	check("record_planned", reason == "", reason)
	var written := step_until("design_recorded", 3.0, {"design": "channel"})
	check("nessa_records_channel", written >= 0 and KnowledgeSystem.recorded(Sim.world, "channel"),
		"lessons=%s" % str(Sim.world.store("lessons")))
	depart(bek)
	Sim.step(90)
	check("recorded_design_survives", KnowledgeSystem.can_stake(Sim.world, "channel") == ""
		and KnowledgeSystem.state_of(Sim.world, "concept_irrigation") == "known",
		"can_stake=%s state=%s" % [KnowledgeSystem.can_stake(Sim.world, "channel"), KnowledgeSystem.state_of(Sim.world, "concept_irrigation")])
	var harl := cid("nina")
	reason = Sim.execute(SimCommand.new("teach", {"teacher": nessa, "student": harl, "design": "channel"}, -1))
	check("taught_from_record", reason == "", reason)


# --- determinism and saves -----------------------------------------------------

func run_pitched(seed_value: int, days: float) -> String:
	found(seed_value)
	var field := designate_near(base_pos(), 8.0, 8.0, 14.0)
	set_tiles(field, {"state": "growing", "growth": 0.4, "health": 55.0, "moist": 12.0})
	Sim.step(90)
	Sim.execute(SimCommand.new("pitch_concept", {"concept": "concept_irrigation", "citizen": cid("garth"), "approach": "puzzle"}, -1))
	var good := find_line(field, 0.01, 0.03)
	if not good.is_empty():
		move_river(good["from"])
		stake_line("test_channel", good)
	step_days(days)
	return Sim.world.state_hash()


func check_determinism_and_saves() -> void:
	var a := run_pitched(305, 1.5)
	var b := run_pitched(305, 1.5)
	check("knowledge_determinism", a == b, "%s != %s" % [a, b])
	run_pitched(305, 0.75)
	var data: Dictionary = JSON.parse_string(JSON.stringify(Sim.save_data()))
	Sim.load_world(data)
	SimSetup.prepare_world()
	step_days(0.75)
	check("knowledge_save_continuity", Sim.world.state_hash() == a, "%s != %s" % [Sim.world.state_hash(), a])
	check("knowledge_survives_load", KnowledgeSystem.state_of(Sim.world, "concept_irrigation") in ["experiment", "accepted", "testing"]
		and KnowledgeSystem.proficiency(Sim.world, cid("clara"), "sawpit") >= 1.0,
		KnowledgeSystem.state_of(Sim.world, "concept_irrigation"))


func on_event(event: Dictionary) -> void:
	events.append(event)


func _ready() -> void:
	Sim.sim_event.connect(on_event)
	check_pipeline()
	check_yield()
	check_loss_and_records()
	check_determinism_and_saves()
	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

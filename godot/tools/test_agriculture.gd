extends Node

## Headless checks for M5: weather, fields worked tile by tile, drought, rain,
## rootworm, cooking, drying, spoilage, determinism and save continuity.

var failures: int = 0
var events: Array = []


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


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
	# Plenty of non-perishable food so long runs test farming, not famine.
	Sim.execute(SimCommand.new("spawn_in_container", {
		"container": camp_stockpile(), "def": "dried_meat", "count": 400,
	}, 0))
	events.clear()


func camp_stockpile() -> int:
	return int(Sim.world.flags.get("settlement", {}).get("stockpile", 0))


func grant(def_id: String, count: int) -> void:
	Sim.execute(SimCommand.new("spawn_in_container", {
		"container": camp_stockpile(), "def": def_id, "count": count,
	}, 0))


## Designate a w x d field near the camp: the first nearby spot that validates.
func designate(w: float, d: float) -> int:
	for dist in [12.0, 16.0, 20.0, 24.0]:
		for i in 12:
			var angle := TAU * float(i) / 12.0
			var pos := base_pos() + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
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


func count_events(type: String, filter := {}) -> int:
	var n := 0
	for e in events:
		if str(e.get("type", "")) != type:
			continue
		var ok := true
		for k in filter:
			if str(e.get(k, "")) != str(filter[k]):
				ok = false
		if ok:
			n += 1
	return n


## Keep the weather fixed for the current day (overrides the daily roll).
func hold_weather(rain: bool) -> void:
	Sim.world.flags["weather"] = {"rain": rain, "since": Sim.world.clock.tick, "day": Sim.world.clock.day()}


func step_days(days: float, rain := -1) -> void:
	var total := int(days * float(tpd()))
	var chunk := 450
	var done := 0
	while done < total:
		if rain >= 0:
			hold_weather(rain == 1)
		var n := mini(chunk, total - done)
		Sim.step(n)
		done += n


## Jump the clock to the start of a day (fresh world only; nothing has run).
func set_day(day: int, hour := 6.0) -> void:
	var clock := Sim.world.clock
	clock.tick = int((float(day) * 24.0 + hour - clock.start_hour) * float(clock.ticks_per_day) / 24.0)


## Step in half-hour chunks until an event of type has been seen (or days run
## out). Returns the tick it was first seen, or -1.
func step_until(type: String, days: float, filter := {}) -> int:
	var limit := Sim.world.clock.tick + int(days * float(tpd()))
	while Sim.world.clock.tick < limit:
		Sim.step(225)
		for e in events:
			if str(e.get("type", "")) != type:
				continue
			var ok := true
			for k in filter:
				if str(e.get(k, "")) != str(filter[k]):
					ok = false
			if ok:
				return int(e.get("tick", Sim.world.clock.tick))
	return -1


func avg(field_id: int, key: String) -> float:
	var all := tiles(field_id)
	var total := 0.0
	for t in all:
		total += float((t as Dictionary).get(key, 0.0))
	return total / maxf(1.0, float(all.size()))


func states(field_id: int) -> Dictionary:
	var out := {}
	for t in tiles(field_id):
		var s := str((t as Dictionary).get("state", ""))
		out[s] = int(out.get(s, 0)) + 1
	return out


# --- checks ------------------------------------------------------------------------

func check_water_and_validation() -> void:
	found(80)
	var water: Variant = WeatherSystem.water_pos(Sim.world)
	print("T INFO water_pos=%s distance=%.1f" % [str(water), -1.0 if water == null else base_pos().distance_to(water)])
	check("water_source_found", water != null, "no shore within reach of the camp")
	var small := Sim.validate(SimCommand.new("designate_field", {"pos": Items.arr(base_pos() + Vector3(14, 0, 0)), "w": 2.0, "d": 8.0}, -1))
	var on_stores := Sim.validate(SimCommand.new("designate_field", {"pos": Items.arr(base_pos()), "w": 8.0, "d": 8.0}, -1))
	check("field_validation", small != "" and on_stores.contains("stockpile"), "small=%s stores=%s" % [small, on_stores])
	var field := designate(8.0, 8.0)
	var site := Sim.validate(SimCommand.new("stake_site", {"design": "hearth", "pos": Sim.world.store("fields")[field]["pos"], "rot": 0.0}, -1))
	check("no_building_on_field", site.contains("field"), site)


func check_full_season() -> void:
	found(81)
	var seed_before := Items.stockpile_total(Sim.world, "seed_grain")
	var field := designate(8.0, 8.0)
	# Dry season: the camp tills; sowing waits for the wet season (day 6); the
	# crop ripens in about five days and is hauled in by day 14.
	step_days(14.0)
	var tilled := count_events("tile_worked", {"kind": "till"})
	var sown := count_events("tile_worked", {"kind": "sow"})
	var watered := count_events("tile_worked", {"kind": "water"})
	var harvested := count_events("harvested")
	var grain := Items.stockpile_total(Sim.world, "grain")
	var seed_after := Items.stockpile_total(Sim.world, "seed_grain")
	print("T INFO season tilled=%d sown=%d watered=%d harvested=%d grain=%d seed %d->%d states=%s fert=%.1f" % [
		tilled, sown, watered, harvested, grain, seed_before, seed_after, str(states(field)), avg(field, "fert")])
	check("season_tilled_sown", tilled >= 16 and sown >= 16, "tilled=%d sown=%d" % [tilled, sown])
	check("season_harvest_stockpiled", harvested >= 12 and grain >= 24, "harvested=%d grain=%d" % [harvested, grain])
	check("season_seed_returned", seed_after > seed_before - sown, "seed %d -> %d after sowing %d" % [seed_before, seed_after, sown])
	check("season_thatch_source", Items.stockpile_total(Sim.world, "thatch") > 0, "no thatch stockpiled")
	check("season_invariants", Items.check_invariants(Sim.world).is_empty(), str(Items.check_invariants(Sim.world)))


func _drought_field(seed_value: int, watering: bool) -> int:
	found(seed_value)
	var field := designate(8.0, 8.0)
	set_tiles(field, {"state": "growing", "growth": 0.3, "moist": 25.0, "health": 100.0})
	if not watering:
		Sim.world.flags["no_watering"] = true
	return field


func check_drought() -> void:
	var dry := _drought_field(82, false)
	events.clear()
	step_days(2.4, 0)
	var wilted_health := avg(dry, "health")
	step_days(2.4, 0)
	# Count the deaths as they happen: busy farmers re-till and re-sow a
	# withered tile soon after, so the field may already be green again.
	var dead := int(states(dry).get("dead", 0))
	for e in events:
		if str(e.get("type", "")) == "tile_died" and int(e.get("field", 0)) == dry and str(e.get("why", "")) == "withered":
			dead += 1
	var wet := _drought_field(82, true)
	step_days(2.4, 0)
	var watered_health := avg(wet, "health")
	print("T INFO drought dry_health=%.1f dead=%d watered_health=%.1f watered_moist=%.1f" % [wilted_health, dead, watered_health, avg(wet, "moist")])
	check("drought_wilts", wilted_health < 50.0, "health %.1f" % wilted_health)
	check("drought_kills", dead > 0, "states=%s" % str(states(dry)))
	check("watering_saves_crop", watered_health > 70.0, "health %.1f" % watered_health)


func check_rain() -> void:
	found(83)
	set_day(6)   # wet season
	var field := designate(8.0, 8.0)
	set_tiles(field, {"state": "growing", "growth": 0.3, "moist": 30.0})
	Sim.world.flags["no_watering"] = true
	step_days(0.25, 1)
	check("rain_soaks_fields", avg(field, "moist") > 55.0, "moisture %.1f" % avg(field, "moist"))


func check_rootworm() -> void:
	found(84)
	set_day(7)   # wet season, the day before the outbreak
	var field := designate(8.0, 8.0)
	set_tiles(field, {"state": "growing", "growth": 0.2, "moist": 60.0})
	step_days(1.2)
	var outbreaks := count_events("pest_outbreak")
	var cleared := count_events("tile_worked", {"kind": "pull_pests"})
	step_days(0.5)
	var infested := 0
	for t in tiles(field):
		if bool((t as Dictionary).get("pest", false)):
			infested += 1
	check("rootworm_outbreak", outbreaks == 1, "outbreaks=%d" % outbreaks)
	check("pests_pulled", cleared >= 1 and infested == 0, "pulled=%d infested=%d" % [cleared, infested])


func check_cooking() -> void:
	found(85)
	var hearth := ConstructionSystem.place_complete(Sim.world, "hearth", base_pos() + Vector3(0.0, 0.0, -7.0))
	grant("grain", 30)
	grant("root", 10)
	var cooked_at := step_until("crafted", 2.0, {"recipe": "cook_meal"})
	var ate_at := step_until("citizen_ate", 2.0, {"def": "cooked_meal"})
	var bonus := 0
	for cid in CitizenSystem.present(Sim.world):
		if int((Sim.world.store("citizens")[cid] as Dictionary).get("meal_bonus_until", 0)) > Sim.world.clock.tick:
			bonus += 1
	print("T INFO cooking hearth=%d cooked_at=%d ate_at=%d crafted=%d bonus=%d" % [
		hearth, cooked_at, ate_at, count_events("crafted", {"recipe": "cook_meal"}), bonus])
	check("hearth_cooks_meals", cooked_at >= 0, "no cook_meal craft in 2 days")
	check("citizens_eat_meals", ate_at >= 0 and bonus >= 1, "ate_at=%d bonus=%d" % [ate_at, bonus])


func check_drying() -> void:
	found(86)
	ConstructionSystem.place_complete(Sim.world, "drying_rack", base_pos() + Vector3(7.0, 0.0, -6.0))
	var before := Items.stockpile_total(Sim.world, "dried_meat")
	grant("raw_meat", 4)
	var hung_at := step_until("curing_started", 2.0)
	var hours := func(ticks: int) -> float: return float(ticks) * 24.0 / float(tpd())
	step_days(20.0 / 24.0)
	var early := count_events("cured")
	var cured_at := step_until("cured", 0.5)
	print("T INFO drying hung_at=%d cured_at=%d after %.1f h, dried before=%d" % [
		hung_at, cured_at, hours.call(cured_at - hung_at), before])
	check("drying_takes_a_day", hung_at >= 0 and early == 0, "hung_at=%d early=%d" % [hung_at, early])
	check("drying_produces", cured_at >= 0 and absf(hours.call(cured_at - hung_at) - 24.0) < 1.0,
		"cured_at=%d" % cured_at)


func check_spoilage() -> void:
	SimSetup.install()
	Sim.new_world(87)
	SimSetup.prepare_world()
	events.clear()
	var open := Items.make_container(Sim.world, "stockpile", Vector3(0, 0, 0), 3.0, 8, -1, "Open")
	var shed := Items.make_container(Sim.world, "stockpile", Vector3(20, 0, 0), 3.0, 8, -1, "Shed")
	Sim.world.store("containers")[shed]["sheltered"] = true
	Items.spawn_in(Sim.world, open, "berries", 10)
	Items.spawn_in(Sim.world, open, "dried_meat", 10)
	Items.spawn_in(Sim.world, shed, "berries", 10)
	Items.spawn(Sim.world, "berries", 10, Vector3(40, 0, 0))
	step_days(2.2)
	var ground_gone := count_events("item_spoiled", {"def": "berries"}) == 1
	step_days(1.0)
	var open_berries := Items.total_in(Sim.world, open, "berries")
	var shed_berries := Items.total_in(Sim.world, shed, "berries")
	var dried := Items.total_in(Sim.world, open, "dried_meat")
	check("ground_food_rots_first", ground_gone, "spoiled=%d" % count_events("item_spoiled"))
	check("berries_rot_in_open", open_berries == 0, "berries left %d" % open_berries)
	check("shelter_keeps_food", shed_berries == 10 and dried == 10, "shed=%d dried=%d" % [shed_berries, dried])
	# Moving food keeps its age (no refresh by shuffling).
	var item := Items.spawn(Sim.world, "root", 5, Vector3(60, 0, 0))[0]
	Sim.world.store("items")[item]["age"] = 1000.0
	Items.move_to_container(Sim.world, item, open, 5)
	var moved_age := 0.0
	for id in Items.stacks_in(Sim.world, open):
		if str(Sim.world.store("items")[id].get("def", "")) == "root":
			moved_age = float(Sim.world.store("items")[id].get("age", 0.0))
	check("age_survives_moves", is_equal_approx(moved_age, 1000.0), "age %.1f" % moved_age)


func run_farm(seed_value: int, days: float) -> String:
	found(seed_value)
	designate(8.0, 8.0)
	step_days(days)
	return Sim.world.state_hash()


func check_determinism() -> void:
	var a := run_farm(88, 2.0)
	var b := run_farm(88, 2.0)
	check("farm_determinism", a == b, "%s != %s" % [a, b])


func check_save_continuity() -> void:
	var reference := run_farm(89, 2.0)
	found(89)
	designate(8.0, 8.0)
	step_days(1.0)
	var data: Dictionary = JSON.parse_string(JSON.stringify(Sim.save_data()))
	Sim.load_world(data)
	SimSetup.prepare_world()
	step_days(1.0)
	var after := Sim.world.state_hash()
	check("farm_save_continuity", reference == after, "%s != %s" % [reference, after])


func on_event(event: Dictionary) -> void:
	events.append(event)


func _ready() -> void:
	Sim.sim_event.connect(on_event)
	check_water_and_validation()
	check_spoilage()
	check_cooking()
	check_drying()
	check_rain()
	check_rootworm()
	check_drought()
	check_full_season()
	check_determinism()
	check_save_continuity()
	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

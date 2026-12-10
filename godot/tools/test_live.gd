extends Node

## Windowed live test: boots the real game with a real renderer, plays the
## simulation for 600 frames, writes screenshots + a perf report, then checks
## that save/continue rebuilds the sim at (or past) the saved tick and position.
##
## Run: godot res://tools/test_live.tscn --resolution 1280x720 -- <out_dir>
## The first user arg is the output directory (default "user://test_live").

var failures: int = 0
var G
var main
var out_dir: String = "user://test_live"

const PERF_FRAMES := 600


func f(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func pf(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Press an action so the real controller path sees it, let one physics frame
## consume the press, then release and let the release settle.
func tap_action(action: String) -> void:
	Input.action_press(action)
	await pf(2)
	Input.action_release(action)
	await pf(2)


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


func shot(name: String) -> void:
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = out_dir.path_join(name)
	var err: Error = img.save_png(path)
	if err != OK:
		print("T WARN screenshot %s failed: %s" % [path, error_string(err)])
	else:
		print("S screenshot ", path)


## Stockpile totals as a stable, int-normalised dict for JSON comparison.
func _stock_totals(world: SimWorld) -> Dictionary:
	var raw := Items.stockpile_totals(world)
	var out: Dictionary = {}
	var keys: Array = raw.keys()
	keys.sort()
	for key in keys:
		out[str(key)] = int(raw[key])
	return out


## A player standing spot 2 m from the tree where the nearest standing tree is
## still the same one, so the mark action cannot pick a different trunk.
func _mark_stand(tree_id: int, tree_pos: Vector3) -> Vector3:
	var offsets: Array[Vector3] = [
		Vector3(2.0, 0.0, 0.0), Vector3(-2.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, -2.0),
		Vector3(1.5, 0.0, 1.5), Vector3(-1.5, 0.0, 1.5),
		Vector3(1.5, 0.0, -1.5), Vector3(-1.5, 0.0, -1.5),
	]
	for offset in offsets:
		var at := tree_pos + offset
		if NatureSystem.nearest_tree(Sim.world, at, 4.0, "standing") == tree_id:
			return at
	return tree_pos + Vector3(2.0, 0.0, 0.0)


## The state of a sim tree, or "" when the tree is gone.
func _tree_state(tree_id: int) -> String:
	if tree_id == 0 or Sim.world == null:
		return ""
	var trees := Sim.world.store("trees")
	if not trees.has(tree_id):
		return ""
	return str((trees[tree_id] as Dictionary).get("state", ""))


func boot() -> void:
	if main:
		main.queue_free()
		await f(5)
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(20)


func measure_perf() -> void:
	var start_ms: int = Time.get_ticks_msec()
	var start_tick: int = Sim.world.clock.tick
	var sum_fps: float = 0.0
	var sum_process: float = 0.0
	var max_process: float = 0.0
	var sum_draw: float = 0.0
	for _i in range(PERF_FRAMES):
		await get_tree().process_frame
		var process_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sum_fps += Engine.get_frames_per_second()
		sum_process += process_ms
		max_process = maxf(max_process, process_ms)
		sum_draw += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var elapsed_s: float = float(Time.get_ticks_msec() - start_ms) / 1000.0
	var ticks_advanced: int = Sim.world.clock.tick - start_tick
	var allowance: float = maxf(15.0, elapsed_s * 10.0 * 0.25)
	check(
		"sim_realtime",
		ticks_advanced > 0 and absf(float(ticks_advanced) - elapsed_s * 10.0) <= allowance,
		"ticks_advanced=%d expected=%.1f elapsed_s=%.3f" % [ticks_advanced, elapsed_s * 10.0, elapsed_s]
	)
	var report := {
		"avg_fps": sum_fps / float(PERF_FRAMES),
		"avg_process_ms": sum_process / float(PERF_FRAMES),
		"max_process_ms": max_process,
		"avg_draw_calls": sum_draw / float(PERF_FRAMES),
		"static_memory_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"node_count": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"frames": PERF_FRAMES,
		"renderer": RenderingServer.get_video_adapter_name(),
	}
	var report_path: String = out_dir.path_join("perf.json")
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	print("PERF " + JSON.stringify(report))
	shot("play.png")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] != "":
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)

	G = get_tree().root.get_node("Game")
	G.use_test_save_root("test_live")

	await boot()
	await f(60)
	shot("title.png")

	main.menus._start(true)
	await f(30)
	# A new game starts before the settlers arrive (Chapter III); the colony
	# checks below need the camp, so found it now.
	G.ensure_settlement(true)
	await f(5)
	check("sim_world_created", Sim.world != null and Sim.running, "world=%s running=%s" % [str(Sim.world != null), str(Sim.running)])

	await measure_perf()

	# --- M1 items: stake, spawn, pick up, store, and persist through continue ---
	# A new game opens with the intro dialogue, which locks player input; dismiss
	# it through the real advance action so the carry controller receives input.
	var dismiss_tries := 0
	while dismiss_tries < 60 and bool(Game.player.get("input_locked")):
		await tap_action("advance")
		await f(6)
		dismiss_tries += 1
	if dismiss_tries >= 60 and bool(Game.player.get("input_locked")):
		print("T WARN m1 player still input-locked after %d advance taps" % dismiss_tries)

	var p: Vector3 = Game.player.global_position
	var fwd := -Game.player.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()

	await tap_action("stake")
	var stake_tool = Game.player.get_node_or_null("Stake")
	if stake_tool != null:
		stake_tool.choose("stockpile")
		await f(2)
		var stake_reason: String = stake_tool.confirm()
		if stake_reason != "":
			print("T WARN m1 stockpile stake rejected: %s" % stake_reason)
	await f(4)
	check("m1_stockpile_staked", Items.stockpiles(Sim.world).size() >= 1, "stockpiles=%d" % Items.stockpiles(Sim.world).size())

	var stake_ids := Items.stockpiles(Sim.world)
	var centre := Vector3.ZERO
	if not stake_ids.is_empty():
		var stake_record: Dictionary = Sim.world.store("containers")[stake_ids[0]]
		centre = Items.vec(stake_record.get("pos", []))

	Sim.execute(SimCommand.new("spawn_item", {"def": "log", "count": 2, "pos": Items.arr(p + Vector3(0.6, 0, 0))}, 0))
	Sim.execute(SimCommand.new("spawn_item", {"def": "stone", "count": 7, "pos": Items.arr(p + Vector3(-0.6, 0, 0.3))}, 0))
	await f(10)

	var view := main.get_node_or_null("Items") as ItemWorldView
	check(
		"m1_items_visible",
		view != null and view.item_count_nodes() >= 2,
		"view=%s nodes=%d" % [str(view != null), view.item_count_nodes() if view != null else -1]
	)
	shot("items_ground.png")

	await tap_action("pickup")
	await tap_action("pickup")
	check(
		"m1_carrying",
		Items.stacks_in(Sim.world, Items.player_carry(Sim.world)).size() == 2,
		"carried=%d" % Items.stacks_in(Sim.world, Items.player_carry(Sim.world)).size()
	)

	if Game.player.has_method("teleport"):
		Game.player.teleport(centre + Vector3(0, 1, 0))
	else:
		Game.player.global_position = centre + Vector3(0, 1, 0)
	await pf(2)

	var carried := Items.stacks_in(Sim.world, Items.player_carry(Sim.world))
	for item_id in carried:
		var reason: String = Sim.execute(SimCommand.new("drop", {"item": item_id, "pos": Items.arr(centre)}, -1))
		if reason != "":
			print("T WARN m1 drop %d rejected: %s" % [item_id, reason])
	await f(10)
	check(
		"m1_stored",
		Items.stockpile_total(Sim.world, "log") >= 2 and Items.stockpile_total(Sim.world, "stone") >= 7,
		"log=%d stone=%d" % [Items.stockpile_total(Sim.world, "log"), Items.stockpile_total(Sim.world, "stone")]
	)

	await f(30)
	shot("items_stockpile.png")

	# --- M2 citizens: presentation near the settlement, persist through continue ---
	var settlement := CitizenSystem.settlement_pos(Sim.world)
	if Game.player.has_method("teleport"):
		Game.player.teleport(settlement + Vector3(0, 1, -6))
	else:
		Game.player.global_position = settlement + Vector3(0, 1, -6)
	await f(90)
	var cv = main.get_node_or_null("Citizens")
	check(
		"m2_citizens_visible",
		cv != null and cv.body_count() >= 11,
		"view=%s bodies=%d" % [str(cv != null), cv.body_count() if cv != null else -1]
	)
	shot("citizens.png")
	var saved_citizens: int = CitizenSystem.present(Sim.world).size()

	# --- M3 nature: sim-driven trees/stumps, mark input, live felling ---
	if Game.player.has_method("teleport"):
		Game.player.teleport(settlement + Vector3(0, 1, -6))
	else:
		Game.player.global_position = settlement + Vector3(0, 1, -6)
	await f(60)
	var nv = main.get_node_or_null("Nature")
	var wv = main.get_node_or_null("Workshops")
	check(
		"m3_props_replaced",
		nv != null and nv.counts().hidden_props >= 5 and nv.counts().trees >= 5,
		"view=%s counts=%s" % [str(nv != null), str(nv.counts() if nv != null else {})]
	)
	check(
		"m3_sawpit_visible",
		wv != null and wv.workshop_count() >= 1,
		"view=%s workshops=%d" % [str(wv != null), wv.workshop_count() if wv != null else -1]
	)

	var m3_tree: int = NatureSystem.nearest_tree(Sim.world, settlement, 80.0)
	var m3_tree_pos := settlement
	if m3_tree != 0:
		var adopted: Dictionary = Sim.world.store("trees")
		m3_tree_pos = Items.vec((adopted[m3_tree] as Dictionary).get("pos", []))
	var stand := _mark_stand(m3_tree, m3_tree_pos)
	if Game.player.has_method("teleport"):
		Game.player.teleport(stand + Vector3(0, 1, 0))
	else:
		Game.player.global_position = stand + Vector3(0, 1, 0)
	await pf(2)
	await tap_action("mark")
	var m3_marked := false
	if m3_tree != 0:
		var marked_trees: Dictionary = Sim.world.store("trees")
		if marked_trees.has(m3_tree):
			m3_marked = bool((marked_trees[m3_tree] as Dictionary).get("marked", false))
	check(
		"m3_marked_by_input",
		m3_tree != 0 and m3_marked,
		"tree=%d marked=%s" % [m3_tree, str(m3_marked)]
	)

	for _i in 40:
		Sim.step(270)
		await get_tree().process_frame
	# Whether anybody feels like work on the afternoon the tree is marked is a
	# utility roll, so allow half a day of slack rather than making the check a
	# scheduling race. The tree is still expected to fall within ~1.5 days.
	var m3_extra := 0
	while _tree_state(m3_tree) != "stump" and m3_extra < 20:
		Sim.step(270)
		await get_tree().process_frame
		m3_extra += 1
	var m3_state := _tree_state(m3_tree)
	check(
		"m3_tree_felled_live",
		m3_state == "stump" and nv != null and nv.counts().stumps >= 1,
		"state=%s extra_chunks=%d counts=%s" % [m3_state, m3_extra, str(nv.counts() if nv != null else {})]
	)
	if Game.player.has_method("teleport"):
		Game.player.teleport(m3_tree_pos + Vector3(2, 1, -2))
	else:
		Game.player.global_position = m3_tree_pos + Vector3(2, 1, -2)
	await f(30)
	shot("forestry.png")

	# --- M4 construction: stake a lean-to with the tool, citizens build it ---
	var camp := CitizenSystem.settlement_pos(Sim.world)
	var camp_store := camp
	var best_store := INF
	var containers: Dictionary = Sim.world.store("containers")
	for container_id in Items.stockpiles(Sim.world):
		var container: Dictionary = containers[container_id]
		var at := Items.vec(container.get("pos", []))
		var dist := at.distance_to(camp)
		if dist < best_store:
			best_store = dist
			camp_store = at
	Game.grant_stockpiled({"wood": 120, "stone": 60}, camp_store)
	# The frame still wants logs; the tree felled above left them on the ground,
	# which the citizens will haul over while they build.
	var m4_stand := camp + Vector3(28.0, 0.0, 24.0)
	m4_stand.y = Game.height_at(m4_stand.x, m4_stand.z) + 1.0
	if Game.player.has_method("teleport"):
		Game.player.teleport(m4_stand)
	else:
		Game.player.global_position = m4_stand
	await f(30)

	var st = Game.player.get_node("Stake")
	st.open_picker()
	st.choose("lean_to")
	await f(5)
	check("m4_ghost_shown", st.is_placing(), "placing=%s ghost=%s" % [str(st.is_placing()), str(st.ghost_position)])
	var m4_reason: String = st.confirm()
	check(
		"m4_staked_via_tool",
		m4_reason == "" and ConstructionSystem.sites_of(Sim.world, "lean_to").size() >= 1,
		"reason=%s sites=%d" % [m4_reason, ConstructionSystem.sites_of(Sim.world, "lean_to").size()]
	)
	# Long fast-forwards ahead (M4 build, M5 crop): stock preserved food so the
	# camp does not starve out of the test (a real famine is covered elsewhere).
	Sim.execute(SimCommand.new("spawn_in_container", {
		"container": int(Sim.world.flags.get("settlement", {}).get("stockpile", 0)),
		"def": "dried_meat", "count": 600,
	}, 0))
	for _m4 in 180:
		Sim.step(270)
		await get_tree().process_frame
		if ConstructionSystem.sites_of(Sim.world, "lean_to", "complete").size() >= 1:
			break
	var lean_detail := ""
	for sid in ConstructionSystem.sites_of(Sim.world, "lean_to"):
		var site: Dictionary = Sim.world.store("sites")[sid]
		lean_detail += "site %d state=%s stage=%s needs=%s; " % [sid, str(site.get("state")), str(site.get("stage")), str(ConstructionSystem.site_needs(Sim.world, sid))]
	check(
		"m4_built_by_citizens",
		ConstructionSystem.sites_of(Sim.world, "lean_to", "complete").size() >= 1,
		lean_detail + " citizens=%d" % CitizenSystem.present(Sim.world).size()
	)
	var bv = main.get_node_or_null("Buildings")
	check(
		"m4_building_visible",
		bv != null and bv.complete_count() >= 2,
		"view=%s complete=%d" % [str(bv != null), bv.complete_count() if bv != null else -1]
	)
	var lean_pos := Game.design_position("lean_to")
	var lean_view := lean_pos + Vector3(6.0, 1.5, 6.0)
	if Game.player.has_method("teleport"):
		Game.player.teleport(lean_view)
	else:
		Game.player.global_position = lean_view
	await f(30)
	shot("construction.png")

	# --- M5 agriculture: designate a field with the tool, the camp farms it ---
	var m5_reason := "no spot tried"
	for m5_try in 12:
		var angle := TAU * float(m5_try) / 12.0
		var m5_spot := camp + Vector3(cos(angle) * 12.0, 0.0, sin(angle) * 12.0)
		m5_spot.y = Game.height_at(m5_spot.x, m5_spot.z) + 1.0
		if Game.player.has_method("teleport"):
			Game.player.teleport(m5_spot)
		else:
			Game.player.global_position = m5_spot
		Game.player.rotation.y = angle + PI * 0.5
		await f(4)
		st.open_picker()
		st.choose("field")
		await f(3)
		m5_reason = st.confirm()
		if m5_reason == "":
			break
		st.cancel_placement()
	check("m5_field_designated", m5_reason == "" and Sim.world.store("fields").size() >= 1, "reason=%s" % m5_reason)
	var m5_field := 0
	for key in Sim.world.store("fields"):
		m5_field = int(key)
	var m5_grown := false
	for _m5 in 120:
		Sim.step(900)
		await get_tree().process_frame
		if m5_field != 0:
			for t in (Sim.world.store("fields")[m5_field] as Dictionary).get("tiles", []):
				if str((t as Dictionary).get("state", "")) in ["growing", "ripe"]:
					m5_grown = true
		if m5_grown:
			break
	check("m5_crops_grow", m5_grown, "states=%s" % str(Sim.world.store("fields").get(m5_field, {}).get("tiles", []).map(func(t): return t.get("state"))))
	var fv = main.get_node_or_null("Fields")
	if fv != null:
		fv.sync()
	var drawn := 0
	if fv != null:
		for model in ["field_tilled", "field_sprout", "field_grain_young", "field_grain_ripe", "field_grain_wilted", "field_dead"]:
			drawn += fv.tile_count(model)
	check("m5_field_visible", drawn >= 4, "tiles drawn=%d" % drawn)
	if m5_field != 0:
		var fpos := Items.vec(Sim.world.store("fields")[m5_field].get("pos", []))
		var fview := fpos + Vector3(8.0, 0.0, 8.0)
		fview.y = Game.height_at(fview.x, fview.z) + 1.0
		if Game.player.has_method("teleport"):
			Game.player.teleport(fview)
		else:
			Game.player.global_position = fview
		# Face the field: the rig's forward is (-sin yaw, -cos yaw).
		var to_field := fpos - fview
		main.rig.yaw = atan2(-to_field.x, -to_field.z)
		main.rig.pitch = -0.55
	# Judge the field in daylight: noon, no rain (presentation check only).
	Sim.world.clock.set_hour(12.0)
	Sim.execute(SimCommand.new("set_weather", {"rain": false}, 0))
	await f(30)
	shot("fields.png")
	# Drought look: the same field with its plants parched (state restored after
	# the picture; the drought itself is simulated in test_agriculture).
	var m5_saved: Array = []
	if m5_field != 0:
		for t in Sim.world.store("fields")[m5_field].get("tiles", []):
			m5_saved.append((t as Dictionary).duplicate())
			if str((t as Dictionary).get("state", "")) in ["sown", "tilled", "wild"]:
				(t as Dictionary)["state"] = "growing"
				(t as Dictionary)["growth"] = 0.6
			(t as Dictionary)["health"] = 30.0
			(t as Dictionary)["moist"] = 8.0
	if fv != null:
		fv.sync()
	await f(20)
	var wilted_drawn: int = fv.tile_count("field_grain_wilted") if fv != null else 0
	check("m5_wilt_visible", wilted_drawn >= 4, "wilted tiles drawn=%d" % wilted_drawn)
	shot("fields_wilted.png")
	if m5_field != 0:
		Sim.world.store("fields")[m5_field]["tiles"] = m5_saved
	if fv != null:
		fv.sync()
	if fv != null:
		fv.cycle_lens()
		fv.sync()
	await f(10)
	check("m5_lens_overlay", fv != null and FieldWorldView.lens == "moisture", "lens=%s" % FieldWorldView.lens)
	shot("fields_lens.png")
	if fv != null:
		fv.cycle_lens()
		fv.cycle_lens()
	Sim.execute(SimCommand.new("set_weather", {"rain": true}, 0))
	await f(40)
	var weather_view = main.get_node_or_null("Weather")
	check("m5_rain_visible", weather_view != null and weather_view.raining() and (weather_view.get_node("Rain") as GPUParticles3D).emitting, "weather view missing or idle")
	shot("rain.png")
	Sim.execute(SimCommand.new("set_weather", {"rain": false}, 0))

	# --- M6 engineering: pitch through the panel, stake a test channel with the
	# tool, citizens build it and water reaches the field. The drought trigger
	# and the failed attempts are covered headless (test_knowledge_irrigation);
	# here the idea starts remembered with those two findings already learned.
	var m6c := KnowledgeSystem.concept(Sim.world, "concept_irrigation")
	m6c["state"] = "remembered"
	m6c["findings"] = ["steeper_fall", "better_joinery"]
	var kp = main.get_node_or_null("Knowledge")
	tap_action("knowledge")
	await f(10)
	check("m6_panel_opens", kp != null and kp.is_open(), "knowledge panel missing or closed")
	shot("knowledge.png")
	var m6_bek := CitizenSystem.by_key(Sim.world, "garth")
	var m6_pressed := false
	if kp != null:
		for row in kp._rows.get_children():
			if row is HBoxContainer and row.get_child_count() > 1 and row.get_child(0) is Label and (row.get_child(0) as Label).text == KnowledgePanel._name(m6_bek):
				for b in row.get_children():
					if b is Button and (b as Button).text == "The puzzle":
						(b as Button).pressed.emit()
						m6_pressed = true
	await f(5)
	check("m6_pitch_through_panel", m6_pressed and KnowledgeSystem.state_of(Sim.world, "concept_irrigation") == "accepted",
		"pressed=%s state=%s" % [str(m6_pressed), KnowledgeSystem.state_of(Sim.world, "concept_irrigation")])
	shot("knowledge_accepted.png")
	tap_action("knowledge")
	await f(5)
	# Survey: an intake upslope of the field with a 1-3% fall (the brook flag).
	var m6_line := {}
	var m6_field_pos := Items.vec(Sim.world.store("fields").get(m5_field, {}).get("pos", []))
	var m6_saved_river: Dictionary = (Sim.world.flags.get("river", {}) as Dictionary).duplicate(true)
	for m6_dist in [12.0, 15.0, 18.0, 22.0]:
		for m6_i in 24:
			var a6 := TAU * float(m6_i) / 24.0
			var from6 := m6_field_pos + Vector3(cos(a6) * m6_dist, 0.0, sin(a6) * m6_dist)
			var fld: Dictionary = Sim.world.store("fields")[m5_field]
			var half6 := FarmSystem.half_extents(fld)
			var edge := Vector3(clampf(from6.x, m6_field_pos.x - half6.x, m6_field_pos.x + half6.x), 0.0,
				clampf(from6.z, m6_field_pos.z - half6.y, m6_field_pos.z + half6.y))
			var to6 := edge + (Vector3(from6.x - edge.x, 0.0, from6.z - edge.z)).normalized() * 1.5
			var fall6 := KnowledgeSystem.fall_of(from6, to6)
			if is_nan(fall6) or fall6 < 0.01 or fall6 > 0.03:
				continue
			Sim.world.flags["river"] = {"pos": Items.arr(from6), "flow": 1.0}
			if KnowledgeSystem.validate_line(Sim.world, "test_channel", from6 + (to6 - from6).normalized() * 1.2, to6) == "":
				m6_line = {"from": from6, "to": to6}
				break
		if not m6_line.is_empty():
			break
	Sim.world.flags["river"] = m6_saved_river
	check("m6_survey_found_line", not m6_line.is_empty(), "no 1-3% line near the field")
	var m6_reason := "no line"
	if not m6_line.is_empty():
		Sim.execute(SimCommand.new("set_river", {"pos": Items.arr(m6_line["from"]), "flow": 1.0}, 0))
		Sim.execute(SimCommand.new("spawn_in_container", {"container": int(Sim.world.flags["settlement"]["stockpile"]), "def": "plank", "count": 40}, 0))
		Sim.execute(SimCommand.new("spawn_in_container", {"container": int(Sim.world.flags["settlement"]["stockpile"]), "def": "stone", "count": 30}, 0))
		st.choose("test_channel")
		for m6_target in [m6_line["from"], m6_line["to"]]:
			var fwd6: Vector3 = -Game.player.global_transform.basis.z
			fwd6.y = 0.0
			fwd6 = fwd6.normalized()
			var stand6: Vector3 = m6_target - fwd6 * StakeTool.GHOST_DISTANCE
			stand6.y = Game.height_at(stand6.x, stand6.z) + 1.0
			if Game.player.has_method("teleport"):
				Game.player.teleport(stand6)
			else:
				Game.player.global_position = stand6
			await pf(3)
			m6_reason = st.confirm()
			if m6_reason != "":
				break
		await f(5)
	var m6_site := int(KnowledgeSystem.concept(Sim.world, "concept_irrigation").get("site", 0))
	check("m6_test_channel_staked_with_tool", m6_reason == "" and m6_site != 0, "reason=%s" % m6_reason)
	var m6_flowing := false
	for _m6 in 100:
		Sim.step(900)
		await get_tree().process_frame
		var sites6 := Sim.world.store("sites")
		if sites6.has(m6_site) and float((sites6[m6_site] as Dictionary).get("flow", 0.0)) > 0.0:
			m6_flowing = true
			break
	check("m6_channel_built_and_flowing", m6_flowing,
		"state=%s site=%s" % [KnowledgeSystem.state_of(Sim.world, "concept_irrigation"), str(Sim.world.store("sites").get(m6_site, {}))])
	var chv6 = main.get_node_or_null("Channels")
	if chv6 != null:
		chv6.sync()
	if fv != null:
		fv.sync()
	Sim.world.clock.set_hour(12.0)
	Sim.execute(SimCommand.new("set_weather", {"rain": false}, 0))
	if not m6_line.is_empty():
		var m6_mid: Vector3 = (m6_line["from"] as Vector3).lerp(m6_line["to"], 0.5)
		var m6_dir: Vector3 = (m6_line["to"] - m6_line["from"]).normalized()
		var m6_side := Vector3(-m6_dir.z, 0.0, m6_dir.x)
		var m6_view := m6_mid + m6_side * 7.0 - m6_dir * 3.0
		m6_view.y = Game.height_at(m6_view.x, m6_view.z) + 1.0
		if Game.player.has_method("teleport"):
			Game.player.teleport(m6_view)
		else:
			Game.player.global_position = m6_view
		var look6 := m6_mid - m6_view
		main.rig.yaw = atan2(-look6.x, -look6.z)
		main.rig.pitch = -0.5
	await f(40)
	var lined6: int = chv6.count("channel_lined") if chv6 != null else 0
	var water6: int = chv6.count("channel_water") if chv6 != null else 0
	check("m6_channel_visible", lined6 >= 5 and water6 >= 5 and chv6.count("headgate") == 1 and chv6.count("spring_pool") == 1,
		"lined=%d water=%d headgate=%d spring=%d" % [lined6, water6, chv6.count("headgate") if chv6 else -1, chv6.count("spring_pool") if chv6 else -1])
	check("m6_field_irrigated", float(Sim.world.store("fields").get(m5_field, {}).get("irrigated", 0.0)) > 0.0,
		"irrigated=%s" % str(Sim.world.store("fields").get(m5_field, {}).get("irrigated", 0.0)))
	shot("channel.png")
	if fv != null:
		fv.cycle_lens()
		fv.sync()
	await f(10)
	shot("channel_lens.png")
	if fv != null:
		fv.cycle_lens()
		fv.cycle_lens()
	var m6_state_saved := KnowledgeSystem.state_of(Sim.world, "concept_irrigation")
	var saved_fields: int = Sim.world.store("fields").size()

	var stock_before := JSON.stringify(_stock_totals(Sim.world))

	var saved_tick: int = Sim.world.clock.tick
	var saved_pos: Vector3 = Game.player.global_position
	# The felled tree may have regrown during the long fast-forwards; what must
	# persist is its state at save time.
	var saved_tree_state := str((Sim.world.store("trees").get(m3_tree, {}) as Dictionary).get("state", ""))
	Game.save()
	check("slot_written", Saves.has_slot("main"), "no slot at %s" % Saves.slot_path("main"))

	main.queue_free()
	await f(5)
	Game.reset()
	await boot()
	await f(60)
	main.menus._start(false)
	# Freeze sim time while the restored state is compared with the saved one;
	# otherwise a citizen may eat a root in the frames before the checks.
	Sim.speed = 0.0
	await f(30)
	check(
		"continue_restores_sim",
		Sim.world != null and Sim.world.clock.tick >= saved_tick,
		"world=%s tick=%s saved_tick=%d" % [str(Sim.world != null), str(Sim.world.clock.tick if Sim.world else -1), saved_tick]
	)
	check(
		"continue_restores_position",
		Game.player.global_position.distance_to(saved_pos) < 2.0,
		"saved=%s now=%s dist=%.3f" % [str(saved_pos), str(Game.player.global_position), Game.player.global_position.distance_to(saved_pos)]
	)
	check(
		"m1_items_persist",
		JSON.stringify(_stock_totals(Sim.world)) == stock_before,
		"before=%s after=%s" % [stock_before, JSON.stringify(_stock_totals(Sim.world))]
	)
	check("m6_knowledge_persists", KnowledgeSystem.state_of(Sim.world, "concept_irrigation") == m6_state_saved
		and Sim.world.store("sites").has(m6_site),
		"saved=%s now=%s" % [m6_state_saved, KnowledgeSystem.state_of(Sim.world, "concept_irrigation")])
	check("m5_fields_persist", Sim.world.store("fields").size() == saved_fields,
		"before=%d after=%d" % [saved_fields, Sim.world.store("fields").size()])
	check(
		"m2_citizens_persist",
		CitizenSystem.present(Sim.world).size() == saved_citizens,
		"before=%d after=%d" % [saved_citizens, CitizenSystem.present(Sim.world).size()]
	)
	var continued_state := ""
	if Sim.world != null and m3_tree != 0:
		var continued_trees: Dictionary = Sim.world.store("trees")
		if continued_trees.has(m3_tree):
			continued_state = str((continued_trees[m3_tree] as Dictionary).get("state", ""))
	check(
		"m3_stump_persists",
		continued_state == saved_tree_state and continued_state in ["stump", "sapling"],
		"tree=%d saved=%s state=%s" % [m3_tree, saved_tree_state, continued_state]
	)
	check(
		"m4_buildings_persist",
		ConstructionSystem.sites_of(Sim.world, "lean_to", "complete").size() >= 1,
		"sites=%s" % str(ConstructionSystem.sites_of(Sim.world, "lean_to"))
	)
	Sim.speed = 1.0
	shot("continued.png")

	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

extends Node
# Opening-chapter regressions (2026-12-09 player report):
#  A. The intro hollow is empty: no colony (citizens/camp) before Chapter III.
#  B. The Sage of Solitude opens the game (Echo is gone).
#  C. Killing the meadow wolves from afar does not start Lyra's outro; it plays
#     once the player walks up to her.
#  D. Emberfall is a cleared village on bare soil with buildings, not grassland.
#  E. The colony is founded once the herders agree to come (after c3_refugees).
#  F. The slime is the Sculta model with a soft body.
var G; var main; var fails := 0; var first_speakers: Array = []
func f(n: int) -> void:
	for i in n: await get_tree().physics_frame
func tap(a: String) -> void:
	Input.action_press(a); await f(2); Input.action_release(a); await f(2)
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func skip_dialogue() -> void:
	var guard := 0
	while main.dialogue.is_open() and guard < 300:
		await tap("advance"); await f(3); guard += 1
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game"); var E = get_tree().root.get_node("Events")
	G.use_test_save_root("test_intro")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(20)
	E.dialogue_requested.connect(func(lines, _src): if first_speakers.is_empty(): for l in lines: first_speakers.append(l.speaker))
	main.menus._start(true)
	for i in 600:
		if main.dialogue.is_open(): break
		await f(1)
	await skip_dialogue()

	# --- A + B -----------------------------------------------------------------
	check(not Sim.world.flags.has("settlement"), "A no colony in the opening hollow")
	check(CitizenSystem.present(Sim.world).size() == 0, "A no citizens in the opening (%d)" % CitizenSystem.present(Sim.world).size())
	check(first_speakers.has("Sage") and not first_speakers.has("Echo"), "B the Sage speaks in the opening %s" % [first_speakers])

	# --- C ---------------------------------------------------------------------
	main.story.debug_jump("c1_wolves")
	await f(10); await skip_dialogue(); await f(30)
	var lyra = main.story._find_npc("lyra")
	check(lyra != null, "C Lyra is in the meadow")
	var meadow: Vector3 = main.world.place_position("meadow")
	var far := meadow + Vector3(0, 0, 40)
	main.player.teleport(Vector3(far.x, main.world.height_at(far.x, far.z) + 1.0, far.z))
	await f(10)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.kind == "wolf" and e.hp > 0: e.take_hit(99999.0, "water", e.global_position)
	await f(30)
	check(not main.dialogue.is_open() and main.story.outro_pending(), "C outro waits while the player is %.0f m from Lyra" % main.player.global_position.distance_to(lyra.global_position))
	var at: Vector3 = main.story.marker()
	check(at.distance_to(lyra.global_position) < 1.0, "C the marker points at Lyra")
	main.player.teleport(lyra.global_position + Vector3(0, 0.6, 3.0))
	var spoke := false
	for i in 60:
		await f(1)
		if main.dialogue.is_open(): spoke = true; break
	check(spoke and first_speakers.size() > 0, "C walking up to Lyra starts her outro")
	await skip_dialogue(); await f(10)
	check(main.story.current().get("id", "") == "c1_emberfall", "C quest moves on after the outro (%s)" % main.story.current().get("id", ""))

	# --- D ---------------------------------------------------------------------
	var c: Vector3 = main.world.place_position("village")
	var soil := 0; var samples := 0; var hmin := INF; var hmax := -INF
	for dz in range(-20, 21, 5):
		for dx in range(-20, 21, 5):
			var i := int(round((c.x + dx + main.world.half) / main.world.step))
			var j := int(round((c.z + dz + main.world.half) / main.world.step))
			if main.world.biome_data[j * main.world.size + i] in [6, 7]: soil += 1
			samples += 1
			var h: float = main.world.height_at(c.x + dx, c.z + dz)
			hmin = minf(hmin, h); hmax = maxf(hmax, h)
	check(soil == samples, "D Emberfall core is bare soil (%d/%d)" % [soil, samples])
	check(hmax - hmin < 0.6, "D Emberfall ground is level (%.2f m relief)" % (hmax - hmin))
	var props_inside := 0
	for idx in main.world._prop_refs:
		var info: Dictionary = main.world.prop_info(idx)
		var pos: Vector3 = info.get("pos", Vector3.INF) if info.has("pos") else Vector3.INF
		if pos != Vector3.INF and Vector2(pos.x - c.x, pos.z - c.z).length() < 40.0: props_inside += 1
	check(props_inside == 0, "D no trees or bushes inside the clearing (%d)" % props_inside)
	var village = main.world.get_node_or_null("Villages")
	var models := 0
	if village != null:
		models = village.find_children("*", "MeshInstance3D", true, false).size()
	check(models > 40, "D Emberfall has buildings (%d meshes)" % models)

	# --- E ---------------------------------------------------------------------
	main.story.debug_jump("c3_refugees"); await f(10); await skip_dialogue()
	check(not Sim.world.flags.has("settlement"), "E still no colony while the herders decide")
	main.story.debug_jump("c3_hearth"); await f(10); await skip_dialogue(); await f(5)
	check(Sim.world.flags.has("settlement"), "E colony founded once the herders come")

	# --- F ---------------------------------------------------------------------
	var body = main.player.get_node_or_null("Body/Slime")
	check(body is SlimeBody, "F slime uses the soft-body Sculta model")
	# --- G: controller ---------------------------------------------------------
	check(Inputs.shape_stick(Vector2(0.1, 0.0), 1.8) == Vector2.ZERO, "G stick deadzone swallows drift")
	check(is_equal_approx(Inputs.shape_stick(Vector2(1.0, 0.0), 1.8).x, 1.0), "G full tilt reaches full speed")
	var half_tilt: float = Inputs.shape_stick(Vector2(0.5, 0.0), 1.8).x
	check(half_tilt > 0.05 and half_tilt < 0.4, "G look curve is gentle near centre (%.2f at half tilt)" % half_tilt)
	var trig := false
	for ev in InputMap.action_get_events("attack"):
		if ev is InputEventJoypadMotion and ev.axis == JOY_AXIS_TRIGGER_RIGHT: trig = true
	check(trig, "G right trigger fires")
	G.unlock_skill("water_bolt"); G.state.mana = 400; G.state.mana_max = 400
	main.player.input_locked = false
	var shots := [0]
	var count_shot := func(kind, _pos): if kind == "shoot": shots[0] += 1
	E.sfx.connect(count_shot)
	Input.action_press("attack"); await f(60); Input.action_release("attack")
	E.sfx.disconnect(count_shot)
	check(shots[0] >= 3, "G holding attack keeps firing (%d shots in 1 s)" % shots[0])

	print("RESULT fails=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)

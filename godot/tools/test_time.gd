extends Node
# Fast-forward and rest (2026-12-10 player request), plus tutorial hints:
# time speeds 1/2/4/8× (T or Pause › Time) and falls back to 1× in talk or
# danger; at night beside a fire Ethan can rest until morning while the sim
# lives through the night; button hints fade once learned.
var G; var main; var hud; var tc; var fails := 0
func f(n: int) -> void:
	for i in n: await get_tree().process_frame
func secs(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func key(k: int) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = true
	Input.parse_input_event(e); await f(3)
	var r := InputEventKey.new(); r.keycode = k; r.physical_keycode = k; r.pressed = false
	Input.parse_input_event(r); await f(3)
func hints() -> String:
	var out := []
	for row in hud._actions_box.get_children():
		var bits := []
		for n in row.find_children("*", "Label", true, false): bits.append(n.text)
		out.append(" ".join(bits))
	return " | ".join(out) if hud._actions.visible else ""
func clear_talk() -> void:
	for i in 200:
		if not main.dialogue.is_open() and not main.subtitles.is_busy(): return
		Input.action_press("advance"); await f(2); Input.action_release("advance"); await f(4)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("test_time")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(40)
	main.menus._start(true)
	await f(10)
	main.story.debug_jump("c3_fields")
	await f(60)
	await clear_talk()
	hud = main.hud
	tc = main.time_control
	for e in get_tree().get_nodes_in_group("enemies"):   # a quiet camp for the test
		e.queue_free()
	await f(5)

	# --- A: speed control ------------------------------------------------------
	await key(KEY_T)
	check(tc.level == 1 and is_equal_approx(Sim.speed, 2.0), "A T speeds time to ×2 (level %d, Sim.speed %.1f, why '%s')" % [tc.level, Sim.speed, tc.blocked_reason()])
	await key(KEY_T); await key(KEY_T)
	check(is_equal_approx(Sim.speed, 8.0) and tc._badge.visible, "A ×8 shows the fast-forward badge")
	var t0: int = Sim.world.clock.tick
	await secs(1.0)
	var per_sec: int = Sim.world.clock.tick - t0
	check(per_sec > 40, "A at ×8 the sim runs fast (%d ticks in 1 s; ×1 is 10)" % per_sec)
	await key(KEY_T)
	check(tc.level == 0 and is_equal_approx(Sim.speed, 1.0) and not tc._badge.visible, "A a fourth press wraps back to ×1")
	main.menus.open_pause(); await f(4)
	main.menus._time_button.pressed.emit(); await f(2)
	check(tc.level == 1 and main.menus._time_button.text.begins_with("Time  ×2"), "A Pause › Time cycles the speed (%s)" % main.menus._time_button.text)
	main.menus.close_pause(); await f(4)

	# --- B: back to normal when it matters ------------------------------------
	main.story.play_lines([{"s": "Mira", "t": "A word, little slime."}], main.story)
	await secs(0.6)
	check(tc.level == 0, "B a conversation drops time back to ×1")
	await clear_talk()
	tc.set_level(2)
	G.damage(5.0)
	check(tc.level == 0, "B getting hurt drops time back to ×1")
	main.story.play_lines([{"s": "Mira", "t": "Still here."}], main.story)
	await f(4)
	await key(KEY_T)
	check(tc.level == 0, "B time can't be hurried mid-conversation")
	await clear_talk()

	# --- C: rest until morning ------------------------------------------------
	var cpos: Vector3 = CitizenSystem.settlement_pos(Sim.world)
	if ConstructionSystem.sites_of(Sim.world, "hearth", "complete").is_empty():
		Sim.execute(SimCommand.new("place_complete", {"design": "hearth", "pos": Items.arr(cpos + Vector3(6, 0, 0))}, 0))
	var hpos := Items.vec(Sim.world.store("sites")[ConstructionSystem.sites_of(Sim.world, "hearth", "complete")[0]].get("pos", []))
	var near := hpos + Vector3(2.6, 0, 0)
	main.player.teleport(Vector3(near.x, G.height_at(near.x, near.z) + 0.5, near.z))
	main.daynight.skip_to(13.0)
	await secs(0.4)
	check(not tc._interact.enabled and tc.rest_blocked() == "it isn't night yet", "C no resting in the afternoon (%s)" % tc.rest_blocked())
	main.daynight.skip_to(21.5)
	await secs(0.4)
	check(tc._interact.enabled, "C at night by the fire Ethan is offered rest (%s)" % tc.rest_blocked())
	G.state.hp = 30.0
	var day0: int = Sim.world.clock.day()
	var tick0: int = Sim.world.clock.tick
	tc._interact.interact(main.player)
	await f(2)
	check(tc.resting and main.player.input_locked and Sim.speed > 50.0, "C resting locks Ethan and runs the night fast")
	for i in 40:
		if not tc.resting: break
		await secs(0.5)
	var h: float = Sim.world.clock.hour_f()
	check(not tc.resting and h >= 6.0 and h < 7.0, "C he wakes at dawn (%.2f)" % h)
	check(Sim.world.clock.day() == day0 + 1 and Sim.world.clock.tick - tick0 > 3500, "C the whole night was simulated (%d ticks)" % (Sim.world.clock.tick - tick0))
	check(float(G.state.hp) > 90.0, "C a night's rest heals him (hp %.0f)" % float(G.state.hp))
	check(not main.player.input_locked and is_equal_approx(Sim.speed, 1.0), "C after waking he can move and time is ×1")
	var far := hpos + Vector3(30, 0, 30)
	main.player.teleport(Vector3(far.x, G.height_at(far.x, far.z) + 0.5, far.z))
	main.daynight.skip_to(22.0)
	await secs(0.4)
	check(not tc._interact.enabled and tc.rest_blocked() == "rest beside a fire or a bed", "C out in the open there is no resting (%s)" % tc.rest_blocked())
	main.daynight.skip_to(10.0)

	# --- D: hints are a tutorial ----------------------------------------------
	var spot := hpos + Vector3(-6, 0, 6)
	main.player.teleport(Vector3(spot.x, G.height_at(spot.x, spot.z) + 0.5, spot.z))
	await f(10)
	var seen: Dictionary = hud._hints_seen()
	seen.clear()
	G.add_resources({"firewood": 2}, main.player.global_position)
	await secs(0.6)
	for iid in Sim.world.store("items"):   # stand on it (the hillside can slide him off)
		var it: Dictionary = Sim.world.store("items")[iid]
		if str(it.get("def", "")) == "firewood" and str(it.get("loc", "")) == "ground":
			var ip := Items.vec(it.get("pos", []))
			main.player.teleport(ip + Vector3(0.6, 0.4, 0))
	await secs(0.5)
	check(hints().contains("Pick up Firewood"), "D a new player is shown the pick-up button (%s)" % hints())
	await secs(HUD_WINDOW())
	check(not hints().contains("Pick up"), "D the hint goes away after a few seconds (%s)" % hints())
	seen["pickup"] = 3
	hud._hint_since.clear()
	await secs(0.4)
	check(not hints().contains("Pick up"), "D once learned it is not shown again (%s)" % hints())
	G.state.settings["hints_mode"] = "always"
	await secs(0.4)
	check(hints().contains("Pick up Firewood"), "D 'Always show button hints' brings them back")
	G.state.settings["hints_mode"] = "learning"
	# Using the action counts toward learning it.
	seen.erase("drop")
	# Fresh firewood at his feet (villagers soon claim loose wood to haul).
	G.add_resources({"firewood": 1}, main.player.global_position + Vector3(0.3, 0, 0))
	await f(3)
	main.player.get_node("Carry")._pickup()
	await f(4)
	main.player.get_node("Carry")._drop()
	await f(4)
	check(int(seen.get("drop", 0)) + int(seen.get("store", 0)) == 1 and int(seen.get("pickup", 0)) == 4, "D picking up and dropping count toward learning (%s)" % seen)

	print("RESULT fails=%d" % fails)
	get_tree().quit()

func HUD_WINDOW() -> float:
	return hud.HINT_WINDOW + 0.6

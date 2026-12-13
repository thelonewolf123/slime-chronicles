extends Node
# Immersion pass (2026-12-13): game feel, ambience and place names.
#  A. A hit flashes the enemy, sprays sparks, and the hit-stop always lets go.
#  B. The "Camera shake" setting really turns shake off.
#  C. A kill bursts, and time scale is back to normal afterwards.
#  D. Moving squelches, landing puffs dust.
#  E. Motes by day, fireflies by night, neither in rain; rain plays its loop.
#  F. Birds sing by day on the ambient pool.
#  G. Fight music comes in near an engaged enemy and lets go after it is gone.
#  H. Walking into a named place shows its banner once as a new place.
var G; var E; var main; var fails := 0
var sfx_log: Array[String] = []

func f(n: int) -> void:
	for i in n: await get_tree().physics_frame
func pf(n: int) -> void:
	for i in n: await get_tree().process_frame
func tap(a: String) -> void:
	Input.action_press(a); await f(2); Input.action_release(a); await f(2)
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func count_named(prefix: String) -> int:
	var group := "juice_dust" if prefix == "DustRing" else "juice_fx"
	var n := 0
	for c in get_tree().get_nodes_in_group(group):
		if prefix == "DustRing" or not c.is_in_group("juice_dust"): n += 1
	return n

func overlay_count(root: Node) -> int:
	var n := 0
	if root is MeshInstance3D and (root as MeshInstance3D).material_overlay != null: n += 1
	for c in root.get_children(): n += overlay_count(c)
	return n

func spawn(kind: String, at: Vector3) -> Enemy:
	var e := Enemy.new(); e.configure(kind)
	e.home = Vector3(at.x, main.world.height_at(at.x, at.z), at.z)
	main.add_child(e)
	e.global_position = e.home + Vector3(0, 0.5, 0)
	return e

func open_ground(key: String) -> Vector3:
	var p: Vector3 = main.world.place_position(key)
	return Vector3(p.x, main.world.height_at(p.x, p.z) + 1.0, p.z)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game"); E = get_tree().root.get_node("Events")
	G.use_test_save_root("test_immersion")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(20)
	main.menus._start(true)
	E.sfx.connect(func(n: String, _a: Vector3) -> void: sfx_log.append(n))
	for i in 600:
		if main.dialogue.is_open(): break
		await f(1)
	while main.dialogue.is_open(): await tap("advance"); await f(4)
	main.story.set_process(false); main.story.set_physics_process(false)
	G.state.hp_max = 4000; G.state.hp = 4000
	var ambience: AmbienceView = main.get_node("Ambience")
	var banner: PlaceBanner = main.get_node("PlaceBanner")
	G.state.time = 12.0

	# --- A: hit feedback ---------------------------------------------------------
	var base := open_ground("meadow")
	main.player.teleport(base)
	await f(20)
	var e := spawn("thornhound", base + Vector3(0, 0, -5))
	await f(10)
	var bursts_before := count_named("JuiceBurst")
	e.take_hit(5.0, "water", main.player.global_position)
	check(overlay_count(e._model) > 0, "A enemy model flashes on hit")
	check(count_named("JuiceBurst") > bursts_before, "A hit sparks spawn")
	check(Engine.time_scale < 1.0, "A hit-stop slows time (%.2f)" % Engine.time_scale)
	await pf(30)
	check(is_equal_approx(Engine.time_scale, 1.0), "A hit-stop lets go (%.2f)" % Engine.time_scale)
	check(overlay_count(e._model) == 0, "A flash clears and the old overlay is restored")
	await pf(40)
	check(count_named("JuiceBurst") == bursts_before, "A sparks free themselves")

	# --- B: shake setting ----------------------------------------------------------
	G.state.settings["shake"] = false
	main.rig._shake = 0.0
	main.rig.shake(1.0)
	check(main.rig._shake == 0.0, "B no shake when the setting is off")
	G.state.settings["shake"] = true
	main.rig.shake(1.0)
	check(main.rig._shake > 0.0, "B shake when the setting is on")

	# --- C: kill --------------------------------------------------------------------
	var before := count_named("JuiceBurst")
	e.take_hit(9999.0, "water", main.player.global_position)
	check(count_named("JuiceBurst") >= before + 2, "C death bursts (%d new)" % (count_named("JuiceBurst") - before))
	await pf(40)
	check(is_equal_approx(Engine.time_scale, 1.0), "C time scale restored after a kill")
	# Hit-stops that overlap still end at normal speed.
	Juice.hitstop(0.05); Juice.hitstop(0.02); Juice.hitstop(0.08)
	await pf(30)
	check(is_equal_approx(Engine.time_scale, 1.0) and not Juice.stop_active, "C overlapping hit-stops end cleanly")

	# --- D: steps and landing --------------------------------------------------------
	sfx_log.clear()
	main.rig.yaw = 0.0
	Input.action_press("move_forward"); await f(120); Input.action_release("move_forward")
	check(sfx_log.count("squelch") >= 2, "D squelching footsteps while moving (%d)" % sfx_log.count("squelch"))
	await f(20)
	var p0: Vector3 = main.player.global_position
	main.player.teleport(p0 + Vector3(0, 8, 0))
	var saw_dust := false
	for i in 120:
		await f(1)
		if count_named("DustRing") > 0: saw_dust = true; break
	check(saw_dust, "D landing puffs dust")

	# --- E: motes, fireflies, rain ------------------------------------------------------
	main.daynight.skip_to(12.0)
	await pf(3)
	check(ambience.motes.emitting and not ambience.fireflies.emitting, "E motes by day")
	main.daynight.skip_to(22.0)
	await pf(3)
	check(ambience.fireflies.emitting and not ambience.motes.emitting, "E fireflies by night")
	var weather: Dictionary = Sim.world.flags.get("weather", {})
	weather["rain"] = true; Sim.world.flags["weather"] = weather
	await pf(3)
	check(not ambience.fireflies.emitting and not ambience.motes.emitting, "E no motes or fireflies in rain")
	check(Audio.rain_on(), "E rain loop on while raining")
	weather["rain"] = false
	await pf(3)
	check(not Audio.rain_on(), "E rain loop off when it stops")

	# --- F: birds ---------------------------------------------------------------------
	main.daynight.skip_to(9.0)
	ambience._bird_timer = 0.0
	await pf(3)
	var singing := false
	for p in Audio._pool_ambient:
		if p.stream != null and [Audio._sfx.get("bird_a"), Audio._sfx.get("bird_b"), Audio._sfx.get("bird_c")].has(p.stream):
			singing = true
	check(singing, "F a bird sings by day")

	# --- G: fight music -----------------------------------------------------------------
	Audio.set_combat(false)
	main.player.teleport(base)
	await f(10)
	var w := spawn("thornhound", base + Vector3(0, 0, -6))
	await f(5)
	w.take_hit(1.0, "water", main.player.global_position)   # wake it up
	var on := false
	for i in 90:
		await f(1)
		if Audio.combat_music_on(): on = true; break
	check(on, "G fight music when an enemy engages")
	w.queue_free()
	var off := false
	for i in 60 * 8:
		await f(1)
		if not Audio.combat_music_on(): off = true; break
	check(off, "G fight music lets go after the fight")

	# --- H: place names -------------------------------------------------------------------
	G.state["discovered"] = []
	main.player.teleport(open_ground("crossing") + Vector3(80, 0, 80))
	await pf(30)
	banner.current = ""
	main.player.teleport(open_ground("crossing"))
	var shown := false
	for i in 120:
		await pf(1)
		if banner.is_showing(): shown = true; break
	check(shown and banner.shown.back() == "Refugee Crossing", "H banner names Refugee Crossing (%s)" % [banner.shown])
	check(G.state.discovered.has("crossing") and banner._kicker.visible, "H first visit is a new place")
	main.player.teleport(open_ground("crossing") + Vector3(120, 0, 0))
	await pf(90)
	check(banner.current != "crossing", "H leaving clears the place (%s)" % banner.current)
	banner._root.visible = false
	main.player.teleport(open_ground("crossing"))
	shown = false
	for i in 120:
		await pf(1)
		if banner.is_showing(): shown = true; break
	check(shown and not banner._kicker.visible, "H coming back names it again, not as new")

	print("RESULT fails=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)

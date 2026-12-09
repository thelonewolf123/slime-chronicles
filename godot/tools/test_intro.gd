extends Node
# God's Heir opening and first boss (STORY.md Prologue to Chapter 3):
#  A. A new game opens on the Prologue's flood backdrop, then wakes in the
#     sinkhole with no colony anywhere.
#  B. Tendril Lash (real input) kills a scavenger; absorbing its remains grows
#     the Clicking Throat and Scurrier Legs organs (Scurry dash).
#  C. Mira's outro after the thornhounds waits until Ethan walks up to her.
#  D. The refugees settle (colony founded) only after Chapter 1.
#  E. Night raid: a raider goes for the camp stores, steals food and runs.
#  F. Stoneback: armour, rear weak point, exposed after its slam, solid pillars,
#     and it falls (not freed) so the choice can follow.
#  G. Controller basics still hold (deadzone, trigger fires).
var G; var main; var fails := 0; var first_lines: Array = []
func f(n: int) -> void:
	for i in n: await get_tree().physics_frame
func tap(a: String) -> void:
	Input.action_press(a); await f(2); Input.action_release(a); await f(2)
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func skip_dialogue() -> void:
	var guard := 0
	while main.dialogue.is_open() and guard < 400:
		var btns = main.dialogue.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree())
		if btns.size() > 0: btns[-1].emit_signal("pressed"); await f(8); continue
		await tap("advance"); await f(3); guard += 1
func put(at: Vector3) -> void:
	main.player.teleport(Vector3(at.x, main.world.height_at(at.x, at.z) + 0.8, at.z))
func spawn(kind: String, at: Vector3) -> Enemy:
	var info: Dictionary = Data.enemy(kind)
	var e: Enemy = load(str(info.get("script", "res://scripts/enemy/enemy.gd"))).new()
	e.configure(kind)
	e.home = Vector3(at.x, main.world.height_at(at.x, at.z), at.z)
	main.add_child(e)
	e.global_position = e.home + Vector3(0, 0.5, 0)
	return e
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game"); var E = get_tree().root.get_node("Events")
	G.use_test_save_root("test_intro")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(20)
	E.dialogue_requested.connect(func(lines, _src): if first_lines.is_empty(): first_lines = lines.duplicate())
	main.menus._start(true)
	for i in 600:
		if main.dialogue.is_open(): break
		await f(1)
	await f(30)

	# --- A ---------------------------------------------------------------------
	check(first_lines.size() > 0 and str(first_lines[0].get("speaker")) == "Narrator" and str(first_lines[0].get("bg", "")) == "flood", "A the Prologue opens on the flood")
	check(main.dialogue.backdrop() == "flood", "A the flood backdrop is showing (%s)" % main.dialogue.backdrop())
	var sink: Vector3 = main.world.place_position("sinkhole")
	var p0: Vector3 = main.player.global_position
	check(Vector2(p0.x - sink.x, p0.z - sink.z).length() < 6.0, "A Ethan wakes in the sinkhole")
	await skip_dialogue(); await f(30)
	check(main.dialogue.backdrop() == "", "A the backdrop clears when he opens his eyes")
	check(not Sim.world.flags.has("settlement"), "A no colony in the empty valley")
	check(bool(G.state.skills.get("tendril_lash", false)), "A Tendril Lash from the start")
	var rim: float = main.world.height_at(sink.x - 10.0, sink.z)
	check(rim - main.world.height_at(sink.x, sink.z) > 5.0, "A the sinkhole is a pit (rim %.1f m up)" % (rim - main.world.height_at(sink.x, sink.z)))

	# --- B ---------------------------------------------------------------------
	main.story.debug_jump("c1_scavenger"); await f(10); await skip_dialogue(); await f(20)
	var scav: Enemy = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.kind == "scavenger" and e.hp > 0: scav = e
	check(scav != null, "B a scavenger attacks in the riverbed")
	if scav != null:
		scav.set_physics_process(false)
		var at: Vector3 = scav.global_position + Vector3(0, 0, 2.2)
		put(at)
		main.player.get_node("Body").look_at(Vector3(scav.global_position.x, main.player.get_node("Body").global_position.y, scav.global_position.z))
		main.rig.yaw = main.player.get_node("Body").rotation.y
		main.player.input_locked = false
		await f(5)
		Input.action_press("attack"); await f(90); Input.action_release("attack")
		var dead: bool = not is_instance_valid(scav) or scav.hp <= 0.0
		if is_instance_valid(scav): scav.set_physics_process(true)
		await f(20)
		check(dead, "B Tendril Lash killed the scavenger")
	await skip_dialogue(); await f(30)
	check(main.story.current().get("id", "") == "c1_absorb", "B on to absorbing (%s)" % main.story.current().get("id", ""))
	var remains = get_tree().get_nodes_in_group("devourables").filter(func(d): return d.kind == "scavenger_remains" and d.is_visible_in_tree())
	check(remains.size() == 1, "B its remains lie there, exactly one (%d)" % remains.size())
	if remains.size() > 0:
		put(remains[0].global_position + Vector3(0, 0, 1.0)); await f(10)
		remains[0].find_children("*", "Interactable", true, false)[0].interact(main.player)
		await f(40)
	check(G.has_organ("voice") and G.has_organ("scurry_legs"), "B organs grown: %s" % [G.state.organs])
	check(bool(G.state.skills.get("scurry", false)), "B Scurry unlocked")
	await skip_dialogue(); await f(10)

	# --- C ---------------------------------------------------------------------
	check(main.story.current().get("id", "") == "c1_refugees", "C the refugees quest (%s)" % main.story.current().get("id", ""))
	await skip_dialogue(); await f(20)
	var mira = main.story._find_npc("mira")
	check(mira != null, "C Mira is at the crossing")
	var crossing: Vector3 = main.world.place_position("crossing")
	put(crossing + Vector3(0, 0, -40)); await f(10)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.kind == "thornhound" and e.hp > 0: e.take_hit(99999.0, "physical", e.global_position)
	await f(30)
	check(not main.dialogue.is_open() and main.story.outro_pending(), "C outro waits for Ethan to reach Mira")
	if mira != null:
		put(mira.global_position + Vector3(0, 0, 3.0))
	var spoke := false
	for i in 60:
		await f(1)
		if main.dialogue.is_open(): spoke = true; break
	check(spoke, "C walking up to Mira starts the conversation")
	await skip_dialogue(); await f(10)

	# --- D ---------------------------------------------------------------------
	check(not Sim.world.flags.has("settlement"), "D still no colony before the thorns are absorbed")
	main.story.debug_jump("c2_camp")
	for i in 400:  # the chapter card holds for a few seconds first
		if Sim.world.flags.has("settlement"): break
		await f(1)
	check(Sim.world.flags.has("settlement"), "D the refugees settle in Chapter 2 (quest %s, due %s)" % [main.story.current().get("id", ""), G.settlement_due()])
	if not Sim.world.flags.has("settlement"):
		print("RESULT fails=%d" % (fails)); get_tree().quit(1); return

	# --- E ---------------------------------------------------------------------
	var stores := Items.vec(Sim.world.flags["settlement"]["pos"])
	var food_before := Items.stockpile_total(Sim.world, "berries") + Items.stockpile_total(Sim.world, "root") + Items.stockpile_total(Sim.world, "dried_meat")
	await skip_dialogue(); await f(5)
	put(stores + Vector3(14, 0, -14))
	for k in 6:  # arriving at the camp finishes c2_camp: let its outro and the next intro play
		await f(30); await skip_dialogue()
	var raider := spawn("raider", stores + Vector3(-14, 0, 10))
	var stole := false; var ran := false
	for i in 600:
		await f(1)
		if raider.has_loot(): stole = true
		if stole and raider.global_position.distance_to(stores) > 6.0: ran = true; break
	var food_after := Items.stockpile_total(Sim.world, "berries") + Items.stockpile_total(Sim.world, "root") + Items.stockpile_total(Sim.world, "dried_meat")
	check(stole and food_after < food_before, "E a raider stole food (%d -> %d)" % [food_before, food_after])
	check(ran, "E and ran off with it")
	raider.queue_free()

	# --- F ---------------------------------------------------------------------
	main.story.debug_jump("c3_stoneback"); await f(20)
	var boss: Enemy = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.kind == "stoneback": boss = e
	check(boss != null and boss.dormant, "F Stoneback waits through its intro")
	await skip_dialogue(); await f(10)
	check(boss != null and not boss.dormant, "F and attacks once it ends")
	if boss != null:
		boss.set_physics_process(false)
		var fwd: Vector3 = boss._forward()
		var hp0: float = boss.hp
		boss.take_hit(40.0, "physical", boss.global_position + fwd * 3.0)
		var front: float = hp0 - boss.hp
		boss._invuln_timer = 0.0
		hp0 = boss.hp
		boss.take_hit(40.0, "physical", boss.global_position - fwd * 3.0)
		var back: float = hp0 - boss.hp
		check(front > 0.0 and back >= front * 3.5, "F armour: front %.0f, roots on its back %.0f" % [front, back])
		boss._expose()
		hp0 = boss.hp
		boss.take_hit(40.0, "physical", boss.global_position + fwd * 3.0)
		check(hp0 - boss.hp >= back * 1.5, "F exposed after a slam: %.0f from the front" % (hp0 - boss.hp))
		check(boss.boss_status().begins_with("ROOTS"), "F the boss bar says the roots are exposed")
		boss._exposed = 0.0
		# Pillars: rise, block, sink.
		var target: Vector3 = boss.global_position + fwd * 12.0
		boss._stone_cage(target)
		await f(70)
		var solid := 0
		for p in boss._pillars:
			if is_instance_valid(p) and p.visible: solid += 1
		check(solid >= 8, "F the stone cage rose (%d pillars)" % solid)
		var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(target + Vector3(0, 1.0, 0), target + Vector3(5.0, 1.0, 0), 1)
		var blocked := 0
		for k in 9:
			var ang := TAU * (float(k) + 0.5) / 9.0
			q.to = target + Vector3(cos(ang) * 5.0, 1.0, sin(ang) * 5.0)
			q.from = target + Vector3(0, 1.0, 0)
			var dir := (q.to - q.from).normalized()
			# Sweep a player-sized gap check: rays either side of the gap direction.
			for side: float in [-0.3, 0.3]:
				var offset := Vector3(-dir.z, 0, dir.x) * side
				var q2 := PhysicsRayQueryParameters3D.create(q.from + offset, q.to + offset, 1)
				if not space.intersect_ray(q2).is_empty(): blocked += 1; break
		check(blocked >= 6, "F the cage blocks most ways out (%d/9 gaps narrower than Ethan)" % blocked)
		boss.set_physics_process(true)
		boss.take_hit(99999.0, "physical", boss.global_position - fwd * 3.0)
		await f(120)
		check(is_instance_valid(boss) and boss.state == "DEAD", "F Stoneback falls and its body stays")
		var choice := false
		for i in 200:
			await f(1)
			if main.dialogue.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree()).size() > 0: choice = true; break
			if main.dialogue.is_open() and not choice: await tap("advance")
		check(choice, "F the absorb / spare choice is offered")

	# --- G ---------------------------------------------------------------------
	check(Inputs.shape_stick(Vector2(0.1, 0.0), 1.8) == Vector2.ZERO, "G stick deadzone swallows drift")
	var trig := false
	for ev in InputMap.action_get_events("attack"):
		if ev is InputEventJoypadMotion and ev.axis == JOY_AXIS_TRIGGER_RIGHT: trig = true
	check(trig, "G right trigger attacks")

	print("RESULT fails=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)

extends Node
# Cutting and planting trees (2026-12-10 request): Ethan cuts any tree in the
# forest with C; the stump stays for good (save/load, walking away, weeks
# later); logs drop to pick up; villagers fell forest trees he marks; P plants
# a fastwood sapling on soil that is full size after 30 days, and can then be
# cut like any other tree.
var G; var main; var fails := 0
func f(n: int) -> void:
	for i in n: await get_tree().process_frame
func pf(n: int) -> void:
	for i in n: await get_tree().physics_frame
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func clear_talk() -> void:
	for i in 200:
		if not main.dialogue.is_open(): return
		Input.action_press("advance"); await f(2); Input.action_release("advance"); await f(4)
func stand(p: Vector3, face: Vector3 = Vector3.INF) -> void:
	main.player.teleport(Vector3(p.x, G.height_at(p.x, p.z) + 0.6, p.z))
	if face != Vector3.INF:
		var d := face - p
		main.player.body.rotation.y = atan2(-d.x, -d.z)
	await pf(4)
func hold(action: String, secs: float) -> void:
	Input.action_press(action)
	await get_tree().create_timer(secs, true, false, true).timeout
	Input.action_release(action)
	await pf(2)
func logs_near(at: Vector3) -> int:
	var n := 0
	var items := Sim.world.store("items")
	for k in items:
		var r: Dictionary = items[k]
		if str(r.get("def", "")) == "log" and str(r.get("loc", "")) == "ground" and Items.vec(r.pos).distance_to(at) < 4.0:
			n += int(r.get("count", 1))
	return n

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("test_trees")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(40)
	main.menus._start(true)
	await f(10)
	main.story.debug_jump("c2_store")
	await f(60)
	await clear_talk()
	for e in get_tree().get_nodes_in_group("enemies"): e.queue_free()
	var w: SimWorld = Sim.world
	var camp := CitizenSystem.settlement_pos(w)

	# --- A: cut a tree out in the forest ---------------------------------------------
	var prop := -1
	for r in [90.0, 120.0, 150.0]:
		for i in 16:
			var probe := camp + Vector3(cos(i * 0.4) * r, 0.0, sin(i * 0.4) * r)
			for p in NatureSystem.props_near(probe, 12.0):
				if NatureSystem.record_for_prop(w, p) == 0 and G.world.plant_ground(NatureSystem.prop_tree(p).pos.x, NatureSystem.prop_tree(p).pos.z) == "":
					prop = p; break
			if prop >= 0: break
		if prop >= 0: break
	check(prop >= 0, "A found an untouched forest tree away from camp")
	var at: Vector3 = NatureSystem.prop_tree(prop).pos
	var records0: int = w.store("trees").size()
	await stand(at + Vector3(1.6, 0, 0), at)
	await f(20)
	var cutter: Woodcutter = main.player.get_node("Woodcutter")
	check(not cutter._target.is_empty(), "A standing next to it, the tree is within reach")
	if not cutter._target.is_empty() and int(cutter._target.prop) != prop:
		# A thicker neighbour's trunk is nearer: that's the one he'll cut.
		prop = int(cutter._target.prop)
		at = NatureSystem.prop_tree(prop).pos
	var hints := str(cutter.hints())
	check(hints.contains("cut down"), "A the HUD offers to cut it")
	await hold("cut", 1.0)
	check(NatureSystem.record_for_prop(w, prop) == 0, "A letting go early leaves it standing")
	await hold("cut", Woodcutter.CUT_TIME + 0.6)
	var rec := NatureSystem.record_for_prop(w, prop)
	var tree: Dictionary = w.store("trees").get(rec, {})
	check(str(tree.get("state", "")) == "stump", "A holding C fells the tree, leaving a stump")
	check(w.store("trees").size() == records0 + 1, "A only the cut tree joins the save (not the whole forest)")
	check(logs_near(at) == 3, "A three logs lie by the stump (%d)" % logs_near(at))
	await f(150)
	check(G.world.is_prop_hidden(prop), "A the standing tree is gone from the world")
	var view = main.find_children("*", "NatureWorldView", true, false)
	check(not view.is_empty() and int(view[0].counts().stumps) >= 1, "A a stump is drawn in its place")

	# --- C: villagers fell a forest tree Ethan marks -------------------------------------
	var near := -1
	for p in NatureSystem.props_near(camp, 75.0):
		if NatureSystem.record_for_prop(w, p) == 0:
			near = p; break
	if near >= 0:
		check(Sim.execute(SimCommand.new("mark_wild_tree", {"prop": near, "marked": true}, -1)) == "", "C marking a forest tree")
		var nrec := NatureSystem.record_for_prop(w, near)
		G.grant_items({"cooked_meal": 80})
		var felled := false
		for i in 60:
			Sim.step(450)
			if str((w.store("trees")[nrec] as Dictionary).get("state", "")) == "stump": felled = true; break
		if not felled:
			for jk in w.store("jobs"):
				var j: Dictionary = w.store("jobs")[jk]
				if int(j.get("target", 0)) == nrec: print("  job: ", j)
			print("  tree: ", w.store("trees")[nrec], " dist ", Items.vec(w.store("trees")[nrec].pos).distance_to(camp))
		check(felled, "C a villager felled it")
	else:
		print("  (every tree near camp already has a record; skipping C)")

	# --- B: it stays cut -----------------------------------------------------------------
	await stand(camp + Vector3(3, 0, 3))
	await f(30)
	Sim.step(w.clock.ticks_per_day * 20)
	await stand(at + Vector3(1.6, 0, 0), at)
	await f(150)
	check(str((w.store("trees")[rec] as Dictionary).get("state", "")) == "stump" and G.world.is_prop_hidden(prop),
		"B twenty days and a trip home later, still a stump")
	var copy := SimWorld.from_dict(w.to_dict())
	check(str((copy.store("trees").get(rec, {}) as Dictionary).get("state", "")) == "stump", "B the stump survives save/load")
	check(Sim.validate(SimCommand.new("cut_tree", {"prop": prop}, -1)) != "", "B a stump can't be cut again")

	# --- D: plant a fastwood -------------------------------------------------------------
	var spot := Vector3.INF
	for r in [8.0, 12.0, 16.0, 20.0, 26.0]:
		for i in 24:
			var c := camp + Vector3(cos(i * 0.26) * r, 0, sin(i * 0.26) * r)
			if G.world.plant_ground(c.x, c.z) == "" and NatureSystem.plant_blocked(w, c) == "":
				spot = c; break
		if spot != Vector3.INF: break
	check(spot != Vector3.INF, "D found open soil near camp")
	var dir := Vector3(1, 0, 0)
	await stand(spot - dir * Woodcutter.PLANT_AHEAD, spot)
	await f(20)
	check(cutter._plant_why == "", "D the ground ahead takes a tree (%s)" % cutter._plant_why)
	var before: int = w.store("trees").size()
	await hold("plant", Woodcutter.PLANT_TIME + 0.5)
	var planted := 0
	for k in w.store("trees"):
		if bool((w.store("trees")[k] as Dictionary).get("planted", false)): planted = int(k)
	check(planted != 0 and w.store("trees").size() == before + 1, "D holding P plants a sapling")
	check(NatureSystem.plant_blocked(w, Items.vec(w.store("trees")[planted].pos) + Vector3(1, 0, 0)) != "", "D no planting right on top of it")
	check(G.world.plant_ground(camp.x + 9999.0, camp.z) != "", "D nothing beyond the valley")
	var rock := ""
	for i in 400:
		var x := float(i % 20) * 25.0 - 250.0; var z := float(i / 20) * 25.0 - 250.0
		var why: String = G.world.plant_ground(x, z)
		if why.contains("rock") or why.contains("wet") or why.contains("steep") or why.contains("sand"): rock = why; break
	check(rock != "", "D rock, sand, water and cliffs refuse a tree (%s)" % rock)
	var tpd := w.clock.ticks_per_day
	Sim.step(tpd * 15)
	var g15 := float(w.store("trees")[planted].growth)
	check(str(w.store("trees")[planted].state) == "sapling" and g15 > 0.45 and g15 < 0.55, "D halfway after 15 days (%.2f)" % g15)
	check(Sim.validate(SimCommand.new("cut_tree", {"tree": planted}, -1)) != "", "D a sapling can't be cut yet")
	Sim.step(tpd * 14)
	check(str(w.store("trees")[planted].state) == "sapling", "D not quite grown at 29 days")
	Sim.step(tpd + 60)
	check(str(w.store("trees")[planted].state) == "standing", "D full size at 30 days")
	await f(150)
	await stand(Items.vec(w.store("trees")[planted].pos) + Vector3(1.5, 0, 0), Items.vec(w.store("trees")[planted].pos))
	await f(20)
	await hold("cut", Woodcutter.CUT_TIME + 0.6)
	check(str(w.store("trees")[planted].state) == "stump", "D and it can be cut down for logs")

	print("TEST %s (%d fails)" % ["PASSED" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)

extends Node
# Wild finds are part of the world (2026-12-10 player report: "pick up loose
# stone, walk to camp and back, it's there again — infinite stone glitch").
# A taken find stays gone (stone forever, deadwood/berries regrow over days),
# survives save/load, and villagers forage them too.
var G; var main; var fails := 0
func f(n: int) -> void:
	for i in n: await get_tree().process_frame
func secs(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func clear_talk() -> void:
	for i in 200:
		if not main.dialogue.is_open(): return
		Input.action_press("advance"); await f(2); Input.action_release("advance"); await f(4)
func stand(p: Vector3) -> void:
	main.player.teleport(Vector3(p.x, G.height_at(p.x, p.z) + 0.6, p.z))
func view_of(node_id: int) -> Node:
	for d in get_tree().get_nodes_in_group("devourables"):
		if int(d.get("forage_id")) == node_id and not d.is_queued_for_deletion(): return d
	return null
func nearest_of(kind: String, at: Vector3) -> int:
	var best := 0; var bd := INF
	var store: Dictionary = Sim.world.store("forage")
	for k in store:
		var r: Dictionary = store[k]
		if str(r.kind) != kind or bool(r.taken): continue
		var d := Items.vec(r.pos).distance_to(at)
		if d < bd: bd = d; best = int(k)
	return best

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("test_forage")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(40)
	main.menus._start(true)
	await f(10)
	main.story.debug_jump("c2_store")
	await f(60)
	await clear_talk()
	for e in get_tree().get_nodes_in_group("enemies"): e.queue_free()
	await secs(1.5)
	var store: Dictionary = Sim.world.store("forage")
	check(store.size() > 100, "A the world's finds are in the sim (%d)" % store.size())

	# --- E: villagers forage when the camp runs short -------------------------
	G.grant_items({"cooked_meal": 120})   # a fed camp (hungry villagers leave)
	for i in 30:   # villagers arrive over the first day after founding
		if CitizenSystem.present(Sim.world).size() >= 6: break
		Sim.step(450)
	print("  villagers present: ", CitizenSystem.present(Sim.world).size())
	var centre := CitizenSystem.settlement_pos(Sim.world)
	Items.consume_from_stockpiles(Sim.world, "firewood", Items.stockpile_total(Sim.world, "firewood"))   # empty the woodpile
	var near_wood := ForageSystem.nearest(Sim.world, "deadwood", centre, ForageSystem.FORAGE_RADIUS)
	print("  nearest deadwood to camp: ", near_wood, " at %.0f m" % (Items.vec(Sim.world.store("forage")[near_wood].pos).distance_to(centre) if near_wood != 0 else -1.0))
	check(near_wood != 0, "E there is deadwood within foraging range of camp")
	var taken_by := 0
	var events: Array = []
	var cb := func(e: Dictionary) -> void:
		if str(e.get("type", "")) == "forage_taken": events.append(e)
	Sim.sim_event.connect(cb)
	Sim.world.clock.set_hour(7.5)
	for i in 60:
		Sim.step(450 / 3)
		for e in events:
			if int(e.get("by", 0)) > 0: taken_by = int(e.get("by", 0))
		if taken_by > 0: break
	await f(2)
	var who: String = str((Sim.world.store("citizens").get(taken_by, {}) as Dictionary).get("key", "?"))
	check(taken_by > 0, "E a villager went out and gathered deadwood (%s)" % who)
	var fw0 := Items.stockpile_total(Sim.world, "firewood")
	for i in 40:
		Sim.step(450 / 3)
		await f(1)
		if Items.stockpile_total(Sim.world, "firewood") > fw0: break
	check(Items.stockpile_total(Sim.world, "firewood") > fw0, "E and the firewood was carried home (%d)" % Items.stockpile_total(Sim.world, "firewood"))

	# --- B: a taken stone stays taken ------------------------------------------
	var stone := nearest_of("stone_chunk", main.player.global_position)
	var spos := Items.vec(store[stone].pos)
	stand(spos + Vector3(1.0, 0, 0))
	await secs(1.6)
	var view := view_of(stone)
	check(view != null, "B the stone shows up when Ethan is near")
	var stone_items := Items.stockpile_total(Sim.world, "stone")
	view._on_interacted(main.player)
	await secs(0.8)
	check(ForageSystem.is_taken(Sim.world, stone), "B absorbing it marks it taken in the world")
	var loose := 0
	for k in Sim.world.store("items"):
		var it: Dictionary = Sim.world.store("items")[k]
		if str(it.def) == "stone" and str(it.loc) == "ground" and Items.vec(it.pos).distance_to(spos) < 4.0: loose += int(it.count)
	check(loose >= 3, "B it drops 3 stone on the ground (%d)" % loose)
	stand(spos + Vector3(260, 0, 0))
	await secs(2.5)
	stand(spos + Vector3(1.0, 0, 0))
	await secs(2.5)
	check(view_of(stone) == null, "B walking away and back does not bring the stone back (the glitch)")
	main.time_control.set_level(0)
	Sim.step(Sim.world.clock.ticks_per_day * 5)
	check(ForageSystem.is_taken(Sim.world, stone), "B stone never grows back (5 days later)")

	# --- C: saved with the world --------------------------------------------
	var copy := SimWorld.from_dict(Sim.world.to_dict())
	check(bool((copy.store("forage").get(stone, {}) as Dictionary).get("taken", false)), "C a taken find stays taken through save/load")

	# --- D: deadwood falls again -----------------------------------------------
	var wood := nearest_of("deadwood", spos)
	Sim.execute(SimCommand.new("forage_take", {"id": wood}, -1))
	check(ForageSystem.is_taken(Sim.world, wood), "D deadwood taken")
	Sim.step(Sim.world.clock.ticks_per_day * 2)
	check(ForageSystem.is_taken(Sim.world, wood), "D still gone after 2 days")
	Sim.step(Sim.world.clock.ticks_per_day * 2)
	check(not ForageSystem.is_taken(Sim.world, wood), "D new deadwood after 3+ days")
	var again := Sim.execute(SimCommand.new("forage_take", {"id": stone}, -1))
	check(again != "", "D a taken find can't be taken twice (%s)" % again)

	# --- F: what Ethan drops stays where he left it ---------------------------
	var far := centre + Vector3(90, 0, 60)
	stand(far)
	await f(5)
	G.add_resources({"stone": 2}, main.player.global_position)
	await f(5)
	var dropped := 0
	for k in Sim.world.store("items"):
		var it: Dictionary = Sim.world.store("items")[k]
		if str(it.def) == "stone" and str(it.loc) == "ground" and Items.vec(it.pos).distance_to(main.player.global_position) < 4.0: dropped = int(k)
	stand(centre)
	Sim.step(Sim.world.clock.ticks_per_day)
	check(Sim.world.store("items").has(dropped) and str(Sim.world.store("items")[dropped].loc) == "ground", "F stone dropped far from camp is still there a day later")

	print("RESULT fails=%d" % fails)
	get_tree().quit()

extends Node
# Progress is kept between sessions (2026-12-11 report: a townhall waiting for
# logs reopened back at the rocks stage). The slot Continue loads must keep up
# with play on its own: a building stage saves within seconds, and play never
# runs more than a minute ahead of it. Loading it restores the site exactly.
var G; var main; var fails := 0
func f(n: int) -> void:
	for i in n: await get_tree().process_frame
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func saved_world() -> SimWorld:
	var r: Dictionary = Saves.load_slot(G.SLOT)
	if not bool(r.get("ok", false)): return null
	return SimWorld.from_dict(r.envelope.get("sections", {}).get("sim", {}))
func site_sig(w: SimWorld, id: int) -> String:
	var s: Dictionary = w.store("sites").get(id, {})
	return JSON.stringify({"stage": s.get("stage"), "state": s.get("state"), "delivered": s.get("delivered"), "work": s.get("work")})

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("test_save_progress")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(40)
	main.menus._start(true)
	await f(10)
	main.story.debug_jump("c2_store")
	await f(60)
	for i in 200:
		if not main.dialogue.is_open(): break
		Input.action_press("advance"); await f(2); Input.action_release("advance"); await f(4)
	for e in get_tree().get_nodes_in_group("enemies"): e.queue_free()
	var w: SimWorld = Sim.world
	G.grant_items({"cooked_meal": 80})

	# A site the village is working on, which reaches its next stage in play.
	var camp := CitizenSystem.settlement_pos(w)
	var site := 0
	for r in [14.0, 18.0, 22.0, 26.0, 30.0]:
		for i in 16:
			var at := camp + Vector3(cos(i * 0.39) * r, 0, sin(i * 0.39) * r)
			at.y = G.height_at(at.x, at.z)
			if Sim.execute(SimCommand.new("stake_site", {"design": "hearth", "pos": Items.arr(at), "rot": 0.0}, -1)) == "":
				var ids := ConstructionSystem.sites_of(w, "hearth"); site = ids[ids.size() - 1]; break
		if site != 0: break
	check(site != 0, "A staked a hearth")
	var staged := false
	var stage0 = w.store("sites")[site].get("stage")
	G._keep_timer = 0.0
	for i in 400:
		Sim.step(200)
		if w.store("sites")[site].get("stage") != stage0 or str(w.store("sites")[site].get("state", "")) == "built":
			staged = true; break
	check(staged, "A the site moved to its next stage (%s -> %s)" % [str(stage0), str(w.store("sites")[site].get("stage"))])
	var live := site_sig(w, site)
	await get_tree().create_timer(G.PROGRESS_SAVE_DELAY + 1.0).timeout
	var disk := saved_world()
	check(disk != null and int(disk.store("sites")[site].get("stage", 0)) >= int(stage0) + 1 or str(disk.store("sites")[site].get("state", "")) == "complete",
		"B the stage reached the slot Continue loads, with no manual save (live %s, saved %s)" % [live, site_sig(disk, site) if disk else "-"])

	# Play on a while without any building milestone: the slot keeps up.
	Sim.step(300)
	var tick_now: int = w.clock.tick
	G._keep_timer = G.KEEP_SAVED_SECONDS - 0.5
	await get_tree().create_timer(1.5).timeout
	disk = saved_world()
	check(disk != null and disk.clock.tick >= tick_now, "C the slot is never more than a minute behind")

	# Leaving the game (closing the window / hiding the browser tab) saves.
	Sim.step(250)
	var t_leave: int = w.clock.tick
	G._notification(NOTIFICATION_WM_CLOSE_REQUEST)
	disk = saved_world()
	check(disk != null and disk.clock.tick == t_leave, "D closing the game saves right then")
	var expect := site_sig(disk, site)
	print("  live at leave ", site_sig(w, site), " saved ", expect, " ticks ", w.clock.tick, " ", disk.clock.tick)

	# Continue: the reloaded world has the site exactly where it was.
	check(G.load_save(), "E the save loads")
	check(site_sig(Sim.world, site) == expect and Sim.world.clock.tick == t_leave,
		"E after Continue the site is where it was left (%s)" % site_sig(Sim.world, site))

	print("TEST %s (%d fails)" % ["PASSED" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)

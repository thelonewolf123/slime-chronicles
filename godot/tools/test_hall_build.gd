extends Node
# The Great Hall gets built (2026-12-12 report: "stuck in the frame stage").
# Three bugs held it: the village counted logs + planks as one "wood" need, so
# a pile of planks stopped felling while the frame needed logs; the sawpit
# sawed the frame's logs into planks; and logs felled beyond 40 m of camp were
# never hauled. A fed village now finishes it in a few days, and keeps the
# logs a site still needs out of the sawpit.
var G; var main; var fails := 0
func f(n: int) -> void:
	for i in n: await get_tree().process_frame
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("test_hall_build")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(40)
	main.menus._start(true)
	await f(10)
	main.story.debug_jump("c2_hall")
	await f(60)
	for i in 300:
		if not main.dialogue.is_open(): break
		Input.action_press("advance"); await f(2); Input.action_release("advance"); await f(4)
	for e in get_tree().get_nodes_in_group("enemies"): e.queue_free()
	var w: SimWorld = Sim.world
	Sim.running = false
	G.grant_items({"cooked_meal": 400})
	var camp := CitizenSystem.settlement_pos(w)
	var site := 0
	for r in [16.0, 20.0, 24.0, 28.0, 32.0, 36.0]:
		for i in 24:
			var at := camp + Vector3(cos(i * 0.26) * r, 0, sin(i * 0.26) * r)
			at.y = G.height_at(at.x, at.z)
			if Sim.execute(SimCommand.new("stake_site", {"design": "longhouse", "pos": Items.arr(at), "rot": 0.0}, -1)) == "":
				var ids := ConstructionSystem.sites_of(w, "longhouse"); site = ids[ids.size() - 1]; break
		if site != 0: break
	check(site != 0, "staked the Great Hall")

	# The sawpit may not saw logs the hall still needs.
	var reserve_ok := true
	var tpd: int = w.clock.ticks_per_day
	var days := 0.0
	var far_logs_stuck := 0
	while days < 8.0:
		Sim.step(tpd / 4)
		days += 0.25
		var s: Dictionary = w.store("sites")[site]
		if str(s.get("state", "")) == "complete": break
		var stages: Array = Defs.design("longhouse").stages
		if int(s.stage) <= 1 and int(s.stage) >= 0:
			var input := int((w.store("workshops").values()[0] as Dictionary).get("input", 0)) if not w.store("workshops").is_empty() else 0
			# Logs only reach the sawpit once the frame's are covered.
			if input != 0 and Items.total_in(w, input, "log") > 0 \
					and Items.stockpile_total(w, "log") + Items.total_in(w, int(s.delivered), "log") < ConstructionSystem.still_needed(w, "log") - 1:
				reserve_ok = false
	var state := str(w.store("sites")[site].get("state", ""))
	check(state == "complete", "the hall is finished within 8 days (%.2f days, stage %s)" % [days, str(w.store("sites")[site].get("stage"))])
	check(reserve_ok, "the sawpit left the frame's logs alone")
	for k in w.store("items"):
		var it: Dictionary = w.store("items")[k]
		if str(it.get("def", "")) == "log" and str(it.get("loc", "")) == "ground" and not bool(it.get("fetch", false)) \
				and CitizenSystem._flat_dist(Items.vec(it.pos), camp) > JobSystem.SCAN_RADIUS:
			far_logs_stuck += 1
	check(far_logs_stuck == 0, "no felled logs abandoned beyond the haul radius (%d)" % far_logs_stuck)

	print("TEST %s (%d fails)" % ["PASSED" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)

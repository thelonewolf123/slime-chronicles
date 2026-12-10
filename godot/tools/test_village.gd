extends Node
# Village trust and needs (phase 1 of "help the village, earn its trust"):
#  A. founding the camp gives the village a wary starting trust
#  B. needs (food, firewood, shelter, fields) are read from the world
#  C. help raises trust, tiers unlock with a toast, the hauling cap holds
#  D. finishing a quest for the camp earns trust
#  E. the journal shows trust, the next tier and the needs
#  F. trust survives save and Continue
var G; var main; var fails := 0; var toasts: Array[String] = []
func f(n: int) -> void:
	for i in n: await get_tree().physics_frame
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func tap(a: String) -> void:
	Input.action_press(a); await f(2); Input.action_release(a); await f(2)
func skip_dialogue() -> void:
	var guard := 0
	while main.dialogue.is_open() and guard < 200:
		await tap("advance"); await f(3); guard += 1
func boot() -> void:
	if main: main.queue_free(); await f(5)
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(20)
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("test_village")
	get_tree().root.get_node("Events").toast.connect(func(t): toasts.append(t))
	await boot()
	main.menus._start(true)
	await f(10)
	main.story.debug_jump("c2_store")
	await f(30)
	Sim.step(VillageSystem.HOUR)
	await f(2)
	var w: SimWorld = Sim.world

	# --- A ---
	check(w.flags.has("settlement"), "A the camp is founded")
	check(w.flags.has("village"), "A the village has a record")
	var reserved: Array = w.flags.village.get("reserved", [])
	check(reserved.has("storage_shed"), "A the story keeps the storehouse for Ethan to stake (%s)" % str(reserved))
	check(VillageSystem.tier(w) == "wary", "A the village starts wary (trust %.1f)" % VillageSystem.trust(w))

	# --- B ---
	var n: Dictionary = w.flags.village.needs
	check(n.has_all(["food", "firewood", "shelter", "fields"]), "B needs read: %s" % str(n.keys()))
	var food_before := float(n.food.u)
	print("  needs: ", VillageSystem.need_lines(w))
	G.grant_items({"berries": 30, "cooked_meal": 30})
	Sim.step(VillageSystem.HOUR)
	var food_after := float(w.flags.village.needs.food.u)
	check(food_after < food_before or food_before == 0.0, "B stocking food eases the food need (%.2f -> %.2f)" % [food_before, food_after])
	check((w.flags.village.top as Array).size() == 4, "B needs are ranked")

	# --- C ---
	var t0 := VillageSystem.trust(w)
	toasts.clear()
	G.earn_trust(12.0, "Test help")
	Sim.step(1); await f(3)
	check(is_equal_approx(VillageSystem.trust(w), t0 + 12.0), "C help raises trust (%.1f -> %.1f)" % [t0, VillageSystem.trust(w)])
	check(VillageSystem.tier(w) == "accepted" and VillageSystem.at_least(w, "accepted"), "C 27 trust is Accepted")
	check(toasts.any(func(t): return t.contains("Accepted")), "C the new tier is announced: %s" % str(toasts))
	var t1 := VillageSystem.trust(w)
	for i in 10: G.earn_trust(0.5, "hauled", "hauling")
	check(is_equal_approx(VillageSystem.trust(w), t1 + 3.0), "C hauling is capped at 3 a day (+%.1f)" % (VillageSystem.trust(w) - t1))
	G.earn_trust(-30.0, "Test slip")
	Sim.step(1); await f(3)
	check(VillageSystem.tier(w) == "wary" and toasts.any(func(t): return t.contains("slipped")), "C trust can fall back a tier")
	G.earn_trust(30.0, "Test restore")

	# --- D ---
	var t2 := VillageSystem.trust(w)
	main.story._complete(main.story.current(), true)
	await f(5)
	check(VillageSystem.trust(w) > t2, "D finishing a quest for the camp earns trust (+%.1f)" % (VillageSystem.trust(w) - t2))

	# --- E ---
	main.menus.open_journal(false)
	await f(3)
	var txt: String = main.menus._journal_village.text
	check(main.menus._journal_village.visible and txt.contains("Trust") and txt.contains("What the village needs"), "E journal shows the village:\n" + txt)
	main.menus.close_journal()
	await f(3)

	# --- G: the council plans its own work ---
	Sim.world.clock.set_hour(8.0)
	var plans_before: int = VillageSystem.plans(w).size()
	for i in 4:
		Sim.step(VillageSystem.HOUR)
	var plan_text := []
	for p in VillageSystem.plans(w): plan_text.append(p.text)
	print("  plans: ", plan_text)
	check(VillageSystem._marked_trees(w) > 0, "G short of wood, they mark trees to fell")
	var shelter_site := false
	var reserved_site := false
	for k in w.store("sites"):
		var site: Dictionary = w.store("sites")[k]
		if str(site.get("design")) in ["lean_to", "longhouse"] and str(site.get("state")) != "complete": shelter_site = true
		if str(site.get("design")) == "storage_shed": reserved_site = true
	check(shelter_site, "G short of beds, they stake a shelter")
	check(not reserved_site or not reserved.has("storage_shed"), "G they did not stake the storehouse while it was Ethan's to build")
	check(w.store("fields").size() > 0, "G with nothing planted, they lay out a field")
	var fell_jobs := 0
	for k in w.store("jobs"):
		if str((w.store("jobs")[k] as Dictionary).get("kind")) in ["fell", "deliver", "till", "build"]: fell_jobs += 1
	check(fell_jobs > 0, "G their plans put work on the job board (%d jobs)" % fell_jobs)
	main.menus.open_journal(false); await f(3)
	check(main.menus._journal_village.text.contains("Working on by themselves"), "G the journal lists their own plans")
	main.menus.close_journal(); await f(3)

	# --- H: the village brings its problems to Ethan ---
	# Roof everyone and fill the larder, so firewood is the one burning need.
	var cpos := CitizenSystem.settlement_pos(w)
	Sim.execute(SimCommand.new("place_complete", {"design": "longhouse", "pos": Items.arr(cpos + Vector3(-30, 0, -30))}, 0))
	Sim.execute(SimCommand.new("place_complete", {"design": "longhouse", "pos": Items.arr(cpos + Vector3(30, 0, -30))}, 0))
	G.grant_items({"cooked_meal": 60})
	w.flags.village.erase("request")
	w.flags.village["asked"] = {}
	Sim.world.clock.set_hour(9.0)
	Sim.step(VillageSystem.HOUR)
	var req: Dictionary = VillageSystem.request(w)
	print("  needs now: ", VillageSystem.need_lines(w))
	check(str(req.get("need")) == "firewood" and str(req.get("asker")) == "ben" and str(req.get("state")) == "asking", "H Ben asks about firewood (%s)" % str(req))
	await f(40)
	var ben: Node3D = null
	for each in get_tree().get_nodes_in_group("npcs"):
		if each.npc_id == "ben": ben = each
	check(ben != null and ben.has_story_cue(), "H Ben has the \"!\" and calls Ethan over")
	check(main.hud._village_line.visible and main.hud._village_line.text.contains("Ben"), "H the HUD says Ben wants a word: %s" % main.hud._village_line.text)
	var asked_lines := []
	get_tree().root.get_node("Events").dialogue_requested.connect(func(lines, _src): asked_lines.append(lines))
	main.player.teleport(ben.global_position + Vector3(1.5, 0.5, 1.5)); await f(5)
	ben._on_interacted(main.player)
	var opened := false
	for i in 20:
		await f(1)
		if main.dialogue.is_open(): opened = true
	print("  dialogue requests: ", asked_lines.size(), " first: ", asked_lines[0][0] if asked_lines.size() > 0 else "-", " story playing=", main.story._playing)
	check(opened and asked_lines.any(func(l): return str(l[0].get("speaker")) == "Ben"), "H talking to Ben plays his ask")
	await skip_dialogue(); await f(10)
	check(str(VillageSystem.request(w).get("state")) == "active", "H Ethan has taken the request on")
	check(not ben.has_story_cue(), "H Ben's \"!\" is gone")
	await f(40)
	check(main.hud._village_line.text.contains("firewood"), "H the HUD tracks it: %s" % main.hud._village_line.text)
	var t3 := VillageSystem.trust(w)
	G.grant_items({"firewood": 40})
	Sim.step(VillageSystem.HOUR)
	await f(3)
	check(VillageSystem.request(w).is_empty() and VillageSystem.trust(w) >= t3 + VillageSystem.REQUEST_TRUST - 0.01, "H solving it earns trust (+%.1f)" % (VillageSystem.trust(w) - t3))

	# --- I: a gathering party ---
	Sim.world.clock.set_hour(9.0)
	if VillageSystem.trust(w) < 26.0: G.earn_trust(26.0 - VillageSystem.trust(w), "test")
	Sim.step(1); await f(3)
	check(VillageSystem.party_room(w) == 1, "I Accepted: the village spares one gatherer")
	var bid := CitizenSystem.by_key(w, "ben")
	main.player.teleport(ben.global_position + Vector3(1.5, 0.5, 1.5)); await f(5)
	ben._on_interacted(main.player)
	var chose := false
	for i in 300:
		await f(2)
		var btns = main.dialogue.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree())
		var join = btns.filter(func(b): return b.text == "Come gather with me")
		if join.size() > 0:
			join[0].emit_signal("pressed"); chose = true; break
		if main.dialogue.is_open(): await tap("advance")
	await f(10)
	check(chose and VillageSystem.in_party(w, bid), "I talking to Ben offers the party and he joins")
	for i in 60:   # the HUD line refreshes on its own timer
		if main.hud._village_line.text.contains("Gathering with you: Ben"): break
		await f(1)
	check(main.hud._village_line.text.contains("Gathering with you: Ben"), "I the HUD lists the party: %s" % main.hud._village_line.text)
	var clara_id := CitizenSystem.by_key(w, "clara")
	check(Sim.validate(SimCommand.new("village_party", {"action": "join", "citizen": clara_id}, 0)) != "", "I no room for a second gatherer at Accepted")
	# Ethan heads out of camp; Ben keeps up.
	var out := cpos + Vector3(70, 0, 10)
	out.y = G.height_at(out.x, out.z)
	main.player.teleport(out + Vector3.UP); await f(30)
	for i in 90:   # ~70 m at a walk
		Sim.step(10); await f(1)
	var bpos := Items.vec(w.store("citizens")[bid].get("pos", []))
	check(Vector2(bpos.x - out.x, bpos.z - out.z).length() < 6.0, "I Ben follows Ethan out (%.1f m away)" % Vector2(bpos.x - out.x, bpos.z - out.z).length())
	# Ethan soaks up deadwood out here; Ben carries the firewood home.
	var before_fw := int(Items.stockpile_totals(w).get("firewood", 0))
	G.add_resources({"firewood": 4}, out)
	var hauled := false
	for i in 400:
		Sim.step(10)
		if i % 10 == 0: await f(1)
		if int(Items.stockpile_totals(w).get("firewood", 0)) > before_fw: hauled = true; break
	check(hauled, "I Ben carries Ethan's firewood back to the stores")
	Sim.world.clock.set_hour(19.2)
	Sim.step(VillageSystem.HOUR); await f(5)
	check(not VillageSystem.in_party(w, bid), "I Ben heads home at dusk")

	# --- J: big ideas need trust ---
	var garth := CitizenSystem.by_key(w, "garth")
	KnowledgeSystem.concept(w, "concept_irrigation")["state"] = "remembered"
	var pitch := SimCommand.new("pitch_concept", {"concept": "concept_irrigation", "citizen": garth, "approach": "puzzle"}, -1)
	var why_not: String = Sim.validate(pitch)
	check(VillageSystem.tier(w) == "accepted" and why_not.contains("trust"), "J Accepted: they won't try irrigation yet (%s)" % why_not)
	G.earn_trust(50.0 - VillageSystem.trust(w) + 0.5, "test")
	why_not = Sim.validate(pitch)
	check(not why_not.contains("trust"), "J Trusted: irrigation can be pitched (%s)" % why_not)

	# --- F ---
	var saved := VillageSystem.trust(w)
	G.save()
	G.reset()
	get_tree().paused = false
	await boot()
	main.menus._start(false)
	await f(30)
	check(is_equal_approx(VillageSystem.trust(Sim.world), saved), "F trust survives save + Continue (%.1f / %.1f)" % [VillageSystem.trust(Sim.world), saved])

	print("RESULT fails=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)

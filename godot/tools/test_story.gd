extends Node
# Plays the whole story through real game systems: start a new game from the
# title menu, then satisfy each quest (walk/teleport, devour, kill, talk, build),
# answering dialogue with the advance action and the first choice offered.
var G; var E; var main; var log_q := []
var choice_pick := "spare"
func f(n: int) -> void:
	for i in n: await get_tree().physics_frame
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: choice_pick = args[0]
	G = get_tree().root.get_node("Game"); E = get_tree().root.get_node("Events")
	get_tree().root.get_node("Game").use_test_save_root("test_story")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(30)
	var first := [true]
	E.dialogue_requested.connect(func(lines, _src): if first[0] and lines.size() > 0: first[0] = false; print("Q first line: ", lines[0].speaker, ": ", lines[0].text.left(50), " (", lines.size(), " lines)"))
	main.menus._start(true)
	E.quest_started.connect(func(q): if q: log_q.append(q.id))
	await f(30)
	var last := -1; var stuck := 0
	for step in 4000:
		await _drive_dialogue()
		var q: Dictionary = main.story.current()
		if q.is_empty(): break
		if q.index != last: last = q.index; stuck = 0; print("Q %02d %-14s %s" % [q.index, q.id, q.type])
		stuck += 1
		if stuck > 900: print("Q STUCK at ", q.id, " progress ", G.state.quest_progress); break
		await _do(q)
		await _walk_to_waiting_scene()
	print("Q finished: complete=%s flags=%s forms=%s built=%s" % [G.flag("game_complete"), G.state.flags.keys(), G.state.forms, G.state.built])
	print("Q skills=", G.state.skills, " hp_max=", G.state.hp_max, " organs=", G.state.get("organs", []))
	get_tree().quit()
func _dlg_open() -> bool:
	return main.dialogue and main.dialogue.is_open()
func _drive_dialogue() -> void:
	var guard := 0
	while _dlg_open() and guard < 400:
		guard += 1
		var btns = main.dialogue.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree())
		if btns.size() > 0:
			var pick = btns[0]
			for b in btns:
				if choice_pick == "absorb" and b.text.begins_with("Absorb"): pick = b
				if choice_pick == "spare" and b.text.begins_with("Spare"): pick = b
			pick.emit_signal("pressed"); await f(10); continue
		Input.action_press("advance"); await f(2); Input.action_release("advance"); await f(6)
func _do(q: Dictionary) -> void:
	var p = main.player
	G.state.hp = G.state.hp_max
	match q.type:
		"reach":
			if q.has("at"): p.teleport(main.world.place_position(q.at) + Vector3(0, 1, 0))
			await f(20)
		"talk":
			var npc = get_tree().get_nodes_in_group("npcs").filter(func(n): return n.npc_id == q.target)
			if npc.is_empty() or not npc[0].visible: await f(10); return
			var n = npc[0]
			n.set_physics_process(false)
			p.teleport(n.global_position + n.global_transform.basis.z * 0.0 + Vector3(0, 0.6, 1.8))
			p.get_node("Body").rotation.y = 0.0
			p.get_node("Body").look_at(Vector3(n.global_position.x, p.get_node("Body").global_position.y, n.global_position.z))
			p.get_node("Body").rotate_y(0)  # Body faces -Z = look_at default
			await f(15)
			Input.action_press("interact"); await f(3); Input.action_release("interact"); await f(10)
			n.set_physics_process(true)
		"devour":
			var ds = get_tree().get_nodes_in_group("devourables").filter(func(d): return d.kind == q.target and d.is_visible_in_tree())
			if ds.is_empty(): await f(10); return
			var d = ds[0]
			p.teleport(d.global_position + Vector3(0, 0.6, 1.0)); await f(15)
			var it = d.find_children("*", "Interactable", true, false)
			if it.size() > 0: it[0].interact(p)
			await f(40)
		"kill":
			if q.has("at"): p.teleport(main.world.place_position(q.at) + Vector3(0, 1, 14))
			await f(30)
			var es = get_tree().get_nodes_in_group("enemies").filter(func(e): return e.kind == q.target and e.hp > 0)
			for e in es: e.take_hit(99999.0, "physical", e.global_position)
			await f(60)
		"build":
			await _build_quest(str(q.target))
			await f(10)


## A scene with someone in it waits until the player is near them: walk over.
var _walked := {}
func _walk_to_waiting_scene() -> void:
	var anchor = main.story.staged_anchor()
	if anchor == null:
		return
	var key := "%s@%d" % [anchor.name, main.story.current().get("index", -1)]
	if not _walked.has(key):
		_walked[key] = true
		print("Q   scene waits beside ", anchor.name, "; walking over")
	main.player.teleport(anchor.global_position + Vector3(0, 0.6, 2.5))
	await f(5)
	# Scenes wait out fights: deal with anything hostile close by, as a player would.
	for e in get_tree().get_nodes_in_group("enemies"):
		if e != anchor and e.hp > 0 and not e.is_boss and e.global_position.distance_to(main.player.global_position) < 25.0:
			e.take_hit(99999.0, "physical", e.global_position)
	await f(20)


## Satisfy a build quest through real construction: materials into the camp
## stockpile, stake the design at its plot, then fast-forward the simulation.
func _build_quest(target: String) -> void:
	var design := Defs.design_id(target)
	var camp: Vector3 = main.world.place_position("spawn") + Vector3(-12, 0, 8)
	# Only what the design needs (topped up below): a stockpile stuffed with
	# everything leaves no room for the stage materials.
	G.grant_stockpiled({"food": 20}, camp)
	await f(3)
	var stockpile := Items.stockpile_at(Sim.world, camp)
	if stockpile == 0:
		stockpile = int(Sim.world.flags.get("settlement", {}).get("stockpile", 0))
	_top_up(stockpile, design)
	# The story test fast-forwards weeks without farming; keep the camp fed so
	# it tests quest flow, not famine (famine is covered by the sim tests).
	Sim.execute(SimCommand.new("spawn_in_container", {"container": stockpile, "def": "dried_meat", "count": 150}, 0))
	if not _stake(design, G.design_position(design)):
		print("Q build could not stake ", design)
		return

	var done := [false]
	var on_built := func(id: String) -> void:
		if Defs.design_id(id) == design:
			done[0] = true
	E.building_built.connect(on_built)
	var limit: int = 6 * int(Sim.world.clock.ticks_per_day)
	var stepped := 0
	while not done[0] and stepped < limit:
		Sim.step(600)
		stepped += 600
		await get_tree().physics_frame
	E.building_built.disconnect(on_built)
	if not done[0]:
		print("Q build timed out for ", design, " after ", stepped, " ticks")
		for sid in ConstructionSystem.sites_of(Sim.world, design):
			var site: Dictionary = Sim.world.store("sites")[sid]
			print("Q   site ", sid, " state=", site.get("state"), " stage=", site.get("stage"), " work=", site.get("work"), " needs=", ConstructionSystem.site_needs(Sim.world, sid))
		var kinds := {}
		for jid in Sim.world.store("jobs"):
			var job: Dictionary = Sim.world.store("jobs")[jid]
			var k := "%s/%s/%s" % [job.get("kind"), job.get("status"), job.get("stage", "")]
			kinds[k] = int(kinds.get(k, 0)) + 1
		print("Q   jobs ", kinds)
		var acts := {}
		for cid in CitizenSystem.present(Sim.world):
			var a := str(Sim.world.store("citizens")[cid].get("activity"))
			acts[a] = int(acts.get(a, 0)) + 1
		print("Q   citizens ", acts, " stock=", Items.stockpile_totals(Sim.world))


## Enough of each stage material in the stockpile for this design (plus slack).
func _top_up(stockpile: int, design: String) -> void:
	if stockpile == 0:
		return
	var need: Dictionary = {}
	for stage in Defs.design(design).get("stages", []):
		var materials: Dictionary = stage.get("materials", {})
		for def_id in materials:
			need[def_id] = int(need.get(def_id, 0)) + int(materials[def_id])
	for def_id in need:
		var want := int(need[def_id]) + 10
		var have := Items.total_in(Sim.world, stockpile, String(def_id))
		if have < want:
			Sim.execute(SimCommand.new("spawn_in_container", {
				"container": stockpile, "def": str(def_id), "count": want - have,
			}, 0))


## Stake at the preferred spot, falling back to nearby walkable ground when the
## plot is blocked (the camp stockpile sits on the lodge's legacy plot).
func _stake(design: String, at: Vector3) -> bool:
	var candidates: Array[Vector3] = [at]
	for radius in [3.0, 6.0, 9.0, 12.0, 15.0, 18.0, 22.0, 26.0]:   # the village builds round its centre too
		for i in 8:
			var angle := TAU * float(i) / 8.0
			candidates.append(at + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
	for spot in candidates:
		var pos := Vector3(spot.x, main.world.height_at(spot.x, spot.z), spot.z)
		var cmd := SimCommand.new("stake_site", {
			"design": design, "pos": Items.arr(pos), "rot": 0.0,
		}, -1)
		var why := Sim.validate(cmd)
		if why != "":
			if spot == at:
				print("Q stake rejected at plot for ", design, ": ", why)
			continue
		if Sim.execute(cmd) == "":
			return true
	return false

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
	print("Q finished: complete=%s flags=%s forms=%s built=%s" % [G.flag("game_complete"), G.state.flags.keys(), G.state.forms, G.state.built])
	print("Q skills=", G.state.skills, " hp_max=", G.state.hp_max)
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
				if choice_pick == "fight" and b.text.begins_with("Fight"): pick = b
				if choice_pick == "spare" and b.text.begins_with("Offer"): pick = b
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
			var b = Data.building(q.target)
			G.grant_stockpiled({"wood": 200, "stone": 200, "food": 200, "essence": 200}, G.player.global_position + Vector3(4, 0, 0))
			await f(5)
			p.teleport(main.kingdom.plot_position(q.target) + Vector3(0, 1, 2.5)); await f(20)
			var best = null
			for it in get_tree().get_nodes_in_group("interactables"):
				if it.is_visible_in_tree() and it.enabled and it.global_position.distance_to(main.kingdom.plot_position(q.target)) < 4.0: best = it
			if best: best.interact(p)
			else: print("Q no plot interactable for ", q.target)
			await f(90)

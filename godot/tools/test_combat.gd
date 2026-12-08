extends Node
# Real-input combat: lock on and fight a wolf pack with Aqua Bolt, then with the Warden form.
var G; var main; var kills := 0; var dmg := 0.0
func f(n: int) -> void:
	for i in n: await get_tree().physics_frame
func tap(a: String) -> void:
	Input.action_press(a); await f(2); Input.action_release(a); await f(2)
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game"); var E = get_tree().root.get_node("Events")
	var dir := DirAccess.open("user://"); if dir and dir.file_exists("save.json"): dir.remove("save.json")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(20)
	main.menus._start(true)
	E.enemy_killed.connect(func(_k, _p): kills += 1)
	E.player_damaged.connect(func(a): dmg += a)
	# The opening plays after the chapter title card: wait for it, then skip it.
	for i in 600:
		if main.dialogue.is_open(): break
		await f(1)
	while main.dialogue.is_open(): await tap("advance"); await f(4)
	print("B input_locked after intro: ", main.player.input_locked)
	main.story.set_process(false); main.story.set_physics_process(false)
	G.state.mana_max = 400; G.state.hp_max = 400; G.state.hp = 400; G.unlock_skill("water_bolt")
	for round in ["slime", "warden"]:
		if round == "warden":
			G.unlock_form("warden"); await f(5); await tap("form_cycle"); await f(60)
			print("B form now ", main.player.get_node("Forms").current())
		var base: Vector3 = main.world.place_position("meadow") + Vector3(60, 0, 40)
		var wolves := []
		for i in 3:
			var e = Enemy.new(); e.configure("wolf"); e.home = Vector3(base.x + i * 2, main.world.height_at(base.x + i * 2, base.z), base.z)
			main.add_child(e); e.global_position = e.home + Vector3(0, 0.5, 0); wolves.append(e)
		main.player.teleport(base + Vector3(0, main.world.height_at(base.x, base.z + 10) - base.y + 1, 10))
		kills = 0; dmg = 0.0
		for t in 900:
			G.state.mana = G.state.mana_max
			var alive = wolves.filter(func(w): return is_instance_valid(w) and w.hp > 0)
			if alive.is_empty(): break
			var tgt = alive[0]
			var to: Vector3 = tgt.global_position - main.player.global_position
			main.rig.yaw = atan2(-to.x, -to.z)
			main.player.get_node("Body").rotation.y = atan2(-to.x, -to.z)
			if main.rig.lock_target == null: await tap("lock_on")
			if round == "warden" and Vector2(to.x, to.z).length() > 3.5:
				Input.action_press("move_forward"); await f(3); Input.action_release("move_forward")
			else:
				await tap("attack")
		print("B %s: kills=%d damage_taken=%.0f time=%s hp=%.0f" % [round, kills, dmg, "ok", G.state.hp])
	get_tree().quit()

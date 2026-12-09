extends Node
# Close-ups of the slime's soft body: idle, accelerating, landing, hit.
#   godot res://tools/shot_slime.tscn --resolution 1280x720 -- <outdir>
var out := "/tmp"; var main; var G
func f(n: int) -> void:
	for i in n: await get_tree().physics_frame
func snap(name: String) -> void:
	await get_tree().process_frame
	var o = main.player.slime._off
	var mx := 0.0
	for v in o: mx = maxf(mx, v.length())
	print("SNAP %s max_off=%.3f top=%s locked=%s v=%s off2_param=%s" % [name, mx, o[2], main.player.input_locked, main.player.velocity, main.player.slime._material.get_shader_parameter("off2")])
	get_viewport().get_texture().get_image().save_png("%s/slime_%s.png" % [out, name])
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else out
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("shot_slime")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(30)
	main.menus._start(true)
	for i in 600:
		if main.dialogue.is_open(): break
		await f(1)
	while main.dialogue.is_open():
		Input.action_press("advance"); await f(2); Input.action_release("advance"); await f(6)
	G.state.time = 10.0
	var p = main.player
	var c: Vector3 = main.world.place_position("village") + Vector3(0, 0, 4)
	p.teleport(Vector3(c.x, main.world.height_at(c.x, c.z) + 0.6, c.z))
	main.rig.yaw = deg_to_rad(200.0); main.rig.pitch = -0.18; main.rig.spring.spring_length = 3.2
	p.get_node("Body").rotation.y = deg_to_rad(110.0)
	await f(90); await snap("idle")
	# Motion sequences sampled on rendered frames.
	Input.action_press("move_left")
	for i in 4:
		for k in 3: await get_tree().process_frame
		await snap("accel%d" % i)
	for k in 30: await get_tree().process_frame
	Input.action_release("move_left")
	for i in 3:
		for k in 3: await get_tree().process_frame
		await snap("stop%d" % i)
	for k in 60: await get_tree().process_frame
	p.global_position.y += 3.0
	for i in 120:
		await get_tree().process_frame
		if p.is_on_floor(): break
	for i in 3:
		await get_tree().process_frame
		await snap("land%d" % i)
	for k in 60: await get_tree().process_frame
	p.slime.hit(p.global_position + Vector3(1.5, 0.6, 0), 1.0)
	for i in 2:
		for k in 2: await get_tree().process_frame
		await snap("hit%d" % i)
	get_tree().quit()

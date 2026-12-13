extends Node
# Before/after stills for the immersion pass: res://tools/shot_immersion.tscn -- <outdir> [draw_distance]
# Uses only APIs that predate the pass, so the same script runs on older builds.
var out := "/tmp/immersion"; var main; var G

func f(n: int) -> void:
	for i in n: await get_tree().process_frame

func snap(name: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SNAP ", name)

func tap(a: String) -> void:
	Input.action_press(a); await f(2); Input.action_release(a); await f(2)

func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, main.world.height_at(p.x, p.z), p.z)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: out = args[0]
	var dd := 700.0
	if args.size() > 1: dd = float(args[1])
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("shot_immersion")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(10)
	main.menus._start(true)
	G.state["settings"]["draw_distance"] = dd
	G.state["settings"]["shadows"] = false
	main.menus.apply_settings()
	for i in 300:
		if main.dialogue.is_open(): break
		await f(1)
	while main.dialogue.is_open(): await tap("advance"); await f(2)
	main.story.set_process(false); main.story.set_physics_process(false)
	G.state.hp_max = 4000; G.state.hp = 4000
	main.daynight.skip_to(10.0)

	# 1. A blow landing on a thornhound.
	var c: Vector3 = main.world.place_position("meadow")
	var base := ground(c) + Vector3(0, 1, 0)
	main.player.teleport(base)
	var e := Enemy.new(); e.configure("thornhound")
	e.home = ground(base + Vector3(1.2, 0, -2.6))
	main.add_child(e); e.global_position = e.home + Vector3(0, 0.3, 0)
	main.rig.yaw = 0.0; main.rig.pitch = -0.28
	await f(25)
	e.take_hit(6.0, "water", main.player.global_position)
	await f(1)
	await snap("1_hit")
	# 2. The killing blow.
	await f(25)
	e.take_hit(9999.0, "water", main.player.global_position)
	await f(9)
	await snap("2_kill")
	# 3. Landing from a height.
	await f(30)
	main.player.teleport(base + Vector3(0, 7, 0))
	main.rig.pitch = -0.3
	for i in 200:
		await get_tree().physics_frame
		if main.player.is_on_floor(): break
	await f(5)
	await snap("3_landing")
	# 4. Night at the camp.
	var camp := ground(main.world.place_position("spawn")) + Vector3(-4, 1, 16)
	main.player.teleport(camp)
	main.daynight.skip_to(22.5)
	main.rig.yaw = 0.0; main.rig.pitch = -0.12
	await f(120)
	await snap("4_night")
	# 5. Walking into a named place in daylight.
	main.daynight.skip_to(16.0)
	var cross: Vector3 = main.world.place_position("crossing")
	main.player.teleport(ground(cross + Vector3(60, 0, 60)) + Vector3(0, 1, 0))
	await f(20)
	main.player.teleport(ground(cross + Vector3(6, 0, 6)) + Vector3(0, 1, 0))
	main.rig.yaw = PI * 0.25; main.rig.pitch = -0.15
	await f(40)
	await snap("5_place")
	get_tree().quit()

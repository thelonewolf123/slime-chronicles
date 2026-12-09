extends Node
# Screenshots of a world place from the player camera:
#   godot res://tools/shot_place.tscn --resolution 1280x720 -- <outdir> <place> [dx,dz,yaw_deg,pitch,dist;...] [quest_id]
var out := "/tmp"; var main; var G
func f(n: int) -> void:
	for i in n: await get_tree().process_frame
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else out
	var place := args[1] if args.size() > 1 else "village"
	var views := (args[2] if args.size() > 2 else "0,30,0,-0.3,7").split(";")
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("shot_place")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(30)
	main.menus._start(true)
	await f(10)
	for i in 600:
		if main.dialogue.is_open(): break
		await f(1)
	while main.dialogue.is_open():
		Input.action_press("advance"); await f(2); Input.action_release("advance"); await f(6)
	if args.size() > 3:
		main.story.debug_jump(args[3]); await f(20)
		while main.dialogue.is_open():
			Input.action_press("advance"); await f(2); Input.action_release("advance"); await f(6)
	G.state.time = 10.5
	var c: Vector3 = main.world.place_position(place)
	for k in views.size():
		var v := views[k].split(",")
		var p := c + Vector3(float(v[0]), 0, float(v[1]))
		main.player.teleport(Vector3(p.x, main.world.height_at(p.x, p.z) + 1.0, p.z))
		main.rig.yaw = deg_to_rad(float(v[2])); main.rig.pitch = float(v[3])
		if v.size() > 4: main.rig.spring.spring_length = float(v[4])
		await f(90)
		get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [out, place, k])
	get_tree().quit()

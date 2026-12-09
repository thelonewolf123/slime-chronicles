extends Node
# Screenshots of God's Heir story moments (windowed):
#   godot res://tools/shot_story.tscn --resolution 1280x720 -- <outdir>
# flood: the Prologue's flood backdrop; wake: the sinkhole under the ribs;
# riverbed; crossing; camp; dam (Stoneback before the fight); fight (pillars).
var out := "/tmp"; var main; var G
func f(n: int) -> void:
	for i in n: await get_tree().process_frame
func adv() -> void:
	Input.action_press("advance"); await f(2); Input.action_release("advance"); await f(6)
func shot(name: String) -> void:
	await f(4)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)
func skip() -> void:
	var guard := 0
	while main.dialogue.is_open() and guard < 400:
		var btns = main.dialogue.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree())
		if btns.size() > 0: btns[-1].emit_signal("pressed"); await f(10); continue
		await adv(); guard += 1
func view(place: String, dx: float, dz: float, yaw: float, pitch: float, dist := 7.0) -> void:
	var c: Vector3 = main.world.place_position(place) + Vector3(dx, 0, dz)
	main.player.teleport(Vector3(c.x, main.world.height_at(c.x, c.z) + 1.0, c.z))
	main.rig.yaw = deg_to_rad(yaw); main.rig.pitch = pitch
	main.rig.spring.spring_length = dist
	await f(60)
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else out
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("shot_story")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(40)
	await shot("title")
	main.menus._start(true)
	for i in 600:
		if main.dialogue.is_open(): break
		await f(1)
	await f(50)
	await shot("flood")
	for i in 12: await adv()
	await f(30)
	await shot("dark")
	for i in 3: await adv()
	await f(60)
	await shot("wake")
	await skip()
	await f(30)
	await shot("wake_play")
	main.story.debug_jump("c1_scavenger"); await f(10); await skip()
	await view("riverbed", -4, -6, 200.0, -0.25, 7.0)
	await shot("riverbed")
	main.story.debug_jump("c1_refugees"); await f(10); await skip()
	await view("crossing", 0, 14, 0.0, -0.3, 9.0)
	await shot("crossing")
	main.story.debug_jump("c2_camp"); await f(260); await skip()
	G.state.time = 11.0
	await view("spawn", 10, 18, 20.0, -0.3, 9.0)
	await shot("camp")
	# Smart scenes: Elsie waits with a "!" and calls Ethan over, then the
	# camera frames the conversation once he walks up.
	await skip()
	main.story.debug_jump("c2_wood")
	for i in 260: await f(1)
	var elsie = main.story._find_npc("elsie")
	if elsie != null:
		var spot: Vector3 = elsie.global_position + Vector3(0, 0, 14)
		main.player.teleport(Vector3(spot.x, main.world.height_at(spot.x, spot.z) + 1.0, spot.z))
		main.rig.yaw = 0.0; main.rig.pitch = -0.2; main.rig.spring.spring_length = 6.5
		for i in 200:
			await f(1)
			if elsie.bark_text() != "": break
		await f(10)
		await shot("cue")
		var near: Vector3 = elsie.global_position + Vector3(0, 0, 3.5)
		main.player.teleport(Vector3(near.x, main.world.height_at(near.x, near.z) + 1.0, near.z))
		for i in 120:
			await f(1)
			if main.dialogue.is_open(): break
		await f(90)
		await shot("talk")
		await skip()
	main.story.debug_jump("c3_trace"); await f(40)
	await shot("subtitles")
	main.story.debug_jump("c3_stoneback"); await f(30)
	await view("dam", 0, 18, 0.0, -0.18, 9.0)
	await f(120)
	await shot("dam")
	await skip(); await f(20)
	await view("dam", 0, 6, 0.0, -0.2, 8.0)
	await f(200)
	await shot("fight")
	get_tree().quit()

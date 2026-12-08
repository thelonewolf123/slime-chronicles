extends Node
# Renders key screens to PNG: res://tools/shot.tscn -- <outdir>
var out := "/tmp"; var main; var G
func snap(name: String, frames := 45) -> void:
	for i in frames: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s/s_%s.png" % [out, name])
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_cmdline_user_args().size() > 0: out = OS.get_cmdline_user_args()[0]
	G = get_tree().root.get_node("Game")
	var EV = get_tree().root.get_node("Events")
	EV.paused_changed.connect(func(p): if p: main.menus.close_pause.call_deferred())
	EV.form_changed.connect(func(f): print("S form_changed ", f, " frame ", Engine.get_process_frames()))
	var dir := DirAccess.open("user://"); if dir and dir.file_exists("save.json"): dir.remove("save.json")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await snap("1_title", 90)
	main.menus._start(true)
	await get_tree().process_frame
	print("S after start paused=", get_tree().paused, " menus_open=", main.menus.is_open(), " player=", main.player)
	await snap("2_intro", 120)
	# skip into chapter 3 town with buildings
	while main.dialogue.is_open():
		Input.action_press("advance"); await get_tree().process_frame; Input.action_release("advance")
		for i in 8: await get_tree().process_frame
	await snap("3_hud", 30)
	for b in ["hearth","lodge","quarry","garden","cottages","market","watchtower","sawmill"]:
		if not G.state.built.has(b): G.state.built.append(b)
	G.state.forms = ["slime","warden","rootmaw","wolf"]; G.state.resources = {"wood": 84, "stone": 40, "food": 22, "essence": 9}
	main.story.debug_jump("c4_ash")
	main.kingdom.queue_free(); var k = Kingdom.new(); main.add_child(k); main.kingdom = k
	for i in 30: await get_tree().process_frame
	while main.dialogue.is_open():
		Input.action_press("advance"); await get_tree().process_frame; Input.action_release("advance")
		for i in 8: await get_tree().process_frame
	var c = main.world.place_position("spawn")
	main.player.teleport(c + Vector3(-6, 1, 34)); main.rig.yaw = 0.0; main.rig.pitch = -0.32
	print("S town paused=", get_tree().paused, " menus_open=", main.menus.is_open())
	await snap("4_town", 120)
	G.state.time = 21.5
	await snap("5_night", 120)
	G.state.time = 13.0
	main.story.debug_jump("c1_shrine")
	for i in 30: await get_tree().process_frame
	main.player.teleport(main.world.place_position("shrine") + Vector3(0, 1, 10)); main.rig.yaw = 0.0
	await snap("6_dialogue", 200)
	while main.dialogue.is_open():
		Input.action_press("advance"); await get_tree().process_frame; Input.action_release("advance")
		for i in 8: await get_tree().process_frame
	await snap("7_boss", 150)
	get_tree().quit()

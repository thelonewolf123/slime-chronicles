extends Node
# Per-system CPU cost: run the game, then switch systems off one at a time and
# compare average process+physics time.
var main
func f(n: int) -> void:
	for i in n: await get_tree().process_frame
func avg(n: int) -> String:
	var p := 0.0; var ph := 0.0
	for i in n:
		await get_tree().process_frame
		p += Performance.get_monitor(Performance.TIME_PROCESS); ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	return "process %.2f ms  physics %.2f ms" % [p / n * 1000.0, ph / n * 1000.0]
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var G = get_tree().root.get_node("Game")
	var dir := DirAccess.open("user://"); if dir and dir.file_exists("save.json"): dir.remove("save.json")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(30)
	main.menus._start(true)
	await f(30)
	G.state.quest_index = 14; G.state.built = ["hearth","lodge","cottages","market","sawmill"]
	main.player.teleport(main.world.place_position("spawn") + Vector3(5, 1, 5))
	await f(120)
	print("P all systems:      ", await avg(240))
	print("P objects=%d nodes=%d" % [Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	for n in ["Menus", "World", "Nav", "DayNight", "Story", "Kingdom", "Player", "CameraRig", "NPCs", "Spawner"]:
		var node = main.get_node_or_null(n)
		if node: node.process_mode = Node.PROCESS_MODE_DISABLED
		print("P - %-10s " % n, await avg(120))
	for c in main.get_children():
		if c is CanvasLayer: c.process_mode = Node.PROCESS_MODE_DISABLED; print("P - canvas %s " % c.name, await avg(120))
	get_tree().root.get_node("Audio").process_mode = Node.PROCESS_MODE_DISABLED
	print("P - audio    ", await avg(120))
	print("P enemies=%d npcs=%d devourables=%d" % [get_tree().get_nodes_in_group("enemies").size(), get_tree().get_nodes_in_group("npcs").size(), get_tree().get_nodes_in_group("devourables").size()])
	get_tree().quit()

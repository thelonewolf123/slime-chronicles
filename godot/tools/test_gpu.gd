extends Node
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	for i in 60: await get_tree().process_frame
	main.menus._start(true)
	for i in 90: await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	if "nograss" in args: main.world.get_node("Grass").visible = false
	if "noshadow" in args:
		for l in main.find_children("*", "DirectionalLight3D", true, false): l.shadow_enabled = false
	if "half" in args: main.world.get_node("Grass").set_blade_count(50000)
	var prims := 0.0; var calls := 0.0; var objs := 0.0
	for i in 60:
		await get_tree().process_frame
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME); calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME); objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	print("G primitives/frame=%.1fM draw_calls=%d objects=%d fps=%d" % [prims / 60 / 1e6, calls / 60, objs / 60, Performance.get_monitor(Performance.TIME_FPS)])
	get_tree().quit(); return
	# triangles per model
	var props = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/props.json"))
	var counts := {}
	for it in props.items: counts[props.models[int(it[0])]] = counts.get(props.models[int(it[0])], 0) + 1
	var total := 0
	for m in props.models:
		var t = load("res://assets/models/nature/%s.gltf" % m).instantiate()
		var tris := 0
		for mi in t.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var arr = mi.mesh.surface_get_arrays(s)
				tris += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] else arr[Mesh.ARRAY_VERTEX].size()) / 3
		t.free()
		total += tris * counts[m]
		print("G %-22s tris=%6d x%5d = %.2fM" % [m, tris, counts[m], tris * counts[m] / 1e6])
	print("G all props: %.1fM triangles" % (total / 1e6))
	get_tree().quit()

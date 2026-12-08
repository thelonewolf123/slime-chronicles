extends Node
func _ready() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	for i in 20: await get_tree().physics_frame
	var nav = main.nav; var w = main.world
	for pair in [["spawn","village"],["spawn","timberhold"],["village","shrine"],["meadow","gloamDen"]]:
		var t := Time.get_ticks_usec()
		var path: PackedVector3Array = nav.find_path(w.place_position(pair[0]), w.place_position(pair[1]))
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		var blocked := 0
		for p in path: if not nav.is_walkable(p): blocked += 1
		print("N %s->%s points=%d ms=%.1f end_dist=%.1f unwalkable_pts=%d" % [pair[0], pair[1], path.size(), ms, path[-1].distance_to(w.place_position(pair[1])) if path.size() else -1.0, blocked])
	get_tree().quit()

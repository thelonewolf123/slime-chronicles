extends Node
# Loads every script under res://scripts and reports compile errors.
func _ready() -> void:
	var bad := 0
	for f in _walk("res://scripts"):
		var s = load(f)
		if s == null or (s is GDScript and not s.can_instantiate()):
			print("C FAIL ", f); bad += 1
	print("C done, failures: ", bad)
	get_tree().quit()
func _walk(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"): out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir): out += _walk(dir + "/" + d)
	return out

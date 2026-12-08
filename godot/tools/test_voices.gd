extends Node
func _ready() -> void:
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/voices/manifest.json"))
	var missing := 0; var total := 0
	for ch in Data.chapters:
		for q in ch.quests:
			for l in q.get("intro", []) + q.get("outro", []):
				total += 1
				var f: String = m.get(l.s + "|" + l.t, "")
				if f == "" or not ResourceLoader.exists("res://assets/voices/" + f): missing += 1; print("V missing ", l.s, ": ", l.t.left(40))
	var s = load("res://assets/voices/" + m.values()[0])
	print("V lines=%d missing=%d sample=%s len=%.1fs" % [total, missing, s, s.get_length()])
	get_tree().quit()

extends Node
## Versioned save slots with atomic writes. Never deletes a save it cannot
## read.
##
## A slot is a JSON envelope written to `<root>/<slot>.json` via a `.tmp` file
## and a `.bak` of the previous good copy, so a crash mid-write leaves either
## the old save or the backup readable. Slots are migrated on load by
## SaveMigrations; the files themselves are only rewritten by save_slot.

const GAME_VERSION := "0.1.0-dev"

var root: String = "user://saves"
var legacy_path: String = "user://save.json"   ## Slime Chronicles save; read-only here


## Points the service at another slot directory and creates it.
func set_root(p_root: String) -> void:
	root = p_root
	DirAccess.make_dir_recursive_absolute(root)


func slot_path(slot: String) -> String:
	return root.path_join(slot + ".json")


func has_slot(slot: String) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func has_legacy() -> bool:
	return FileAccess.file_exists(legacy_path)


## Writes sections to slot atomically. Returns OK, the open error of the temp
## file, or the rename error.
func save_slot(slot: String, sections: Dictionary, summary: Dictionary = {}) -> Error:
	var envelope: Dictionary = {
		"format": SaveMigrations.FORMAT,
		"save_version": SaveMigrations.CURRENT_VERSION,
		"defs_version": 0,
		"game_version": GAME_VERSION,
		"created_utc": Time.get_datetime_string_from_system(true),
		"summary": summary,
		"sections": sections,
	}
	var text: String = JSON.stringify(envelope)
	DirAccess.make_dir_recursive_absolute(root)
	var path: String = slot_path(slot)
	var tmp: String = path + ".tmp"
	var bak: String = path + ".bak"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.close()
	var check: Variant = JSON.parse_string(FileAccess.get_file_as_string(tmp))
	if not (check is Dictionary):
		DirAccess.remove_absolute(tmp)
		return ERR_FILE_CORRUPT
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		var bak_err: Error = DirAccess.rename_absolute(path, bak)
		if bak_err != OK:
			return bak_err
	var err: Error = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		return err
	return OK


## Reads slot, falling back to its .bak. Never deletes or overwrites anything.
## Returns {"ok", "error", "envelope", "source"}.
func load_slot(slot: String) -> Dictionary:
	var path: String = slot_path(slot)
	var parsed: Variant = _read_dictionary(path)
	var source: String = "slot"
	if not (parsed is Dictionary):
		parsed = _read_dictionary(path + ".bak")
		source = "backup"
	if not (parsed is Dictionary):
		return {"ok": false, "error": "no readable save in slot %s" % slot, "envelope": {}, "source": ""}
	return _migrated(parsed as Dictionary, source)


## Reads the old Slime Chronicles save at legacy_path. Never writes or deletes.
func load_legacy() -> Dictionary:
	var parsed: Variant = _read_dictionary(legacy_path)
	if not (parsed is Dictionary):
		return {"ok": false, "error": "no readable legacy save", "envelope": {}, "source": ""}
	return _migrated(parsed as Dictionary, "legacy")


## Slot names (file basenames without .json) in root, sorted.
func list_slots() -> Array[String]:
	var names: Array[String] = []
	var dir: DirAccess = DirAccess.open(root)
	if dir == null:
		return names
	for file in dir.get_files():
		if file.ends_with(".json"):
			names.append(file.trim_suffix(".json"))
	names.sort()
	return names


## The parsed contents of path, or null when it is missing or not an object.
## A corrupt file is a quiet null here; the caller reports it.
func _read_dictionary(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return null
	var data: Variant = json.data
	return data if data is Dictionary else null


## Runs the migration chain and shapes the result as a load result.
func _migrated(d: Dictionary, source: String) -> Dictionary:
	var result: Dictionary = SaveMigrations.migrate(d)
	if not bool(result["ok"]):
		return {"ok": false, "error": str(result["error"]), "envelope": {}, "source": source}
	return {"ok": true, "error": "", "envelope": result["data"] as Dictionary, "source": source}


const AUTOSAVE_SLOTS := 3


## Write an autosave into auto_1, shifting auto_1 -> auto_2 -> auto_3 first
## (the oldest is overwritten). Manual slots are never touched.
func autosave(sections: Dictionary, summary: Dictionary = {}) -> Error:
	for i in range(AUTOSAVE_SLOTS - 1, 0, -1):
		var src := slot_path("auto_%d" % i)
		if FileAccess.file_exists(src):
			var err := DirAccess.copy_absolute(src, slot_path("auto_%d" % (i + 1)))
			if err != OK:
				return err
	return save_slot("auto_1", sections, summary)

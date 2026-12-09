extends Node

## Headless checks for save slots, migrations, backup fallback and legacy
## import (Saves, SaveMigrations, Game, Sim). Runs against an isolated
## user://test_saves/<name> root and verifies the real save was never touched.

var failures: int = 0

var real_md5_before: String = "absent"
var real_saves_before: Array = []


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


func file_md5(path: String) -> String:
	return FileAccess.get_md5(path) if FileAccess.file_exists(path) else "absent"


## Sorted [name, md5] pairs for the regular files of dir, empty when it is
## missing. Used to prove a directory was not touched.
func dir_md5_list(dir_path: String) -> Array:
	var result: Array = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return result
	var names: Array = Array(dir.get_files())
	names.sort()
	for name in names:
		result.append([str(name), file_md5(dir_path.path_join(str(name)))])
	return result


func sections_of(result: Dictionary) -> Dictionary:
	var envelope: Dictionary = result.get("envelope", {}) as Dictionary
	return envelope.get("sections", {}) as Dictionary


func write_text(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(text)
	f.close()


func check_isolated_root() -> void:
	var ok: bool = Saves.root.begins_with("user://test_saves/") \
		and Saves.legacy_path.begins_with("user://test_saves/") \
		and Game.save_path.begins_with("user://test_saves/")
	check("isolated_root", ok, "root=%s legacy=%s save=%s" % [Saves.root, Saves.legacy_path, Game.save_path])


func check_roundtrip_hash() -> void:
	Sim.clear_systems()
	Sim.new_world(7)
	Sim.world.flags["a"] = 1
	var things: Dictionary = Sim.world.store("things")
	things[5] = {"count": 3, "name": "log"}
	Sim.world.rng("x").randf()
	var h1: String = Sim.world.state_hash()
	var err: Error = Saves.save_slot("t1", {"sim": Sim.save_data()})
	var r: Dictionary = Saves.load_slot("t1")
	var ok: bool = err == OK and bool(r.get("ok", false))
	var h2: String = ""
	if ok:
		Sim.load_world(sections_of(r).get("sim", {}) as Dictionary)
		h2 = Sim.world.state_hash()
		ok = h2 == h1
	check("roundtrip_hash", ok, "save=%s load_ok=%s error=%s h1=%s h2=%s" % [
		error_string(err), str(r.get("ok", false)), str(r.get("error", "")), h1, h2])


func check_int_keys() -> void:
	var things: Dictionary = Sim.world.store("things")
	var record: Dictionary = things.get(5, {}) as Dictionary
	var ok: bool = things.has(5) and str(record.get("name", "")) == "log"
	check("int_keys_restored", ok, "has_5=%s keys=%s" % [str(things.has(5)), str(things.keys())])


func check_rng_continues() -> void:
	Sim.clear_systems()
	Sim.new_world(8)
	Sim.world.rng("y").randf()
	var err: Error = Saves.save_slot("t2", {"sim": Sim.save_data()})
	var expected: float = Sim.world.rng("y").randf()
	var r: Dictionary = Saves.load_slot("t2")
	var ok: bool = err == OK and bool(r.get("ok", false))
	var got: float = -1.0
	if ok:
		Sim.load_world(sections_of(r).get("sim", {}) as Dictionary)
		got = Sim.world.rng("y").randf()
		ok = got == expected
	check("rng_continues", ok, "expected=%f got=%f" % [expected, got])


func check_backup_written() -> void:
	var err1: Error = Saves.save_slot("t3", {"n": 1})
	var err2: Error = Saves.save_slot("t3", {"n": 2})
	var bak: String = Saves.slot_path("t3") + ".bak"
	var ok: bool = err1 == OK and err2 == OK and FileAccess.file_exists(bak)
	check("backup_written", ok, "err1=%s err2=%s bak_exists=%s" % [
		error_string(err1), error_string(err2), str(FileAccess.file_exists(bak))])


func check_backup_fallback() -> void:
	var path: String = Saves.slot_path("t3")
	write_text(path, "{garbage")
	var r: Dictionary = Saves.load_slot("t3")
	var ok: bool = bool(r.get("ok", false)) and str(r.get("source", "")) == "backup"
	check("backup_fallback", ok, "ok=%s source=%s error=%s" % [
		str(r.get("ok", false)), str(r.get("source", "")), str(r.get("error", ""))])


func check_newer_refused() -> void:
	var path: String = Saves.slot_path("t4")
	write_text(path, JSON.stringify({"format": "marrowborn-save", "save_version": 99, "sections": {}}))
	var md5_before: String = FileAccess.get_md5(path)
	var r: Dictionary = Saves.load_slot("t4")
	var md5_after: String = FileAccess.get_md5(path)
	var ok: bool = not bool(r.get("ok", false)) \
		and str(r.get("error", "")).contains("newer") \
		and md5_after == md5_before
	check("newer_refused", ok, "ok=%s error=%s md5=%s/%s" % [
		str(r.get("ok", false)), str(r.get("error", "")), md5_before, md5_after])


func check_legacy_import() -> void:
	var legacy: Dictionary = {
		"version": 1,
		"quest_index": 15,
		"quest_progress": 2,
		"resources": {"wood": 33, "stone": 0, "food": 0, "essence": 0},
		"devoured": {},
		"built": ["hearth"],
		"forms": ["slime", "warden"],
		"time": 14.5,
		"flags": {"story_started": true},
	}
	write_text(Saves.legacy_path, JSON.stringify(legacy))
	var main_path: String = Saves.slot_path("main")
	if FileAccess.file_exists(main_path):
		DirAccess.remove_absolute(main_path)
	var md5_before: String = FileAccess.get_md5(Saves.legacy_path)
	var loaded: bool = Game.load_save()
	var quest: Variant = Game.state.get("quest_index")
	var wood: Variant = Game.state.resources.get("wood")
	var md5_after: String = FileAccess.get_md5(Saves.legacy_path)
	var ok: bool = loaded \
		and quest == 15 and typeof(quest) == TYPE_INT \
		and wood == 33 and typeof(wood) == TYPE_INT \
		and md5_after == md5_before
	check("legacy_import", ok, "loaded=%s quest=%s(%s) wood=%s(%s) md5=%s/%s" % [
		str(loaded), str(quest), type_string(typeof(quest)), str(wood), type_string(typeof(wood)), md5_before, md5_after])


func check_save_after_import() -> void:
	var md5_before: String = FileAccess.get_md5(Saves.legacy_path)
	Game.begin_sim()
	Game.save()
	var has: bool = Saves.has_slot("main")
	var md5_after: String = FileAccess.get_md5(Saves.legacy_path)
	var r: Dictionary = Saves.load_slot("main")
	var sections: Dictionary = sections_of(r)
	var ok: bool = has and md5_after == md5_before \
		and bool(r.get("ok", false)) \
		and sections.has("legacy") and sections.has("sim")
	check("save_after_import_keeps_legacy", ok, "has=%s ok=%s sections=%s md5=%s/%s" % [
		str(has), str(r.get("ok", false)), str(sections.keys()), md5_before, md5_after])


func check_continue_uses_slot() -> void:
	Game.reset()
	var loaded: bool = Game.load_save()
	var ok: bool = loaded and Sim.world != null
	check("continue_uses_slot", ok, "loaded=%s world=%s" % [str(loaded), str(Sim.world != null)])


func check_autosave_rotation() -> void:
	var main_md5 := file_md5(Saves.slot_path("main"))
	for i in 4:
		Saves.autosave({"n": {"i": i}})
	var newest: Dictionary = Saves.load_slot("auto_1")
	var oldest: Dictionary = Saves.load_slot("auto_3")
	var ok: bool = bool(newest.get("ok", false)) and bool(oldest.get("ok", false)) \
		and int(sections_of(newest).n.i) == 3 and int(sections_of(oldest).n.i) == 1 \
		and not Saves.has_slot("auto_4") and file_md5(Saves.slot_path("main")) == main_md5
	check("autosave_rotation", ok, "auto_1/auto_3 contents or main slot changed")


func check_real_save_untouched() -> void:
	var real_path := "user://save.json"
	var real_md5_after: String = FileAccess.get_md5(real_path) if FileAccess.file_exists(real_path) else "absent"
	var real_saves_after: Array = dir_md5_list("user://saves")
	var ok: bool = real_md5_after == real_md5_before and real_saves_after == real_saves_before
	check("real_save_untouched", ok, "save=%s/%s saves_before=%s saves_after=%s" % [
		real_md5_before, real_md5_after, str(real_saves_before), str(real_saves_after)])


func _ready() -> void:
	var real_path := "user://save.json"
	real_md5_before = FileAccess.get_md5(real_path) if FileAccess.file_exists(real_path) else "absent"
	real_saves_before = dir_md5_list("user://saves")
	Game.use_test_save_root("test_saves")

	check_isolated_root()
	check_roundtrip_hash()
	check_int_keys()
	check_rng_continues()
	check_backup_written()
	check_backup_fallback()
	check_newer_refused()
	check_legacy_import()
	check_save_after_import()
	check_continue_uses_slot()
	check_autosave_rotation()
	check_real_save_untouched()

	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

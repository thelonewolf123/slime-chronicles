class_name SaveMigrations
extends RefCounted
## Upgrades any known save dictionary to the current envelope format.
##
## A save is an envelope: {"format", "save_version", "defs_version",
## "game_version", "created_utc", "summary", "sections"}. Legacy Slime
## Chronicles saves were a flat state dictionary with "version" and
## "quest_index"; they are wrapped as the one "legacy" section so nothing is
## dropped. Migration is pure: the input dictionary is never mutated.

const FORMAT := "marrowborn-save"
const CURRENT_VERSION := 1


## The format version of d, 0 for a legacy Slime Chronicles state, or -1 when
## the dictionary is not a save at all.
static func detect_version(d: Dictionary) -> int:
	if str(d.get("format", "")) == FORMAT:
		return int(d.get("save_version", -1))
	if d.has("quest_index") or d.has("version"):
		return 0
	return -1


## Migrates d to CURRENT_VERSION. Returns {"ok", "error", "data",
## "from_version"}; on failure data is the input untouched.
static func migrate(d: Dictionary) -> Dictionary:
	var from_version: int = detect_version(d)
	if from_version < 0:
		return {"ok": false, "error": "unrecognised save format", "data": d, "from_version": from_version}
	if from_version > CURRENT_VERSION:
		return {
			"ok": false,
			"error": "save was made by a newer version (v%d); it was left untouched" % from_version,
			"data": d,
			"from_version": from_version,
		}
	var data: Dictionary = d
	var v: int = from_version
	while v < CURRENT_VERSION:
		match v:
			0:
				data = _migrate_0_to_1(data)
			_:
				return {
					"ok": false,
					"error": "no migration from save version %d" % v,
					"data": d,
					"from_version": from_version,
				}
		v += 1
	return {"ok": true, "error": "", "data": data, "from_version": from_version}


## Wraps a legacy flat state as the "legacy" section of a v1 envelope.
static func _migrate_0_to_1(legacy: Dictionary) -> Dictionary:
	return {
		"format": FORMAT,
		"save_version": 1,
		"defs_version": 0,
		"game_version": "legacy-import",
		"created_utc": "",
		"summary": {},
		"sections": {"legacy": legacy},
	}

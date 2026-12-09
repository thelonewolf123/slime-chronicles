extends Node
## Read-only, validated game content from res://data/defs (built by godot/defs-src/build.mjs).
const DIR := "res://data/defs/"
var version: int = 0
var items: Dictionary = {}
var skills: Dictionary = {}
var skill_max: int = 20
var needs: Dictionary = {}
var temperament: Array = []
var tuning: Dictionary = {}
var assets: Dictionary = {}
var peoples: Dictionary = {}
var citizens: Dictionary = {}
var recipes: Dictionary = {}
var workshops: Dictionary = {}
var designs: Dictionary = {}
var concepts: Dictionary = {}
var findings: Dictionary = {}
var design_aliases: Dictionary = {}
var errors: Array[String] = []


func _ready() -> void:
	load_all()


## Reloads every defs file from disk and validates the result. Errors are
## collected in errors (and pushed to the log) instead of aborting, so a
## broken content file cannot take the whole game down.
func load_all() -> void:
	errors.clear()
	version = 0
	items = {}
	skills = {}
	skill_max = 20
	needs = {}
	temperament = []
	tuning = {}
	assets = {}
	peoples = {}
	citizens = {}
	recipes = {}
	workshops = {}
	designs = {}
	design_aliases = {}
	concepts = {}
	findings = {}

	var manifest: Dictionary = _read("manifest")
	version = int(manifest.get("defs_version", 0))
	for name in manifest.get("files", []):
		var data: Dictionary = _read(str(name))
		match str(name):
			"items":
				items = data
			"skills":
				skills = data.get("skills", {})
				skill_max = int(data.get("max", 20))
			"needs":
				needs = data.get("needs", {})
				temperament = data.get("temperament", [])
			"tuning":
				tuning = data
			"assets":
				assets = data
			"citizens":
				peoples = data.get("peoples", {})
				citizens = data.get("citizens", {})
			"recipes":
				recipes = data.get("recipes", {})
				workshops = data.get("workshops", {})
			"designs":
				designs = data.get("designs", {})
				design_aliases = data.get("aliases", {})
			"concepts":
				concepts = data.get("concepts", {})
				findings = data.get("findings", {})
	_check()
	for e in errors:
		push_error(e)


## Parses DIR + name + ".json". A missing file or a JSON value that is not an
## object records an error and yields an empty Dictionary.
func _read(name: String) -> Dictionary:
	var path := DIR + name + ".json"
	if not FileAccess.file_exists(path):
		errors.append("defs: missing file %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("defs: %s is not a JSON object" % path)
		return {}
	return parsed


## Cross-file validation: ids need a name and category, and tools must point at
## a skill that exists in skills.json.
func _check() -> void:
	for id in items:
		var item: Dictionary = items[id]
		if not item.has("name"):
			errors.append("defs: item %s has no name" % id)
		if not item.has("category"):
			errors.append("defs: item %s has no category" % id)
			continue
		if str(item["category"]) != "tool":
			continue
		var tool: Dictionary = item.get("tool", {})
		var skill_id := str(tool.get("skill", ""))
		if skill_id.is_empty():
			errors.append("defs: tool %s has no tool.skill" % id)
		elif not skills.has(skill_id):
			errors.append("defs: tool %s uses unknown skill %s" % [id, skill_id])


func item(id: String) -> Dictionary: return items.get(id, {})


func has_item(id: String) -> bool: return items.has(id)


func skill(id: String) -> Dictionary: return skills.get(id, {})


func need(id: String) -> Dictionary: return needs.get(id, {})


## The canonical design id after following aliases ("sawmill" -> "sawpit").
func design_id(id: String) -> String:
	var key := id
	var guard := 0
	while design_aliases.has(key) and guard < 16:
		key = str(design_aliases[key])
		guard += 1
	return key


## A design definition by id or alias, or {} when unknown.
func design(id: String) -> Dictionary: return designs.get(design_id(id), {})


func tune(key: String, fallback: Variant = null) -> Variant: return tuning.get(key, fallback)


## Sorted ids of items carrying tag.
func items_with_tag(tag: String) -> Array[String]:
	var out: Array[String] = []
	for id in items:
		var tags: Array = items[id].get("tags", [])
		if tag in tags:
			out.append(str(id))
	out.sort()
	return out

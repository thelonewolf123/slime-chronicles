extends Node

## Headless checks for the validated game content autoload (Defs).

var failures: int = 0


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


func _ready() -> void:
	var joined: String = " | ".join(Defs.errors)
	check("no_errors", Defs.errors.is_empty(), joined)

	check("version", Defs.version >= 1, "defs_version=%d" % Defs.version)

	check("has_log", Defs.has_item("log"), "item 'log' missing")

	var axe: Dictionary = Defs.item("axe_iron")
	var axe_skill: String = str(axe.get("tool", {}).get("skill", ""))
	check("tool_skill", axe_skill == "felling" and Defs.skills.has("felling"),
		"axe_iron tool.skill=%s has_felling=%s" % [axe_skill, str(Defs.skills.has("felling"))])

	var tuned: int = int(Defs.tune("ticks_per_day", 0))
	var clock_ticks: int = SimClock.new().ticks_per_day
	check("tuning_matches_clock", tuned == clock_ticks, "tuning=%d clock=%d" % [tuned, clock_ticks])

	var buildings: Array[String] = Defs.items_with_tag("building")
	var missing: Array[String] = []
	for id in ["log", "plank", "stone", "thatch"]:
		if not (id in buildings):
			missing.append(id)
	check("building_tag", missing.is_empty(), "building tag missing %s (got %s)" % [str(missing), str(buildings)])

	var unnamed: Array[String] = []
	for id in Defs.items:
		if str(Defs.items[id].get("name", "")).is_empty():
			unnamed.append(str(id))
	check("all_items_named", unnamed.is_empty(), "items without a name: %s" % str(unnamed))

	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

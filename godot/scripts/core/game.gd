extends Node
## Persistent game state and save/load. Everything that must survive a reload
## lives in `state`; scene nodes read from it and write through the helpers.

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1

var state := {}
var player: Node3D = null        ## set by the player on _ready
var world = null                 ## the World node (terrain height queries)
var nav = null                   ## Nav (pathfinding) — set by main
var story = null                 ## Story (quest runtime) — set by main
var kingdom = null               ## Kingdom (nation building) — set by main


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reset()


func reset() -> void:
	state = {
		"version": SAVE_VERSION,
		"hp": 100.0, "hp_max": 100.0,
		"mana": 60.0, "mana_max": 60.0,
		"skills": {},                    # skill id -> unlocked (the story grants them)
		"devoured": {},                  # kind -> count
		"eaten_ids": [],                 # unique pickups already devoured
		"flags": {},                     # story flags
		"position": null,                # [x, y, z] on save
		"quest_index": 0,                # index into Data.quests (flattened chapters)
		"quest_progress": 0,
		"forms": ["slime"],              # unlocked forms
		"form": "slime",
		"resources": {"wood": 0, "stone": 0, "food": 0, "essence": 0},
		"built": [],                     # building ids
		"time": 9.0,                     # hour of day 0..24
		"settings": {},
	}


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save() -> void:
	if player:
		var p := player.global_position
		state.position = [p.x, p.y, p.z]
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(state))


func load_save() -> bool:
	if not has_save():
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY or int(data.get("version", 0)) != SAVE_VERSION:
		return false
	reset()
	state.merge(data, true)
	return true


func damage(amount: float) -> void:
	if state.hp <= 0.0:
		return
	state.hp = maxf(0.0, state.hp - amount)
	Events.player_damaged.emit(amount)
	if state.hp <= 0.0:
		Events.player_died.emit()


func heal(amount: float) -> void:
	state.hp = minf(state.hp_max, state.hp + amount)


func spend_mana(amount: float) -> bool:
	if state.mana < amount:
		return false
	state.mana -= amount
	return true


func flag(name: String) -> bool:
	return bool(state.flags.get(name, false))


func set_flag(name: String, value := true) -> void:
	state.flags[name] = value


func record_devour(kind: String, id := "") -> void:
	state.devoured[kind] = int(state.devoured.get(kind, 0)) + 1
	if id != "" and not state.eaten_ids.has(id):
		state.eaten_ids.append(id)


func height_at(x: float, z: float) -> float:
	return world.height_at(x, z) if world else 0.0


func add_resources(res: Dictionary) -> void:
	for k in res:
		state.resources[k] = int(state.resources.get(k, 0)) + int(res[k])
	Events.resources_changed.emit()


func can_afford(cost: Dictionary) -> bool:
	for k in cost:
		if int(state.resources.get(k, 0)) < int(cost[k]):
			return false
	return true


func pay(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	for k in cost:
		state.resources[k] = int(state.resources[k]) - int(cost[k])
	Events.resources_changed.emit()
	return true


func unlock_skill(id: String) -> void:
	if not state.skills.get(id, false):
		state.skills[id] = true
		Events.skill_unlocked.emit(id)


func unlock_form(id: String) -> void:
	if not state.forms.has(id):
		state.forms.append(id)
		Events.form_unlocked.emit(id)

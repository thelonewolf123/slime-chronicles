extends Node
## Persistent game state and save/load. Everything that must survive a reload
## lives in `state`; scene nodes read from it and write through the helpers.

var save_path := "user://save.json"
const SAVE_VERSION := 1
const SLOT := "main"

var state := {}
var player: Node3D = null        ## set by the player on _ready
var world = null                 ## the World node (terrain height queries)
var nav = null                   ## Nav (pathfinding) — set by main
var story = null                 ## Story (quest runtime) — set by main
var kingdom = null               ## Kingdom (nation building) — set by main

const LEGACY_ITEMS := {"wood": "plank", "stone": "stone", "food": "berries", "essence": "marrow_shard"}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save-root="):
			use_save_root(arg.trim_prefix("--save-root="))
	SimSetup.install()
	reset()


func use_save_root(root: String) -> void:
	DirAccess.make_dir_recursive_absolute(root)
	save_path = root.path_join("save.json")
	Saves.set_root(root.path_join("saves"))
	Saves.legacy_path = save_path


func use_test_save_root(test_name: String) -> void:
	var root := "user://test_saves/" + test_name
	DirAccess.make_dir_recursive_absolute(root)
	var dir := DirAccess.open(root)
	if dir:
		for file in dir.get_files():
			dir.remove(file)
	use_save_root(root)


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
		"world_seed": 1,
	}
	Sim.world = null
	Sim.running = false


func has_save() -> bool:
	return Saves.has_slot(SLOT) or Saves.has_legacy()


const AUTOSAVE_SECONDS := 300.0
var _autosave_timer := 0.0


func _process(delta: float) -> void:
	if not Sim.running or Sim.world == null or get_tree().paused:
		return
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_SECONDS:
		_autosave_timer = 0.0
		autosave()


## Rotating autosave (auto_1..3); the main slot is left alone.
func autosave() -> void:
	if player:
		var p := player.global_position
		state.position = [p.x, p.y, p.z]
	Saves.autosave({"legacy": state, "sim": Sim.save_data()}, {"quest_index": int(state.get("quest_index", 0)), "time": float(state.get("time", 9.0))})


func save() -> void:
	if player:
		var p := player.global_position
		state.position = [p.x, p.y, p.z]
	Saves.save_slot(SLOT, {"legacy": state, "sim": Sim.save_data()}, {"quest_index": int(state.get("quest_index", 0)), "time": float(state.get("time", 9.0))})


func load_save() -> bool:
	var result: Dictionary = Saves.load_slot(SLOT) if Saves.has_slot(SLOT) else Saves.load_legacy()
	if not bool(result.get("ok", false)):
		push_warning("Save not loaded: " + str(result.get("error", "")))
		return false
	var sections: Dictionary = result.envelope.get("sections", {})
	var legacy: Dictionary = sections.get("legacy", {})
	if legacy.is_empty():
		return false
	reset()
	state.merge(legacy, true)
	# JSON turns ints into floats; restore the ones the rest of the code assumes.
	for key in ["version", "quest_index", "quest_progress", "world_seed"]:
		if state.has(key):
			state[key] = int(state[key])
	for k in state.resources:
		state.resources[k] = int(state.resources[k])
	for k in state.devoured:
		state.devoured[k] = int(state.devoured[k])
	var sim_data: Dictionary = sections.get("sim", {})
	SimSetup.install()
	if not sim_data.is_empty():
		Sim.load_world(sim_data)
		SimSetup.prepare_world()
	else:
		Sim.world = null
	return true


## Called once a game is started or loaded.
func begin_sim() -> void:
	SimSetup.install()
	if Sim.world == null:
		Sim.new_world(int(state.get("world_seed", 1)))
		Sim.world.clock.set_hour(float(state.get("time", 9.0)))
	SimSetup.prepare_world()
	Sim.running = true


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


func add_resources(res: Dictionary, at: Variant = null) -> void:
	if Sim.world == null:
		return
	var pos: Vector3 = Vector3.ZERO
	if at is Vector3:
		pos = at as Vector3
	elif player:
		pos = player.global_position
	var i := 0
	for k in res:
		var amount := int(res[k])
		if amount <= 0:
			continue
		var def_id := str(LEGACY_ITEMS.get(str(k), ""))
		if def_id == "":
			continue
		var offset := Vector3(cos(float(i) * 2.1), 0.0, sin(float(i) * 2.1)) * 1.2
		_cmd("spawn_item", {"def": def_id, "count": amount, "pos": Items.arr(pos + offset)})
		i += 1
	Events.resources_changed.emit()


func can_afford(cost: Dictionary) -> bool:
	if Sim.world == null:
		return false
	for k in cost:
		var def_id := str(LEGACY_ITEMS.get(str(k), ""))
		if def_id == "":
			return false
		if Items.stockpile_total(Sim.world, def_id) < int(cost[k]):
			return false
	return true


func pay(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	var converted: Dictionary = {}
	for k in cost:
		var def_id := str(LEGACY_ITEMS[str(k)])
		converted[def_id] = int(converted.get(def_id, 0)) + int(cost[k])
	var result := _cmd("consume_stockpiled", {"cost": converted}) == ""
	Events.resources_changed.emit()
	return result


## Total of a legacy resource key sitting in stockpiles (0 without a world).
func stockpiled(key: String) -> int:
	if Sim.world == null:
		return 0
	var def_id := str(LEGACY_ITEMS.get(key, ""))
	if def_id == "":
		return 0
	return Items.stockpile_total(Sim.world, def_id)


## Test/debug helper: stake a stockpile at pos when none covers it, then load
## the legacy resource amounts straight into it.
func grant_stockpiled(res: Dictionary, pos: Vector3) -> void:
	if Sim.world == null:
		return
	var stockpile := Items.stockpile_at(Sim.world, pos)
	if stockpile == 0:
		_cmd("stake_stockpile", {"pos": Items.arr(pos), "radius": 6.0})
		stockpile = Items.stockpile_at(Sim.world, pos)
	if stockpile == 0:
		return
	for k in res:
		var def_id := str(LEGACY_ITEMS.get(str(k), ""))
		var amount := int(res[k])
		if def_id == "" or amount <= 0:
			continue
		_cmd("spawn_in_container", {"container": stockpile, "def": def_id, "count": amount})


## Move the legacy counters into a physical stockpile once, for old saves.
func migrate_legacy_resources(pos: Vector3) -> void:
	if Sim.world == null:
		return
	var has_any := false
	for k in state.resources:
		if int(state.resources[k]) > 0:
			has_any = true
			break
	if not has_any:
		return
	var stockpile := Items.stockpile_at(Sim.world, pos)
	if stockpile == 0:
		_cmd("stake_stockpile", {"pos": Items.arr(pos), "radius": 4.0})
		stockpile = Items.stockpile_at(Sim.world, pos)
	for k in state.resources:
		var def_id := str(LEGACY_ITEMS.get(str(k), ""))
		var amount := int(state.resources[k])
		if def_id == "" or amount <= 0:
			continue
		var room := Items.room_for(Sim.world, stockpile, def_id) if stockpile != 0 else 0
		var stored := mini(amount, room)
		if stored > 0:
			_cmd("spawn_in_container", {"container": stockpile, "def": def_id, "count": stored})
		var leftover := amount - stored
		if leftover > 0:
			_cmd("spawn_item", {"def": def_id, "count": leftover, "pos": Items.arr(pos)})
	for k in state.resources:
		state.resources[k] = 0
	Events.toast.emit("Your stores now sit in a stockpile")


## Found the settlement once, at pos. A no-op when there is no world or one is
## already founded (e.g. while continuing a save).
func found_settlement(pos: Vector3) -> void:
	if Sim.world != null and not Sim.world.flags.has("settlement"):
		_cmd("found_settlement", {"pos": Items.arr(pos)})


func _cmd(kind: String, args: Dictionary) -> String:
	return Sim.execute(SimCommand.new(kind, args, 0))


func unlock_skill(id: String) -> void:
	if not state.skills.get(id, false):
		state.skills[id] = true
		Events.skill_unlocked.emit(id)


func unlock_form(id: String) -> void:
	if not state.forms.has(id):
		state.forms.append(id)
		Events.form_unlocked.emit(id)

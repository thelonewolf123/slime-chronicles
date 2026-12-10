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

## Legacy counters become real items. Old "food" never spoiled, so it becomes
## preserved dried meat (berries would rot away within days of loading a save).
const LEGACY_ITEMS := {"wood": "plank", "stone": "stone", "food": "dried_meat", "essence": "marrow_shard"}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save-root="):
			use_save_root(arg.trim_prefix("--save-root="))
	SimSetup.install()
	if not Sim.sim_event.is_connected(_on_sim_event):
		Sim.sim_event.connect(_on_sim_event)
	reset()
	_watch_web_page()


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
		"organs": [],                    # organ ids grown from absorbed remains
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
const KEEP_SAVED_SECONDS := 60.0    ## the slot Continue loads is never older than this
const PROGRESS_SAVE_DELAY := 3.0    ## after a building stage/finish, save shortly
var _autosave_timer := 0.0
var _keep_timer := 0.0
var _progress_save := -1.0        ## seconds to a pending progress save; < 0 none
var _js_cbs: Array = []             ## keeps the web page-hide callbacks alive


func _process(delta: float) -> void:
	if not Sim.running or Sim.world == null or get_tree().paused:
		return
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_SECONDS:
		_autosave_timer = 0.0
		autosave()
	_keep_timer += delta
	if _progress_save > 0.0:
		_progress_save = maxf(0.0, _progress_save - delta)
	if _keep_timer >= KEEP_SAVED_SECONDS or _progress_save == 0.0:
		if save_if_playing():
			_keep_timer = 0.0
			_progress_save = -1.0


## Save to the slot Continue loads, but only mid-play and not inside a
## conversation or cutscene (the player is locked then); false when skipped.
func save_if_playing() -> bool:
	if not Sim.running or Sim.world == null or player == null or not is_instance_valid(player):
		return false
	if bool(player.get("input_locked")):
		return false
	save()
	return true


func _notification(what: int) -> void:
	# Closing the window or leaving the app: keep what was done since the last save.
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		_save_on_leave()


func _save_on_leave() -> void:
	if not Sim.running or Sim.world == null or player == null or not is_instance_valid(player):
		return
	save()
	_keep_timer = 0.0


## In the browser, closing or switching away from the tab hides the page:
## save then (the tab may never come back).
func _watch_web_page() -> void:
	if not OS.has_feature("web"):
		return
	var on_hide = JavaScriptBridge.create_callback(func(_args): _save_on_leave())
	var on_vis = JavaScriptBridge.create_callback(func(_args):
		if str(JavaScriptBridge.eval("document.visibilityState", true)) == "hidden":
			_save_on_leave())
	_js_cbs = [on_hide, on_vis]
	JavaScriptBridge.get_interface("window").addEventListener("pagehide", on_hide)
	JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", on_vis)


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


## The settlement's centre, from the story's kingdom place (legacy name).
func kingdom_centre() -> Vector3:
	if world == null:
		return Vector3.ZERO
	var place := "spawn"
	if Data.raw.has("kingdom"):
		var kingdom: Dictionary = Data.raw.get("kingdom", {})
		place = String(kingdom.get("place", "spawn"))
	return world.place_position(place)


## Where a design is (or will be): its complete site, else any site, else the
## legacy plot offset from the kingdom centre, else the centre itself.
func design_position(design: String) -> Vector3:
	var id := Defs.design_id(design)
	if Sim.world != null:
		var complete := ConstructionSystem.sites_of(Sim.world, id, "complete")
		var any := complete if not complete.is_empty() else ConstructionSystem.sites_of(Sim.world, id)
		if not any.is_empty():
			var sites := Sim.world.store("sites")
			if sites.has(any[0]):
				return Items.vec((sites[any[0]] as Dictionary).get("pos", []))

	var legacy: Dictionary = Defs.design(id).get("legacy", {})
	var plot: Array = legacy.get("plot", [])
	if plot.size() >= 2:
		var centre := kingdom_centre()
		var x := centre.x + float(plot[0])
		var z := centre.z + float(plot[1])
		return Vector3(x, height_at(x, z), z)
	return kingdom_centre()


## Old saves list buildings by id but have no sites. Place a complete site for
## each one that is not already represented, at its legacy plot. Idempotent:
## sites already present (complete or under construction) are left alone.
func migrate_legacy_buildings() -> void:
	if Sim.world == null:
		return
	for raw_id in state.get("built", []):
		var id := String(raw_id)
		if Defs.design(id).is_empty():
			continue
		var design := Defs.design_id(id)
		if not ConstructionSystem.sites_of(Sim.world, design).is_empty():
			continue
		_cmd("place_complete", {
			"design": design,
			"pos": Items.arr(design_position(design)),
			"rot": 0.0,
		})
	state.flags["buildings_migrated"] = true


## Sim -> legacy bridge: a finished building becomes a legacy build event and a
## state.built entry, so the story and old save shape keep working.
func _on_sim_event(event: Dictionary) -> void:
	var kind := str(event.get("type", ""))
	if kind in ["site_stage", "building_built", "building_repaired", "site_staked", "tree_felled", "tree_planted"]:
		_progress_save = PROGRESS_SAVE_DELAY
	if kind != "building_built":
		return
	var design := Defs.design_id(str(event.get("design", "")))
	if design.is_empty():
		return
	Events.building_built.emit(design)
	var built: Array = state.get("built", [])
	if not built.has(design):
		built.append(design)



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
		var def_id := _item_def(str(k))
		if def_id == "":
			continue
		var offset := Vector3(cos(float(i) * 2.1), 0.0, sin(float(i) * 2.1)) * 1.2
		_cmd("spawn_item", {"def": def_id, "count": amount, "pos": Items.arr(pos + offset)})
		i += 1
	Events.resources_changed.emit()


## A legacy resource key (wood, stone, food, essence) or an item id.
func _item_def(key: String) -> String:
	if LEGACY_ITEMS.has(key):
		return str(LEGACY_ITEMS[key])
	return key if not Defs.item(key).is_empty() else ""


## Put items (item id -> count) straight into the camp stores, or at the
## player's feet when there is no camp yet.
func grant_items(items: Dictionary) -> void:
	if Sim.world == null:
		return
	var stockpile := int(Sim.world.flags.get("settlement", {}).get("stockpile", 0))
	for k in items:
		var def_id := _item_def(str(k))
		var count := int(items[k])
		if def_id == "" or count <= 0:
			continue
		if stockpile != 0:
			var room := Items.room_for(Sim.world, stockpile, def_id)
			var stored := mini(count, room)
			if stored > 0:
				_cmd("spawn_in_container", {"container": stockpile, "def": def_id, "count": stored})
			count -= stored
		if count > 0:
			var at := kingdom_centre() if stockpile != 0 else (player.global_position if player else Vector3.ZERO)
			_cmd("spawn_item", {"def": def_id, "count": count, "pos": Items.arr(at)})
	Events.resources_changed.emit()


func has_organ(id: String) -> bool:
	return Array(state.get("organs", [])).has(id)


## Grow an organ: remember it, then unlock whatever skill or form it carries.
## Returns false when Ethan already has it.
func grant_organ(id: String) -> bool:
	if id == "" or has_organ(id):
		return false
	if not state.has("organs"):
		state["organs"] = []
	(state.organs as Array).append(id)
	var info: Dictionary = Data.organ(id)
	Events.organ_gained.emit(id)
	Events.toast.emit("New organ: " + str(info.get("name", id)))
	var skill_id := str(info.get("skill", ""))
	if skill_id != "":
		unlock_skill(skill_id)
		Events.toast.emit("New skill: " + str(Data.skill(skill_id).get("name", skill_id)))
	var form_id := str(info.get("form", ""))
	if form_id != "":
		unlock_form(form_id)
		Events.toast.emit("New form: " + str(Data.form(form_id).get("name", form_id)))
	return true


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


## Where the camp is founded, relative to the kingdom centre.
const SETTLEMENT_OFFSET := Vector3(-12, 0, 8)


## True once the story has reached the point where settlers arrive
## (story.json kingdom.founded_after). Before that the hollow is wilderness.
func settlement_due() -> bool:
	var kingdom: Dictionary = Data.raw.get("kingdom", {})
	var after := str(kingdom.get("founded_after", ""))
	if after.is_empty():
		return true
	var index := Data.quest_index(after)
	return index < 0 or int(state.get("quest_index", 0)) > index


## Found the camp if the story has reached it (or always, with force).
func ensure_settlement(force := false) -> void:
	if force or settlement_due():
		found_settlement(kingdom_centre() + SETTLEMENT_OFFSET)


## Found the settlement once, at pos. A no-op when there is no world or one is
## already founded (e.g. while continuing a save).
func found_settlement(pos: Vector3) -> void:
	if Sim.world != null and not Sim.world.flags.has("settlement"):
		_cmd("found_settlement", {"pos": Items.arr(pos)})
		# The new village learns which buildings the story keeps for Ethan.
		if story != null and is_instance_valid(story) and story.has_method("_village_policy"):
			story.call("_village_policy", story.call("current"))


## Raise (or lower) the village's trust in Ethan. kind groups gains that share
## a daily cap ("hauling"); see VillageSystem.
func earn_trust(delta: float, reason: String, kind := "default") -> void:
	if Sim.world != null and Sim.world.flags.has("settlement"):
		_cmd("village_trust", {"delta": delta, "reason": reason, "kind": kind})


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

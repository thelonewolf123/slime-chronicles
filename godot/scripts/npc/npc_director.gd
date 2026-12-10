class_name NPCDirector
extends Node
## Owns every story NPC. Creates one NPC per Data.raw.npcs entry, then keeps
## its placement, routine and dialogue in sync with the active quest.

var _npcs: Dictionary = {}         ## npc_id -> NPC
var _placed: Dictionary = {}       ## npc_id -> true once it has been placed


func _ready() -> void:
	var host := get_parent()
	if host == null:
		host = self

	for key in Data.raw.npcs:
		var id := str(key)
		var info: Dictionary = Data.raw.npcs[key]
		var npc := NPC.new()
		npc.name = "NPC_" + id
		npc.npc_id = id
		npc.display_name = str(info.get("name", id))
		npc.model_path = str(info.get("model", ""))
		npc.model_height = float(info.get("height", 1.75))
		npc.label_color = Color.from_string(str(info.get("color", "#ffd58a")), Color("#ffd58a"))
		npc.greet_anim = str(info.get("greet", "Wave"))

		var tint_value = info.get("tint", {})
		if typeof(tint_value) == TYPE_DICTIONARY:
			npc.tint = tint_value

		host.add_child(npc)
		npc.talked.connect(_on_talked)
		_add_glow(npc, info)
		_npcs[id] = npc

	Events.quest_started.connect(_on_quest_changed)
	Events.quest_completed.connect(_on_quest_changed)
	_apply_all()


func _add_glow(npc: NPC, info: Dictionary) -> void:
	if not info.has("glow"):
		return
	var light := OmniLight3D.new()
	light.name = "Glow"
	light.omni_range = 4.0
	light.light_energy = 1.2
	light.light_color = Color.from_string(str(info["glow"]), Color.WHITE)
	light.position = Vector3(0.0, npc.model_height * 0.6 + 0.4, 0.0)
	npc.add_child(light)


# --- placement ---------------------------------------------------------------

func _on_quest_changed(_quest: Dictionary) -> void:
	_apply_all()


func _apply_all() -> void:
	for id in _npcs:
		_apply_placement(_npcs[id] as NPC)


func _apply_placement(npc: NPC) -> void:
	var info: Dictionary = Data.npc(npc.npc_id)
	var entry := _choose_entry(info)

	if entry.is_empty():
		npc.set_available(false)
		return

	npc.set_available(true)

	var base := _place(str(entry.get("at", "")))
	var offset := _offset(entry.get("offset", []))
	var home := _ground(base + offset)
	var routine: Array = []
	var routine_value = entry.get("routine", [])
	if typeof(routine_value) == TYPE_ARRAY:
		routine = routine_value

	npc.apply_schedule(home, routine)

	var first := not _placed.has(npc.npc_id)
	if first:
		npc.global_position = home
		_placed[npc.npc_id] = true
		return

	var far := npc.global_position.distance_to(home) > 30.0
	if far and not _player_near(npc.global_position, home):
		npc.global_position = home


## The last appearance whose quest has begun and whose skip_unless flag is set.
func _choose_entry(info: Dictionary) -> Dictionary:
	var appears: Array = info.get("appears", [])
	var chosen: Dictionary = {}
	var quest_index := int(Game.state.get("quest_index", 0))

	for item in appears:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = item
		var from_index := Data.quest_index(str(entry.get("from", "")))
		if from_index < 0 or from_index > quest_index:
			continue

		if entry.has("skip_unless"):
			var flag := str(entry.get("skip_unless", ""))
			if not (Game.flag("choice_" + flag) or Game.flag(flag)):
				continue

		chosen = entry

	return chosen


func _player_near(a: Vector3, b: Vector3) -> bool:
	var player := Game.player
	if player == null or not is_instance_valid(player):
		return false
	var p: Vector3 = player.global_position
	return p.distance_to(a) <= 50.0 or p.distance_to(b) <= 50.0


# --- dialogue ----------------------------------------------------------------

func _on_talked(npc: NPC) -> void:
	# Someone with the "!" is waiting to say something specific (a story scene
	# or a village request): whoever set the cue plays it, not a stock line.
	var cued := npc.has_story_cue()
	var requests := get_tree().get_first_node_in_group("village_requests")
	var village := requests != null and bool(requests.call("offers_party", npc.npc_id))
	Events.npc_talked.emit(npc.npc_id)
	if cued or village:
		return

	# A talk quest for this NPC is handled by Story (it plays the outro).
	if Game.story != null and Game.story.has_method("current"):
		var quest: Dictionary = Game.story.call("current")
		if str(quest.get("type", "")) == "talk" and str(quest.get("target", "")) == npc.npc_id:
			return

	var info: Dictionary = Data.npc(npc.npc_id)
	var entry := _choose_entry(info)
	var line = entry.get("line", info.get("line", {}))
	if typeof(line) == TYPE_DICTIONARY and not (line as Dictionary).is_empty() and Game.story != null:
		Game.story.call("play_lines", [line], npc)


# --- helpers -----------------------------------------------------------------

func _place(key: String) -> Vector3:
	if key == "" or Game.world == null:
		return Vector3.ZERO
	if not Game.world.has_method("place_position"):
		return Vector3.ZERO
	return Game.world.call("place_position", key)


func _ground(pos: Vector3) -> Vector3:
	return Vector3(pos.x, Game.height_at(pos.x, pos.z), pos.z)


func _offset(value) -> Vector3:
	if typeof(value) == TYPE_ARRAY:
		var arr: Array = value
		if arr.size() >= 2:
			return Vector3(float(arr[0]), 0.0, float(arr[1]))
	return Vector3.ZERO

class_name Story
extends Node
## Quest runtime. Walks Data.quests in order, spawning content and listening to
## the global event bus for progress. Main calls start() once the world is up.

const ENEMY_PATH := "res://scripts/enemy/enemy.gd"
const DEVOURABLE_PATH := "res://scripts/core/devourable.gd"
const CARD_TIME := 3.2

# --- scene staging (see _stage) ------------------------------------------------
## A conversation with someone standing in the world starts once Ethan is this
## close to them (flat metres), or when he talks to them (F) from further off.
const TALK_RANGE := 6.0
## A scene with a creature in it (the boss) starts once it is this close.
const SIGHT_RANGE := 20.0
## Scenes of at most this many lines with nobody in the world in them
## (narration, the inner voice, distant shouts) play as subtitles, without
## stopping the game.
const AMBIENT_MAX_LINES := 4
## No blocking scene starts while a hostile is fighting within this range.
const CALM_RADIUS := 18.0
## ...and none starts with a hostile, even an idle one, this close.
const NEAR_HOSTILE := 10.0
## Seconds a scene waits on a hostile that only idles near by.
const IDLE_PATIENCE := 4.0
## Speakers that are never "in the world" (they are heard, not met).
const VOICES := ["Narrator", "Ethan", "Ethan (thought)"]

var _queue: Array[Dictionary] = []
var _active: Dictionary = {}
var _playing := false
var _spawned: Array[Node] = []
var _active_quest_id := ""
var _completing_id := ""
var _started := false
## The scene waiting for its moment (see _stage): {lines, quest, part, anchor,
## anchor_id, blocking, on_done}. Empty when nothing waits.
var _staged: Dictionary = {}
## The anchor of the scene on screen right now, for the camera.
var _live_anchor: Node3D = null
## Dead bosses stay where they fell (their body is part of the next scenes).
var _remains: Array[Node] = []
var _idle_blocked := 0.0


func _ready() -> void:
	Game.story = self
	Events.devoured.connect(_on_devoured)
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.npc_talked.connect(_on_npc_talked)
	Events.building_built.connect(_on_building_built)
	Events.dialogue_finished.connect(_on_dialogue_finished)
	Events.choice_made.connect(_on_choice_made)
	Events.dialogue_line_shown.connect(_on_line_shown)


## new_game: play the first quest's card and intro. Otherwise resume a save
## mid-quest without replaying its intro.
var _ready_id := ""


func start(new_game := false) -> void:
	_started = true
	_completing_id = ""
	_begin(current(), not new_game)


func current() -> Dictionary:
	var index := int(Game.state.get("quest_index", 0))
	if index < 0 or index >= Data.quests.size():
		return {}
	var quest: Dictionary = Data.quests[index]
	return quest


func is_complete() -> bool:
	return current().is_empty()


# --- dialogue ---------------------------------------------------------------

func play_lines(lines: Array, source: Node = null, on_done: Callable = Callable()) -> void:
	var resolved := Data.resolve_lines(lines)
	if resolved.is_empty():
		if on_done.is_valid():
			on_done.call_deferred()
		return

	var src: Node = source if source != null else self
	_queue.append({"lines": resolved, "source": src, "on_done": on_done})
	_pump()


func _pump() -> void:
	if _playing or _queue.is_empty():
		return
	var next: Dictionary = _queue.pop_front()
	_active = next
	_playing = true
	Events.dialogue_requested.emit(_active.get("lines", []), _active.get("source", self))


func _on_dialogue_finished(source: Node) -> void:
	if not _playing:
		return
	if source != _active.get("source", null):
		return

	_playing = false
	var done: Callable = _active.get("on_done", Callable())
	_active = {}
	if done.is_valid():
		done.call()
	_pump()


func _on_choice_made(_id: String) -> void:
	# Choices are written into Game.state.flags by DialogueUI; following quests
	# read them through skip_if. Nothing else to do here.
	pass


# --- scene staging ----------------------------------------------------------
# Every intro and outro goes through _stage. Who is in a scene decides how and
# when it plays, so nobody talks to Ethan from across the map:
#  - lines on a backdrop (the Prologue's flood): a cutscene, at once.
#  - someone standing in the world speaks (Mira, the boss): the scene waits
#    until Ethan is near them (TALK_RANGE, SIGHT_RANGE for creatures) or talks
#    to them (F), and the moment is calm (no fight nearby, on the ground).
#    Meanwhile an NPC shows a "!", turns to him and calls out, the marker and
#    objective point at them, and the camera frames them once it starts.
#  - nobody in the world (narration, the inner voice, shouts from afar): a
#    short scene plays as subtitles while play goes on; a long one, or one
#    with a choice, waits for a calm moment.
# Quests can override: intro_scene / outro_scene = "cutscene" | "ambient" |
# "talk", and intro_with / outro_with = an NPC id, or "none".

func _stage(lines: Array, quest: Dictionary, part: String, on_done: Callable) -> void:
	_unstage()
	var resolved := Data.resolve_lines(lines)
	if resolved.is_empty():
		on_done.call_deferred()
		return

	var anchor: Node3D = null
	var with_id := str(quest.get(part + "_with", ""))
	if with_id != "none":
		anchor = _find_npc(with_id) if with_id != "" else _scene_anchor(resolved)
	var mode := str(quest.get(part + "_scene", ""))
	if mode == "":
		mode = _scene_mode(resolved, anchor)

	match mode:
		"cutscene":
			play_lines(lines, null, on_done)
		"ambient":
			Events.subtitles_requested.emit(resolved)
			on_done.call_deferred()
		_:
			_staged = {"lines": lines, "quest": quest, "part": part, "on_done": on_done,
				"anchor": anchor, "anchor_id": (anchor as NPC).npc_id if anchor is NPC else ""}
			if anchor is NPC:
				var npc := anchor as NPC
				npc.set_story_cue(true)
				var waiting := quest.duplicate()
				waiting["type"] = "talk"
				waiting["target"] = npc.npc_id
				waiting["objective"] = "Talk to %s" % npc.display_name
				Events.objective_changed.emit(waiting)
			_tick_staged()  # already beside them and calm: play now


func _scene_mode(resolved: Array, anchor: Node3D) -> String:
	var choice := false
	for line in resolved:
		var l := line as Dictionary
		if str(l.get("bg", "")) != "":
			return "cutscene"
		if l.has("choices"):
			choice = true
	if anchor != null:
		return "talk"
	if choice or resolved.size() > AMBIENT_MAX_LINES:
		return "wait"
	return "ambient"


## The first speaker in the scene who is standing in the world: an NPC who is
## present, or a creature (by its name: "Stoneback" is "Stoneback, the
## Dam-King"), alive or fallen. null when the scene is only heard.
func _scene_anchor(resolved: Array) -> Node3D:
	var npc_ids := {}
	var npcs: Dictionary = Data.raw.get("npcs", {})
	for id in npcs:
		npc_ids[str((npcs[id] as Dictionary).get("name", id))] = str(id)
	for line in resolved:
		var speaker := str((line as Dictionary).get("speaker", ""))
		if speaker == "" or VOICES.has(speaker):
			continue
		if npc_ids.has(speaker):
			var npc := _find_npc(str(npc_ids[speaker]))
			if npc != null and npc.is_visible_in_tree():
				return npc
			continue
		var creature := _find_creature(speaker)
		if creature != null:
			return creature
	return null


func _find_creature(speaker: String) -> Enemy:
	var pool: Array = get_tree().get_nodes_in_group("enemies") + _remains
	for node in pool:
		if not (node is Enemy) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var e := node as Enemy
		var name := str(Data.enemy(e.kind).get("name", e.kind))
		if name == speaker or name.begins_with(speaker + ",") or name.begins_with(speaker + " "):
			return e
	return null


func _tick_staged() -> void:
	if _staged.is_empty() or _dialogue_open():
		return
	var anchor = _staged.get("anchor", null)
	if anchor != null and not is_instance_valid(anchor):
		anchor = _scene_anchor(Data.resolve_lines(_staged.get("lines", [])))
		_staged["anchor"] = anchor
	var node := anchor as Node3D
	if node is NPC:
		if not _player_within(node.global_position, TALK_RANGE):
			return
	elif node != null:
		if not _player_within(node.global_position, SIGHT_RANGE):
			return
	if not _calm(node):
		return
	# Narration waits its turn behind subtitles still running; a conversation
	# with someone Ethan just walked up to starts at once (subtitles hold).
	if node == null and _subtitles_busy():
		return
	_play_staged()


func _play_staged() -> void:
	var st := _staged
	_staged = {}
	_idle_blocked = 0.0
	var anchor = st.get("anchor", null)
	var node: Node3D = anchor as Node3D if anchor != null and is_instance_valid(anchor) else null
	if node is NPC:
		(node as NPC).set_story_cue(false)
	_live_anchor = node
	if node != null:
		Events.scene_focus.emit(node)
		if Game.player != null and Game.player.has_method("face_towards"):
			Game.player.call("face_towards", node.global_position)
	var done: Callable = st.get("on_done", Callable())
	play_lines(st.get("lines", []), node if node is NPC else null, _scene_done.bind(done))


func _scene_done(on_done: Callable) -> void:
	_live_anchor = null
	Events.scene_focus.emit(null)
	if on_done.is_valid():
		on_done.call()


func _unstage() -> void:
	var anchor = _staged.get("anchor", null)
	if anchor is NPC and is_instance_valid(anchor):
		(anchor as NPC).set_story_cue(false)
	_staged = {}


## No fight within CALM_RADIUS and no hostile within NEAR_HOSTILE, Ethan on
## the ground and alive. The scene's own
## creature (a boss listening to its intro) does not count.
func _calm(anchor: Node3D) -> bool:
	var p := Game.player
	if p == null or not is_instance_valid(p):
		return true
	if float(Game.state.get("hp", 1.0)) <= 0.0:
		return false
	if p is CharacterBody3D and not (p as CharacterBody3D).is_on_floor():
		return false
	for node in get_tree().get_nodes_in_group("enemies"):
		if not (node is Enemy) or node == anchor or not is_instance_valid(node):
			continue
		var e := node as Enemy
		if e.dormant or e.state == "DEAD":
			continue
		var d := e.global_position.distance_to(p.global_position)
		# Fighting nearby, or a hostile close enough to start one any second.
		# A creature that just idles near by stops waiting after IDLE_PATIENCE.
		if d < CALM_RADIUS and not e.state in ["IDLE", "PATROL", "RETURN"]:
			return false
		if d < NEAR_HOSTILE and _idle_blocked < IDLE_PATIENCE:
			_idle_blocked += get_physics_process_delta_time()
			return false
	return true


func _subtitles_busy() -> bool:
	var sub := get_tree().get_first_node_in_group("subtitles")
	return sub != null and sub.has_method("is_busy") and bool(sub.call("is_busy"))


## Whoever the waiting scene is waiting beside (null if nobody, or none waits).
func staged_anchor() -> Node3D:
	var anchor = _staged.get("anchor", null)
	if anchor != null and is_instance_valid(anchor):
		return anchor as Node3D
	return null


## True while a scene waits for its moment (for tests and the HUD).
func scene_waiting() -> bool:
	return not _staged.is_empty()


## During a scene, the camera turns to whoever is speaking.
func _on_line_shown(line: Dictionary) -> void:
	if _live_anchor == null or not is_instance_valid(_live_anchor):
		return
	var speaker := str(line.get("speaker", ""))
	if speaker == "" or VOICES.has(speaker):
		return
	var npcs: Dictionary = Data.raw.get("npcs", {})
	for id in npcs:
		if str((npcs[id] as Dictionary).get("name", "")) == speaker:
			var npc := _find_npc(str(id))
			if npc != null and npc.is_visible_in_tree() and _player_within(npc.global_position, 15.0):
				Events.scene_focus.emit(npc)
			return
	var creature := _find_creature(speaker)
	if creature != null:
		Events.scene_focus.emit(creature)


# --- quest lifecycle --------------------------------------------------------

## The village plans its own building, but leaves alone what the story is
## about to ask Ethan to build (this quest and every later build quest).
func _village_policy(quest: Dictionary) -> void:
	if Sim.world == null or not Sim.world.flags.has("settlement"):
		return
	var reserved: Array = []
	var from := int(quest.get("index", 0))
	for q in Data.quests:
		if typeof(q) == TYPE_DICTIONARY and int(q.get("index", 0)) >= from \
				and str(q.get("type", "")) == "build":
			var design := Defs.design_id(str(q.get("target", "")))
			if design != "" and not reserved.has(design):
				reserved.append(design)
	# The village thinks for itself in the real game (bare sim tests keep it off).
	Sim.execute(SimCommand.new("village_policy", {"reserved": reserved, "autonomy": true}, 0))


func _begin(quest: Dictionary, resumed := false) -> void:
	if quest.is_empty():
		_finish_game()
		return

	_clear_spawned()
	_unstage()
	_village_policy(quest)
	_active_quest_id = str(quest.get("id", ""))

	if quest.has("skip_if"):
		var skip := str(quest.get("skip_if", ""))
		if Game.flag("choice_" + skip) or Game.flag(skip):
			Game.state.quest_index = int(Game.state.get("quest_index", 0)) + 1
			Game.state.quest_progress = 0
			Game.save()
			_begin(current(), false)
			return

	if str(quest.get("type", "")) == "build":
		if _has_built(str(quest.get("target", ""))):
			_complete(quest)
			return

	if bool(quest.get("card", false)) and not resumed:
		var chapter_index := int(quest.get("chapter", 0))
		if chapter_index >= 0 and chapter_index < Data.chapters.size():
			var chapter: Dictionary = Data.chapters[chapter_index]
			Events.chapter_started.emit(chapter)
		await get_tree().create_timer(CARD_TIME).timeout
		if not _is_current(quest):
			return

	if quest.has("hour") and not resumed:
		_set_hour(float(quest.get("hour", 12.0)))

	Events.quest_started.emit(quest)

	# A save taken while the outro was waiting: the objective is already met.
	var kind := str(quest.get("type", ""))
	if resumed and (kind == "kill" or kind == "devour") \
			and int(Game.state.get("quest_progress", 0)) >= int(quest.get("count", 1)):
		_ready_id = str(quest.get("id", ""))
		_complete(quest)
		return

	# A creature that listens through the intro (the boss) is there from the
	# start; everything else arrives once the intro has played, so nothing
	# attacks while Ethan is still on his way to hear it.
	if bool(quest.get("wake_after_intro", false)):
		_spawn_enemies(quest, false)
	_spawn_pickups(quest)

	if resumed:
		_after_intro(quest)
	else:
		_stage(quest.get("intro", []), quest, "intro", _after_intro.bind(quest))


func _after_intro(quest: Dictionary) -> void:
	if not _is_current(quest):
		return
	_ready_id = str(quest.get("id", ""))  # reach checks start only after the intro
	Events.objective_changed.emit(quest)  # back from "Talk to ..." to the real objective

	# Creatures that stood and listened through the intro start fighting now.
	for node in _spawned:
		if is_instance_valid(node) and node is Enemy:
			(node as Enemy).dormant = false

	if not bool(quest.get("wake_after_intro", false)):
		_spawn_enemies(quest, false)
	_spawn_enemies(quest, true)

	# Kills or pickups made before the intro played (it waited for Ethan to
	# walk over) still count.
	var kind := str(quest.get("type", ""))
	if (kind == "kill" or kind == "devour") \
			and int(Game.state.get("quest_progress", 0)) >= int(quest.get("count", 1)):
		_complete(quest)
		return

	if str(quest.get("type", "")) == "reach" and quest.has("at"):
		var radius := float(quest.get("radius", 10.0))
		if radius >= 999.0:
			_complete(quest)


func _complete(quest: Dictionary, skip_outro := false) -> void:
	if not _is_current(quest):
		return
	var quest_id := str(quest.get("id", ""))
	if _completing_id == quest_id:
		return
	_completing_id = quest_id

	Events.quest_completed.emit(quest)
	Events.sfx.emit("quest", Vector3.INF)
	# Every quest Ethan finishes for the camp earns the village's trust
	# (a quest can set its own "trust"; nothing before the camp exists).
	Game.earn_trust(float(quest.get("trust", 6.0)), "You helped the camp: %s" % str(quest.get("title", "")).to_lower())

	# Dialogue-wrapped quests (notably the Den choice) must finish before the
	# next quest's skip_if is evaluated, so the choice flag is already set.
	# The outro waits for its moment like any scene: someone standing in the
	# world speaks it only once Ethan walks up to them.
	var outro: Array = quest.get("outro", [])
	if skip_outro or Data.resolve_lines(outro).is_empty():
		_finish_complete(quest)
	else:
		_stage(outro, quest, "outro", _finish_complete.bind(quest))


func _finish_complete(quest: Dictionary) -> void:
	if not _is_current(quest):
		_completing_id = ""
		return

	_apply_rewards(quest)

	Game.state.quest_index = int(Game.state.get("quest_index", 0)) + 1
	Game.state.quest_progress = 0
	Game.save()
	_completing_id = ""

	var next_quest := current()
	if next_quest.is_empty():
		Events.quest_started.emit({})
		Game.set_flag("game_complete")
		Game.save()
	else:
		_begin(next_quest, false)


func _apply_rewards(quest: Dictionary) -> void:
	if not quest.has("reward"):
		return
	var reward = quest.get("reward", {})
	if typeof(reward) != TYPE_DICTIONARY:
		return
	var r: Dictionary = reward

	for skill_id in r.get("skills", []):
		var sid := str(skill_id)
		Game.unlock_skill(sid)
		var skill: Dictionary = Data.skill(sid)
		var skill_name := str(skill.get("name", sid))
		Events.toast.emit("New skill: " + skill_name)

	var form_id := str(r.get("form", ""))
	if form_id != "":
		Game.unlock_form(form_id)
		var form: Dictionary = Data.form(form_id)
		var form_name := str(form.get("name", form_id))
		Events.toast.emit("New form: " + form_name)

	var resources = r.get("resources", {})
	if typeof(resources) == TYPE_DICTIONARY and not resources.is_empty():
		Game.add_resources(resources)

	var items = r.get("items", {})
	if typeof(items) == TYPE_DICTIONARY and not items.is_empty():
		Game.grant_items(items)
		Events.toast.emit("Supplies added to the camp stores")

	var flag_name := str(r.get("flag", ""))
	if flag_name != "":
		Game.set_flag(flag_name)

	var hp_max := float(r.get("hp_max", 0.0))
	if hp_max > 0.0:
		Game.state.hp_max = float(Game.state.get("hp_max", 100.0)) + hp_max
		Game.state.hp = float(Game.state.hp_max)

	var mana_max := float(r.get("mana_max", 0.0))
	if mana_max > 0.0:
		Game.state.mana_max = float(Game.state.get("mana_max", 60.0)) + mana_max
		Game.state.mana = float(Game.state.mana_max)


func _set_hour(hour: float) -> void:
	Game.state.time = hour
	if Sim.world != null:
		Sim.world.clock.set_hour(hour)


func _finish_game() -> void:
	Events.quest_started.emit({})
	Game.set_flag("game_complete")
	Game.save()


func _is_current(quest: Dictionary) -> bool:
	var cur := current()
	if cur.is_empty():
		return false
	return str(cur.get("id", "")) == str(quest.get("id", ""))


func debug_jump(quest_id: String) -> void:
	var index := Data.quest_index(quest_id)
	if index < 0:
		return
	_started = true
	_completing_id = ""
	Game.state.quest_index = index
	Game.state.quest_progress = 0
	_begin(current(), false)


# --- spawning ---------------------------------------------------------------

func _spawn_enemies(quest: Dictionary, bosses: bool) -> void:
	var spawns = quest.get("spawns", [])
	if typeof(spawns) != TYPE_ARRAY:
		return

	for entry in spawns:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var spawn: Dictionary = entry
		if bool(spawn.get("boss", false)) != bosses:
			continue

		var kind := str(spawn.get("enemy", ""))
		if kind == "":
			continue

		var count := maxi(1, int(spawn.get("count", 1)))
		var spread := float(spawn.get("spread", 0.0))
		var offset := _offset(spawn.get("offset", []))
		var at_key := str(spawn.get("at", ""))
		var base := _place(at_key)

		for i in count:
			var t := 0.0
			if count > 1:
				t = float(i) / float(count - 1)
			var scatter := Vector3.ZERO
			if spread > 0.0:
				scatter = Vector3(
					randf_range(-spread, spread),
					0.0,
					randf_range(-spread, spread)
				)
			# Spread the pack out around the offset so they do not stack.
			var ring := Vector3(cos(t * TAU), 0.0, sin(t * TAU)) * spread * 0.35
			var home := _ground(base + offset + scatter + ring)
			var enemy := _spawn_enemy(kind, home, bool(spawn.get("boss", false)))
			if enemy is Enemy and bool(quest.get("wake_after_intro", false)) and not bosses:
				(enemy as Enemy).dormant = true


func _spawn_enemy(kind: String, home: Vector3, boss: bool) -> Node:
	var script_path := str(Data.enemy(kind).get("script", ENEMY_PATH))
	if not ResourceLoader.exists(script_path):
		script_path = ENEMY_PATH
	var enemy: Node = load(script_path).new()
	_configure_enemy(enemy, kind)
	if boss and "is_boss" in enemy:
		enemy.set("is_boss", true)
	if "home" in enemy:
		enemy.set("home", home)

	var host := get_parent()
	if host == null:
		host = self
	host.add_child(enemy)
	if enemy is Node3D:
		(enemy as Node3D).global_position = home + Vector3(0.0, 0.5, 0.0)
	_spawned.append(enemy)
	return enemy


func _configure_enemy(enemy: Node, kind: String) -> void:
	if enemy.has_method("configure"):
		enemy.call("configure", kind)
		return

	var info: Dictionary = Data.enemy(kind)
	if info.is_empty():
		return
	if "kind" in enemy:
		enemy.set("kind", kind)
	if info.has("name") and "display_name" in enemy:
		enemy.set("display_name", str(info["name"]))
	if info.has("model") and "model_path" in enemy:
		enemy.set("model_path", str(info["model"]))
	if info.has("height") and "model_height" in enemy:
		enemy.set("model_height", float(info["height"]))
	if info.has("tint") and "tint" in enemy:
		enemy.set("tint", info["tint"])
	if info.has("hp") and "max_hp" in enemy:
		enemy.set("max_hp", float(info["hp"]))
	if info.has("damage") and "damage" in enemy:
		enemy.set("damage", float(info["damage"]))
	if info.has("speed") and "speed" in enemy:
		enemy.set("speed", float(info["speed"]))
	if info.has("weakness") and "weakness" in enemy:
		enemy.set("weakness", str(info["weakness"]))
	if info.has("resist") and "resist" in enemy:
		enemy.set("resist", str(info["resist"]))
	if info.has("drops") and "drops" in enemy:
		enemy.set("drops", str(info["drops"]))


func _spawn_pickups(quest: Dictionary) -> void:
	var pickups = quest.get("pickups", [])
	if typeof(pickups) != TYPE_ARRAY:
		return

	var index := 0
	for entry in pickups:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var pickup: Dictionary = entry
		var kind := str(pickup.get("kind", ""))
		# A fallback for remains the fight already dropped (lost on a reload).
		if bool(quest.get("pickups_if_missing", false)) and _nearest_devourable(kind) != null:
			continue
		var info: Dictionary = Data.collectible(kind)
		var spots = pickup.get("spots", [])
		if typeof(spots) != TYPE_ARRAY:
			continue

		for spot in spots:
			var id := "%s_%d" % [str(quest.get("id", "quest")), index]
			index += 1
			if Game.state.get("eaten_ids", []).has(id):
				continue

			var pos := _ground(_spot(spot))
			var d: Node = load(DEVOURABLE_PATH).new()
			d.set("kind", kind)
			d.set("display_name", str(info.get("name", kind)))
			d.set("look", str(info.get("look", "herb")))
			d.set("color", Color.from_string(str(info.get("color", "#9fffe0")), Color.WHITE))
			d.set("id", id)
			d.set("heal", float(info.get("heal", 0.0)))
			d.set("mana", float(info.get("mana", 8.0)))
			if info.has("resources") and "resources" in d:
				d.set("resources", info["resources"])
			d.add_to_group("devourables")

			var host := get_parent()
			if host == null:
				host = self
			host.add_child(d)
			if d is Node3D:
				(d as Node3D).global_position = pos
			_spawned.append(d)


func _clear_spawned() -> void:
	for node in _spawned:
		if not is_instance_valid(node):
			continue
		# A fallen boss stays where it fell: the next scenes happen over it.
		if node is Enemy and (node as Enemy).is_boss and (node as Enemy).state == "DEAD":
			_remains.append(node)
			continue
		node.queue_free()
	_spawned.clear()


# --- events -----------------------------------------------------------------

func _on_devoured(kind: String, _at: Vector3) -> void:
	if not _started:
		return
	var quest := current()
	if quest.is_empty():
		return
	if str(quest.get("type", "")) != "devour":
		return
	if str(quest.get("target", "")) != kind:
		return
	_add_progress(quest)


func _on_enemy_killed(kind: String, _at: Vector3) -> void:
	if not _started:
		return
	var quest := current()
	if quest.is_empty():
		return
	if str(quest.get("type", "")) != "kill":
		return
	if str(quest.get("target", "")) != kind:
		return
	_add_progress(quest)


func _add_progress(quest: Dictionary) -> void:
	var progress := int(Game.state.get("quest_progress", 0)) + 1
	Game.state.quest_progress = progress
	Events.quest_progress.emit(quest, progress)
	# Before the intro has played, progress is kept; _after_intro completes it.
	if progress >= int(quest.get("count", 1)) and _ready_id == str(quest.get("id", "")):
		_complete(quest)


func _on_npc_talked(npc_id: String) -> void:
	if not _started:
		return
	# Talking to the person a scene is waiting for starts it right away.
	if not _staged.is_empty() and str(_staged.get("anchor_id", "")) == npc_id:
		if not _dialogue_open():
			_play_staged()
		return
	var quest := current()
	if quest.is_empty():
		return
	if str(quest.get("type", "")) != "talk":
		return
	if str(quest.get("target", "")) != npc_id:
		return

	var npc := _find_npc(npc_id)
	play_lines(quest.get("outro", []), npc, _complete.bind(quest, true))


func _on_building_built(building_id: String) -> void:
	if not _started:
		return
	var quest := current()
	if quest.is_empty():
		return
	if str(quest.get("type", "")) != "build":
		return
	if Defs.design_id(str(quest.get("target", ""))) != Defs.design_id(building_id):
		return
	_complete(quest)


## True when the design (or an alias) already sits in state.built.
func _has_built(design: String) -> bool:
	var wanted := Defs.design_id(design)
	for id in Game.state.get("built", []):
		if Defs.design_id(String(id)) == wanted:
			return true
	return false


# --- reach checks -----------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not _started:
		return
	if not _staged.is_empty():
		_tick_staged()
	var quest := current()
	if quest.is_empty():
		return
	if str(quest.get("type", "")) != "reach":
		return
	if not quest.has("at"):
		return
	if _dialogue_open() or _ready_id != str(quest.get("id", "")):
		return
	if Game.player == null or not is_instance_valid(Game.player):
		return

	var at := _place(str(quest.get("at", "")))
	var player_pos := Game.player.global_position
	var dx := player_pos.x - at.x
	var dz := player_pos.z - at.z
	var radius := float(quest.get("radius", 10.0))
	if Vector2(dx, dz).length() < radius:
		_complete(quest)


func _dialogue_open() -> bool:
	var ui := get_tree().get_first_node_in_group("dialogue_ui")
	if ui != null and ui.has_method("is_open"):
		return bool(ui.call("is_open"))
	return false


func _player_within(at: Vector3, radius: float) -> bool:
	if Game.player == null or not is_instance_valid(Game.player):
		return true
	var p := Game.player.global_position
	return Vector2(p.x - at.x, p.z - at.z).length() <= radius


## True while a finished quest's closing scene waits for its moment.
func outro_pending() -> bool:
	return not _staged.is_empty() and str(_staged.get("part", "")) == "outro"


# --- marker -----------------------------------------------------------------

func marker() -> Vector3:
	var quest := current()
	if quest.is_empty():
		return Vector3.INF
	# A scene waits for Ethan beside someone: point at them.
	var anchor := staged_anchor()
	if anchor != null:
		return anchor.global_position

	match str(quest.get("type", "")):
		"talk":
			var npc := _find_npc(str(quest.get("target", "")))
			if npc is Node3D:
				return (npc as Node3D).global_position
			return Vector3.INF

		"reach":
			if quest.has("at"):
				return _place(str(quest.get("at", "")))
			return Vector3.INF

		"kill":
			if quest.has("at"):
				return _place(str(quest.get("at", "")))
			var enemy := _nearest_enemy(str(quest.get("target", "")))
			if enemy != null:
				return enemy.global_position
			return Vector3.INF

		"devour":
			var pick := _nearest_devourable(str(quest.get("target", "")))
			if pick != null:
				return pick.global_position
			return Vector3.INF

		"build":
			return Game.design_position(str(quest.get("target", "")))

	return Vector3.INF


func _find_npc(npc_id: String) -> NPC:
	for node in get_tree().get_nodes_in_group("npcs"):
		if node is NPC and (node as NPC).npc_id == npc_id:
			return node as NPC

	var parent := get_parent()
	if parent != null:
		for node in parent.get_children():
			if node is NPC and (node as NPC).npc_id == npc_id:
				return node as NPC
	return null


func _nearest_enemy(kind: String) -> Enemy:
	var best: Enemy = null
	var best_dist := INF
	var origin := _origin()

	for node in _spawned:
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if not (node is Enemy):
			continue
		var enemy := node as Enemy
		if enemy.kind != kind:
			continue
		if enemy.state == "DEAD":
			continue
		var dist := origin.distance_squared_to(enemy.global_position)
		if dist < best_dist:
			best_dist = dist
			best = enemy
	return best


func _nearest_devourable(kind: String) -> Devourable:
	var best: Devourable = null
	var best_dist := INF
	var origin := _origin()

	for node in _devourables():
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var d := node as Devourable
		if d.kind != kind:
			continue
		if bool(d.get("_eaten")):
			continue
		if d.id != "" and Game.state.get("eaten_ids", []).has(d.id):
			continue
		var dist := origin.distance_squared_to(d.global_position)
		if dist < best_dist:
			best_dist = dist
			best = d
	return best


func _devourables() -> Array[Devourable]:
	var out: Array[Devourable] = []
	for node in get_tree().get_nodes_in_group("devourables"):
		if node is Devourable and not out.has(node):
			out.append(node as Devourable)

	var parent := get_parent()
	if parent != null:
		for node in parent.get_children():
			if node is Devourable and not out.has(node):
				out.append(node as Devourable)
	return out


func _origin() -> Vector3:
	if Game.player != null and is_instance_valid(Game.player):
		return Game.player.global_position
	return Vector3.ZERO


# --- helpers ----------------------------------------------------------------

func _place(key: String) -> Vector3:
	if key == "" or Game.world == null:
		return Vector3.ZERO
	if not Game.world.has_method("place_position"):
		return Vector3.ZERO
	return Game.world.call("place_position", key)


func _ground(pos: Vector3) -> Vector3:
	var y := 0.0
	if Game.world != null and Game.world.has_method("height_at"):
		y = float(Game.world.call("height_at", pos.x, pos.z))
	return Vector3(pos.x, y, pos.z)


func _offset(value) -> Vector3:
	if typeof(value) == TYPE_ARRAY:
		var arr: Array = value
		if arr.size() >= 2:
			return Vector3(float(arr[0]), 0.0, float(arr[1]))
	return Vector3.ZERO


func _spot(value) -> Vector3:
	if typeof(value) == TYPE_ARRAY:
		var arr: Array = value
		if arr.size() >= 2:
			return Vector3(float(arr[0]), 0.0, float(arr[1]))
	return Vector3.ZERO

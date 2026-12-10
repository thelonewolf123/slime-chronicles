class_name VillageMood
extends Node
## Presentation for the village's feelings about Ethan (docs/NPC_AI.md §5.5):
## tells the player what the sim's CrimeSystem / DangerSystem decided (toasts),
## puts up grave markers, lets Ethan confess to Mira, and keeps the sim told
## where Ethan is (for Nina tagging along and funerals). Never writes the world
## except through commands.

const STATE_TEXT := {
	"calm": "",
	"uneasy": "Nobody asks you for favours or goes out with you.",
	"suspicious": "They refuse your ideas and watch you; good deeds count half.",
	"hostile": "The bold ones will fight you in camp. Keep away or make amends.",
	"exiled": "You are not welcome. Store food for the village to buy a hearing.",
}
const POS_EVERY := 2.0

var _pos_clock := 0.0
var _graves: Dictionary = {}      ## victim id -> Node3D
var _grave_clock := 0.0
var _talking := false


func _ready() -> void:
	add_to_group("village_mood")
	Sim.sim_event.connect(_on_sim_event)
	Events.npc_talked.connect(_on_npc_talked)
	Events.choice_made.connect(_on_choice_made)


func _physics_process(delta: float) -> void:
	if Sim.world == null or not Sim.world.flags.has("settlement"):
		return
	_pos_clock -= delta
	var p := Game.player
	if _pos_clock <= 0.0 and p != null and is_instance_valid(p):
		_pos_clock = POS_EVERY
		Sim.execute(SimCommand.new("ethan_pos", {"pos": Items.arr(p.global_position)}, -1))
	_grave_clock -= delta
	if _grave_clock <= 0.0:
		_grave_clock = 1.0
		_sync_graves()


func _name(id: int) -> String:
	if Sim.world == null:
		return "someone"
	return str((Sim.world.store("citizens").get(id, {}) as Dictionary).get("name", "someone"))


func _on_sim_event(event: Dictionary) -> void:
	match str(event.get("type", "")):
		"village_state":
			var to := str(event.get("to", "calm"))
			var from := str(event.get("from", "calm"))
			if CrimeSystem.STATES.find(to) > CrimeSystem.STATES.find(from):
				Events.toast.emit("The village grows %s. %s" % [to, STATE_TEXT.get(to, "")])
			else:
				Events.toast.emit("The village is calmer now." if to == "calm" else "The village is only %s now." % to)
		"citizen_died":
			if bool(event.get("witnessed", false)) or int(event.get("by", 0)) == -1:
				Events.toast.emit("%s is dead." % _name(int(event.get("id", 0))))
		"crime_reported":
			Events.toast.emit("%s told the village what you did to %s." % [_name(int(event.get("by", 0))), _name(int(event.get("victim", 0)))])
		"search_started":
			Events.toast.emit("The village is searching for %s." % _name(int(event.get("victim", 0))))
		"body_found":
			Events.toast.emit("%s found %s's body." % [_name(int(event.get("by", 0))), _name(int(event.get("victim", 0)))])
		"funeral_planned":
			Events.toast.emit("They will bury %s at 18:00." % _name(int(event.get("victim", 0))))
		"funeral_started":
			Events.toast.emit("The funeral for %s has begun at the graves." % _name(int(event.get("victim", 0))))
		"funeral_attended":
			Events.toast.emit("The village saw you came to mourn.")
		"citizen_down":
			Events.toast.emit("%s is knocked out." % _name(int(event.get("id", 0))))
		"citizen_treated":
			Events.toast.emit("%s tended %s's wounds." % [_name(int(event.get("by", 0))), _name(int(event.get("id", 0)))])
		"npc_saved":
			Events.toast.emit("%s won't forget you saved them." % _name(int(event.get("id", 0))))
		"village_confessed":
			Events.toast.emit("You told them the truth. They won't forget it, but they believe you.")
		"village_atoned":
			Events.toast.emit("The village will hear you out again.")


# --- confession -------------------------------------------------------------------

func _unconfessed() -> bool:
	if Sim.world == null:
		return false
	for c in CrimeSystem.village(Sim.world).get("crimes", []):
		if not bool(c.get("confessed", false)) and (bool(c.get("reported", false)) or bool(c.get("evidence", false))
				or CrimeSystem.state_at_least(Sim.world, "uneasy")):
			return true
	return false


func _on_npc_talked(npc_id: String) -> void:
	if npc_id != "mira" or Sim.world == null or not CrimeSystem.state_at_least(Sim.world, "uneasy"):
		return
	_mira_talk.call_deferred()   # after the story has had its say


func _mira_talk() -> void:
	var main := get_tree().current_scene
	var dialogue: Variant = main.get("dialogue") if main != null else null
	if dialogue != null and is_instance_valid(dialogue) and bool(dialogue.call("is_open")):
		return
	var story = Game.story
	if story == null or not is_instance_valid(story) or not story.has_method("play_lines"):
		return
	var npc: Node = null
	for n in get_tree().get_nodes_in_group("npcs"):
		if str(n.get("npc_id")) == "mira":
			npc = n
	var lines: Array = []
	var state := CrimeSystem.state(Sim.world)
	if state == "exiled":
		lines.append({"s": "Mira", "t": "You've no place here any more. If you want us to listen, fill our stores with food. Then we'll talk."})
	elif _unconfessed():
		lines.append({"s": "Mira", "t": "People are frightened of you. Is there something you want to tell me?", "choices": [
			{"id": "mood_confess", "text": "It was me. I did it."},
			{"id": "mood_deny", "text": "I don't know what you mean."}]})
	else:
		lines.append({"s": "Mira", "t": "Give them time. Work hard, help where you can. They'll come round."})
	_talking = true
	story.call("play_lines", lines, npc)


func _on_choice_made(id: String) -> void:
	if not id.begins_with("mood_") or not _talking:
		return
	_talking = false
	var flags = Game.state.get("flags", {})
	if typeof(flags) == TYPE_DICTIONARY:
		(flags as Dictionary).erase("choice_" + id)
	if id == "mood_confess":
		Sim.execute(SimCommand.new("village_confess", {}, -1))
		Game.story.call("play_lines", [{"s": "Mira", "t": "…Thank you for telling me. It doesn't undo it. But it's a start."}], null)
	else:
		Game.story.call("play_lines", [{"s": "Mira", "t": "Hm. I hope that's the truth."}], null)


# --- graves -----------------------------------------------------------------------

func _sync_graves() -> void:
	var graves: Array = CrimeSystem.village(Sim.world).get("graves", [])
	for g in graves:
		var victim := int(g.get("victim", 0))
		if _graves.has(victim) and is_instance_valid(_graves[victim]):
			continue
		_graves[victim] = _make_grave(Items.vec(g.get("pos", [])), str(g.get("name", "")))


func _make_grave(at: Vector3, who: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Grave"
	root.add_to_group("graves")
	var mound := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.7
	m.height = 0.5
	mound.mesh = m
	mound.scale = Vector3(1.0, 1.0, 1.7)
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color("#5a4632")
	soil.roughness = 1.0
	mound.material_override = soil
	root.add_child(mound)
	var stone := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.6, 0.8, 0.14)
	stone.mesh = b
	stone.position = Vector3(0.0, 0.45, -1.15)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color("#8d8a82")
	grey.roughness = 0.95
	stone.material_override = grey
	root.add_child(stone)
	var label := Label3D.new()
	label.text = who
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 36
	label.pixel_size = 0.004
	label.outline_size = 8
	label.position = Vector3(0.0, 1.2, -1.15)
	root.add_child(label)
	get_tree().current_scene.add_child(root)
	root.global_position = Vector3(at.x, Game.height_at(at.x, at.z), at.z)
	return root

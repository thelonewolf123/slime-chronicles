class_name CitizenBody
extends Node3D
## Presentation for one M2 citizen. Reads the citizen's plain-data record and
## drives a CreatureModel, a proximity name tag and a "Talk" Interactable.
## Presentation only: this node never writes to Sim.world.

const HEIGHTS := {
	"human": 1.75,
	"tollen": 1.35,
	"wed": 1.85,
	"marrowkin": 1.0,
}
const TUNIC_COLORS: Array[String] = [
	"#9a6a42", "#a8452f", "#6b5340", "#5f8a3a", "#4f6e8a", "#c9a25a",
]
const HAIR_COLORS: Array[String] = [
	"#5a3a24", "#2e2a2a", "#c9a25a", "#8a5a3a", "#d8d0bc",
]
const WALK_SPEED := 4.0
const SNAP_DIST := 8.0
const LABEL_RADIUS := 12.0
const LABEL_FADE_SPEED := 6.0
const LABEL_COLOR := Color("#ffd58a")

var citizen_id: int = 0
var lod: int = -1

var _model: CreatureModel = null
var _label: Label3D = null
var _interactable: Interactable = null
var _anim: String = ""
var _height: float = 1.75
var _held: Node3D = null
var _tool: Node3D = null
var _held_def: String = ""
var _tool_def: String = ""
var _scenes: Dictionary = {}       ## asset path -> PackedScene (or null)
var _brain: VillagerBrain = null
var _dead := false


func setup(p_citizen_id: int, record: Dictionary) -> void:
	citizen_id = p_citizen_id
	var people := str(record.get("people", "human"))
	var definition: Dictionary = Defs.peoples.get(people, {})
	var asset_id := str(definition.get("model", ""))
	var asset: Dictionary = Defs.assets.get(asset_id, {})
	var path := str(asset.get("path", ""))
	var height := float(HEIGHTS.get(people, 1.75))
	var key := str(record.get("key", str(citizen_id)))
	_height = height

	_model = CreatureModel.new()
	_model.name = "Model"
	add_child(_model)
	# Citizens are realistic Sculta models: physically shaded, no cel bands or ink outline.
	_model.setup(path, height, _tint(key), false)
	_model.play("Idle")
	_anim = "Idle"

	_label = Label3D.new()
	_label.name = "NameTag"
	_label.text = str(record.get("name", key))
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 48
	_label.pixel_size = 0.004
	_label.outline_size = 10
	_label.no_depth_test = false
	_label.position = Vector3(0.0, height + 0.2, 0.0)
	_label.modulate = Color(LABEL_COLOR.r, LABEL_COLOR.g, LABEL_COLOR.b, 0.0)
	_label.visible = false
	add_child(_label)

	_interactable = Interactable.new()
	_interactable.name = "Interactable"
	_interactable.position = Vector3(0.0, 1.0, 0.0)
	_interactable.prompt_text = "Talk"
	_interactable.radius = 2.4
	add_child(_interactable)
	_interactable.interacted.connect(_on_interacted)

	var pos := Items.vec(record.get("pos", []))
	global_position = Vector3(pos.x, Game.height_at(pos.x, pos.z), pos.z)

	_brain = VillagerBrain.new(self, key)
	add_child(_brain)


func update_from(record: Dictionary, delta: float, p_lod: int) -> void:
	lod = p_lod
	if p_lod == 2:
		visible = false
		if _label != null:
			_label.visible = false
		if _interactable != null:
			_interactable.enabled = false
		return

	visible = true
	if str(record.get("status", "")) == "dead":
		_lie_dead(record)
		return
	if _brain != null and _brain.overriding:
		# Fighting, fleeing or lying hurt: the brain moves the body.
		if _model != null:
			_model.set_paused(false)
		if _interactable != null:
			_interactable.enabled = _brain.mode == "" or _brain.mode == "wary"
		_update_label(delta)
		return
	_update_hands(record)
	var spot := Items.vec(record.get("pos", []))
	spot.y = Game.height_at(spot.x, spot.z)
	# Chase a point just ahead along the path so the walk is continuous (the
	# sim itself moves in one-second steps).
	var target := NPC.sim_chase_point(record, spot)
	var here := global_position
	var flat := Vector2(target.x - here.x, target.z - here.z)
	var dist := flat.length()

	var step := 0.0
	var dir := Vector3.ZERO
	if Vector2(spot.x - here.x, spot.z - here.z).length() > SNAP_DIST:
		global_position = spot
	elif dist > 0.02:
		step = minf(clampf(dist * 1.3, 0.7, WALK_SPEED) * delta, dist)
		dir = Vector3(flat.x, 0.0, flat.y).normalized()
		global_position = Vector3(here.x + dir.x * step, target.y, here.z + dir.z * step)
	else:
		global_position.y = target.y

	var moving := delta > 0.0 and step / delta > 0.05
	if dir.length_squared() > 0.0001:
		_face(dir, delta)

	var anim := _animation(record, moving)
	if anim != _anim and _model != null:
		_model.play(anim)
		_anim = anim

	if p_lod == 0:
		if _model != null:
			_model.set_paused(false)
		if _interactable != null:
			_interactable.enabled = true
		_update_label(delta)
	else:
		if _model != null:
			_model.set_paused(true)
		if _interactable != null:
			_interactable.enabled = false
		if _label != null:
			_label.visible = false


func _lie_dead(record: Dictionary) -> void:
	if not _dead:
		_dead = true
		add_to_group("villager_bodies")
		remove_from_group("villagers")
		if _brain != null:
			_brain.queue_free()
			_brain = null
		if _model != null:
			_model.set_paused(false)
			_model.play_once("Death", "Death") if _model.has_anim("Death") else _model.play("Idle")
		if _interactable != null:
			_interactable.prompt_text = "Mourn"
		if _label != null:
			_label.text = "%s (dead)" % str(record.get("name", ""))
	var spot := Items.vec(record.get("pos", []))
	global_position = Vector3(spot.x, Game.height_at(spot.x, spot.z), spot.z)
	if _interactable != null:
		_interactable.enabled = true


# --- brain host (VillagerBrain) ---------------------------------------------------

func brain() -> VillagerBrain:
	return _brain


func brain_model() -> Node3D:
	return _model


func brain_alive() -> bool:
	return _brain != null and _brain.alive()


func take_hit(amount: float, element: String, from: Variant) -> void:
	if _brain != null:
		_brain.take_hit(amount, element, from)


func brain_hunted(beast: Node3D) -> void:
	if _brain != null:
		_brain.hunted(beast)


func brain_saved(beast: Node3D) -> void:
	if _brain != null:
		_brain.saved_from(beast)


func brain_beast_gone(beast: Node3D) -> void:
	if _brain != null:
		_brain.beast_gone(beast)


func brain_walk(point: Vector3, speed: float, delta: float) -> void:
	var here := global_position
	var flat := Vector3(point.x - here.x, 0.0, point.z - here.z)
	var d := flat.length()
	if d < 0.05:
		brain_stop()
		return
	var step := minf(speed * delta, d)
	var dir := flat / d
	var next := here + dir * step
	next.y = Game.height_at(next.x, next.z)
	global_position = next
	_face(dir, delta)
	brain_anim("Run" if speed > 2.4 else "Walk")


func brain_stop() -> void:
	pass


func brain_face(dir: Vector3, delta: float) -> void:
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		_face(dir.normalized(), delta)


func brain_anim(anim: String) -> void:
	if _model == null:
		return
	if not _model.has_anim(anim):
		anim = "Idle"
	if anim == "Death":
		if _anim != "Death":
			_model.play_once("Death", "Death")
			_anim = "Death"
		return
	if anim != _anim:
		_model.play(anim)
		_anim = anim


func _animation(record: Dictionary, moving: bool) -> String:
	if moving:
		return "Walk"
	match str(record.get("activity", "idle")):
		"eat":
			return "Eat"
		"sleep":
			return "Sleep"
		"socialise":
			return "Talk"
		"work":
			return "Work"
		"job":
			# The job stage says whether the citizen is at the work site yet.
			var job := _job_record(record)
			if str(job.get("stage", "")) == "work":
				return "Work"
			return "Idle"
		"leaving":
			return "Walk"
		_:
			return "Idle"


## What the citizen carries: the item in the carry container (logs ride on the
## shoulder), and the tool in the tool slot (right hand). Nodes are only rebuilt
## when the carried def actually changes.
func _update_hands(record: Dictionary) -> void:
	var held_def := _carry_def(int(record.get("carry", 0)))
	if held_def != _held_def:
		_held_def = held_def
		_held = _swap_model(_held, held_def, "Held")
		_place_held()

	var tool_def := _tool_def_for(int(record.get("tool_slot", 0)))
	if tool_def != _tool_def:
		_tool_def = tool_def
		_tool = _swap_model(_tool, tool_def, "Tool")
		_place_tool()


func _carry_def(container_id: int) -> String:
	if Sim.world == null or container_id == 0:
		return ""
	var stacks := Items.stacks_in(Sim.world, container_id)
	if stacks.is_empty():
		return ""
	var record: Dictionary = Sim.world.store("items").get(int(stacks[0]), {})
	return str(record.get("def", ""))


func _tool_def_for(container_id: int) -> String:
	if Sim.world == null or container_id == 0:
		return ""
	var items := Sim.world.store("items")
	for item_id in Items.stacks_in(Sim.world, container_id):
		var def_id := str((items[item_id] as Dictionary).get("def", ""))
		var tool: Dictionary = Defs.item(def_id).get("tool", {})
		if not tool.is_empty():
			return def_id
	return ""


func _job_record(record: Dictionary) -> Dictionary:
	if Sim.world == null:
		return {}
	var job_id := int(record.get("job", 0))
	if job_id == 0:
		return {}
	var jobs := Sim.world.store("jobs")
	if not jobs.has(job_id):
		return {}
	return jobs[job_id] as Dictionary


## Free the old held node and instantiate the def's item model, or null.
func _swap_model(old: Node3D, def_id: String, node_name: String) -> Node3D:
	if old != null and is_instance_valid(old):
		old.queue_free()
	if def_id == "" or _model == null:
		return null
	var scene := _scene_for(_model_path(def_id))
	if scene == null:
		return null
	var instance := scene.instantiate()
	if not (instance is Node3D):
		instance.queue_free()
		return null
	var node := instance as Node3D
	node.name = node_name
	node.scale = Vector3.ONE * 0.6
	_model.add_child(node)
	return node


func _place_held() -> void:
	if _held == null or not is_instance_valid(_held):
		return
	if _held_def == "log":
		# A log rides across the shoulders.
		_held.position = Vector3(0.0, _height * 0.84 - 0.08, 0.0)
		_held.rotation = Vector3.ZERO
	else:
		# Everything else is held in front of the chest, a little to the right.
		_held.position = Vector3(-0.24, _height * 0.56, 0.34)
		_held.rotation = Vector3(0.0, 0.0, deg_to_rad(-12.0))


func _place_tool() -> void:
	if _tool == null or not is_instance_valid(_tool):
		return
	_tool.position = Vector3(-0.3, _height * 0.45, 0.28)
	_tool.rotation = Vector3(0.0, 0.0, deg_to_rad(-30.0))


## Item model asset for a def: its explicit model, else the def id itself
## (tools use the tool asset of the same name).
func _model_path(def_id: String) -> String:
	var model := str(Defs.item(def_id).get("model", ""))
	if model == "":
		model = def_id
	return _asset_path(model)


func _asset_path(asset_id: String) -> String:
	var record = Defs.assets.get(asset_id, {})
	if typeof(record) == TYPE_DICTIONARY:
		return str((record as Dictionary).get("path", ""))
	return ""


func _scene_for(path: String) -> PackedScene:
	if path == "":
		return null
	if _scenes.has(path):
		return _scenes[path] as PackedScene
	var scene: PackedScene = null
	if ResourceLoader.exists(path):
		var resource: Resource = load(path)
		if resource is PackedScene:
			scene = resource as PackedScene
	_scenes[path] = scene
	return scene


func _face(dir: Vector3, delta: float) -> void:
	if _model == null:
		return
	var yaw := atan2(dir.x, dir.z)
	_model.rotation.y = lerp_angle(_model.rotation.y, yaw, clampf(delta * 7.0, 0.0, 1.0))


func _update_label(delta: float) -> void:
	if _label == null:
		return
	var alpha_target := 0.0
	var player := Game.player
	if player != null and is_instance_valid(player):
		if global_position.distance_to(player.global_position) <= LABEL_RADIUS:
			alpha_target = 1.0
	# A name tag right in front of the lens fills the screen: hide it up close.
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null and cam.global_position.distance_to(_label.global_position) < 3.0:
		alpha_target = 0.0
	var alpha := move_toward(_label.modulate.a, alpha_target, delta * LABEL_FADE_SPEED)
	_label.modulate = Color(LABEL_COLOR.r, LABEL_COLOR.g, LABEL_COLOR.b, alpha)
	_label.visible = alpha > 0.001


func _tint(key: String) -> Dictionary:
	var seed_hash := SimRng.hash_string(key)
	var tunic := TUNIC_COLORS[posmod(seed_hash, TUNIC_COLORS.size())]
	var hair := HAIR_COLORS[posmod(SimRng.hash_string(key + "|hair"), HAIR_COLORS.size())]
	return {"Tunic": "=" + tunic, "Hair": "=" + hair}


func _on_interacted(_player: Node3D) -> void:
	if _dead:
		Events.toast.emit("You stand a moment over %s." % _label.text.replace(" (dead)", ""))
		return
	_talk()


func _talk() -> void:
	if Sim.world == null:
		return
	var citizens := Sim.world.store("citizens")
	if not citizens.has(citizen_id):
		return
	var record: Dictionary = citizens[citizen_id]
	var name := str(record.get("name", ""))
	var needs: Dictionary = record.get("needs", {})
	var activity := str(record.get("activity", "idle"))
	var line := ""

	if activity == "sleep":
		line = "Zzz…"
	elif float(needs.get("food", 0.0)) < float(Defs.need("food").get("critical", 15.0)):
		line = "I could eat a whole mireback. When did we last eat properly?"
	elif activity == "eat":
		line = "Not now — I am mid-meal."
	elif float(record.get("mood", 0.0)) > 65.0:
		var definition: Dictionary = Defs.citizens.get(str(record.get("key", "")), {})
		line = str(definition.get("line", ""))
		if line == "":
			line = "The day is good to us."
	else:
		line = _grumble(needs, record, name)

	Events.toast.emit("%s — %s" % [name, line])


func _grumble(needs: Dictionary, record: Dictionary, name: String) -> String:
	var rest := float(needs.get("rest", 0.0))
	var social := float(needs.get("social", 0.0))
	var purpose := float(needs.get("purpose", 0.0))
	var best := INF
	var line := ""

	if rest < float(Defs.need("rest").get("critical", 10.0)) and rest < best:
		best = rest
		line = "My bones ache. I need a proper night."
	if social < float(Defs.need("social").get("critical", 15.0)) and social < best:
		best = social
		line = "Nobody has said two words to me all day."
	if purpose < float(Defs.need("purpose").get("critical", 10.0)) and purpose < best:
		line = "Give me something useful to do, or I will go mad."

	if line == "":
		var definition: Dictionary = Defs.citizens.get(str(record.get("key", "")), {})
		line = str(definition.get("line", ""))
		if line == "":
			line = "%s has nothing to say." % name
	return line

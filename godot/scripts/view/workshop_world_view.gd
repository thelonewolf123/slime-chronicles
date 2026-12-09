class_name WorkshopWorldView
extends Node3D
## Renders the simulation's M3 workshops with their building models and a name
## tag that fades in within 10 m. Presentation only: never writes the world.

const SYNC_INTERVAL := 2.0
const LABEL_HEIGHT := 2.2
const LABEL_VISIBILITY := 10.0

var _nodes: Dictionary = {}        ## workshop id -> Node3D root
var _scenes: Dictionary = {}       ## asset path -> PackedScene (or null)
var _dirty := false
var _timer := 0.0


func _ready() -> void:
	if not Sim.sim_event.is_connected(_on_sim_event):
		Sim.sim_event.connect(_on_sim_event)
	_dirty = true


func _exit_tree() -> void:
	if Sim.sim_event.is_connected(_on_sim_event):
		Sim.sim_event.disconnect(_on_sim_event)


func _process(delta: float) -> void:
	_timer += delta
	if _dirty or _timer >= SYNC_INTERVAL:
		sync()
		_dirty = false
		_timer = 0.0


func _on_sim_event(event: Dictionary) -> void:
	var type := str(event.get("type", ""))
	if type.begins_with("workshop_"):
		_dirty = true


func workshop_count() -> int:
	return _nodes.size()


func sync() -> void:
	if Sim.world == null:
		_clear()
		return

	var workshops := Sim.world.store("workshops")
	var seen: Dictionary = {}
	for key in workshops:
		var workshop_id := int(key)
		seen[workshop_id] = true
		_ensure_workshop(workshop_id, workshops[key] as Dictionary)

	for workshop_id in _nodes.keys():
		if not seen.has(workshop_id):
			_free(workshop_id)


func _ensure_workshop(workshop_id: int, record: Dictionary) -> void:
	var root := _nodes.get(workshop_id) as Node3D
	if root == null or not is_instance_valid(root):
		root = Node3D.new()
		root.name = "Workshop%d" % workshop_id
		add_child(root)
		_nodes[workshop_id] = root

		var kind := str(record.get("kind", ""))
		var definition: Dictionary = Defs.workshops.get(kind, {})
		var model_id := str(definition.get("model", ""))
		var scene := _scene_for(_asset_path(model_id))
		if scene != null:
			var instance := scene.instantiate()
			if instance is Node3D:
				var model := instance as Node3D
				model.name = "Model"
				root.add_child(model)
			else:
				instance.queue_free()

		var label := Label3D.new()
		label.name = "NameTag"
		label.text = str(definition.get("name", kind.capitalize()))
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 48
		label.pixel_size = 0.004
		label.outline_size = 12
		label.outline_modulate = Color(0.02, 0.025, 0.04, 0.9)
		label.modulate = Color("#f4f7ff")
		label.position = Vector3(0.0, LABEL_HEIGHT, 0.0)
		label.visibility_range_end = LABEL_VISIBILITY
		root.add_child(label)

	var pos := Items.vec(record.get("pos", []))
	var target := Vector3(pos.x, Game.height_at(pos.x, pos.z), pos.z)
	if not root.global_position.is_equal_approx(target):
		root.global_position = target


func _clear() -> void:
	for key in _nodes.keys():
		_free(key)


func _free(key) -> void:
	var node: Node = _nodes.get(key)
	if node != null and is_instance_valid(node):
		node.queue_free()
	_nodes.erase(key)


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

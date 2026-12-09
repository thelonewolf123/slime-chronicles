class_name ItemWorldView
extends Node3D
## Renders the simulation's physical items and stockpiles in the legacy world.
## Reconciles scene nodes against Sim.world at most once per second, or sooner
## after an item/stockpile event. Presentation only: never writes the world.

const LABEL_HEIGHT := 0.7
const LABEL_VISIBILITY := 10.0
const SYNC_INTERVAL := 1.0
const RING_COLOR := Color("#a8452f")

var _nodes: Dictionary = {}          ## item id -> Node3D
var _piles: Dictionary = {}          ## container id -> Node3D
var _scenes: Dictionary = {}         ## asset path -> PackedScene (or null)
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
	if _dirty or _timer > SYNC_INTERVAL:
		sync()
		_dirty = false
		_timer = 0.0


func _on_sim_event(event: Dictionary) -> void:
	var type := str(event.get("type", ""))
	if type.begins_with("item_") or type.begins_with("stockpile_"):
		_dirty = true


func item_count_nodes() -> int:
	return _nodes.size()


func sync() -> void:
	if Sim.world == null:
		_clear(_nodes)
		_clear(_piles)
		return

	var items := Sim.world.store("items")
	var containers := Sim.world.store("containers")
	var seen_items: Dictionary = {}
	for key in items:
		var item_id := int(key)
		var record: Dictionary = items[key]
		var container_id := int(record.get("container", 0))
		if container_id != 0 and containers.has(container_id):
			var container: Dictionary = containers[container_id]
			if str(container.get("kind", "")) == "carry":
				continue
		seen_items[item_id] = true
		_ensure_item(item_id, record)

	for item_id in _nodes.keys():
		if not seen_items.has(item_id):
			_free(_nodes, item_id)

	var seen_piles: Dictionary = {}
	for container_id in Items.stockpiles(Sim.world):
		var container: Dictionary = containers[container_id]
		seen_piles[container_id] = true
		_ensure_pile(container_id, container)

	for container_id in _piles.keys():
		if not seen_piles.has(container_id):
			_free(_piles, container_id)


func _ensure_item(item_id: int, record: Dictionary) -> void:
	var node := _nodes.get(item_id) as Node3D
	if node == null or not is_instance_valid(node):
		var def_id := str(record.get("def", ""))
		var scene := _scene_for(_model_path(def_id))
		if scene == null:
			scene = _scene_for(_asset_path("crate"))
		if scene == null:
			return
		var instance := scene.instantiate()
		if not (instance is Node3D):
			instance.queue_free()
			return
		node = instance as Node3D
		node.name = "Item%d" % item_id
		add_child(node)
		var label := Label3D.new()
		label.name = "Count"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 48
		label.pixel_size = 0.004
		label.outline_size = 12
		label.outline_modulate = Color(0.02, 0.025, 0.04, 0.9)
		label.modulate = Color("#f4f7ff")
		label.position = Vector3(0.0, LABEL_HEIGHT, 0.0)
		label.visibility_range_end = LABEL_VISIBILITY
		node.add_child(label)
		_nodes[item_id] = node

	var pos := Items.slot_position(Sim.world, item_id)
	var target := Vector3(pos.x, Game.height_at(pos.x, pos.z), pos.z)
	if not node.global_position.is_equal_approx(target):
		node.global_position = target
		node.rotation.y = float(item_id) * 1.7

	var label := node.get_node_or_null("Count") as Label3D
	if label != null:
		var count := int(record.get("count", 0))
		var text := "×%d" % count if count > 1 else ""
		if label.text != text:
			label.text = text


func _ensure_pile(container_id: int, container: Dictionary) -> void:
	var root := _piles.get(container_id) as Node3D
	if root == null or not is_instance_valid(root):
		root = Node3D.new()
		root.name = "Pile%d" % container_id
		add_child(root)
		var scene := _scene_for(_asset_path("stockpile_marker"))
		if scene != null:
			var model := scene.instantiate()
			if model is Node3D:
				root.add_child(model)
			else:
				model.queue_free()
		var ring := MeshInstance3D.new()
		ring.name = "Ring"
		ring.position = Vector3(0.0, 0.02, 0.0)
		ring.scale = Vector3(1.0, 0.05, 1.0)
		root.add_child(ring)
		_piles[container_id] = root

	var centre := Items.vec(container.get("pos", []))
	var pile_pos := Vector3(centre.x, Game.height_at(centre.x, centre.z), centre.z)
	if not root.global_position.is_equal_approx(pile_pos):
		root.global_position = pile_pos

	var ring := root.get_node_or_null("Ring") as MeshInstance3D
	var radius := maxf(0.1, float(container.get("radius", 0.0)))
	# Build the ring mesh once per radius: a new mesh and material every sync
	# made the renderer rebuild them each second.
	if ring != null and not is_equal_approx(float(ring.get_meta("radius", -1.0)), radius):
		ring.set_meta("radius", radius)
		var torus := TorusMesh.new()
		torus.inner_radius = maxf(0.01, radius - 0.05)
		torus.outer_radius = radius + 0.05
		torus.rings = 48
		torus.ring_segments = 4
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(RING_COLOR.r, RING_COLOR.g, RING_COLOR.b, 0.6)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		torus.material = material
		ring.mesh = torus


func _clear(nodes: Dictionary) -> void:
	for key in nodes.keys():
		_free(nodes, key)


func _free(nodes: Dictionary, key) -> void:
	var node: Node = nodes.get(key)
	if node != null and is_instance_valid(node):
		node.queue_free()
	nodes.erase(key)


func _asset_path(asset_id: String) -> String:
	var record = Defs.assets.get(asset_id, {})
	if typeof(record) == TYPE_DICTIONARY:
		return str((record as Dictionary).get("path", ""))
	return ""


func _model_path(def_id: String) -> String:
	var model := str(Defs.item(def_id).get("model", ""))
	if model == "":
		return ""
	return _asset_path(model)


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

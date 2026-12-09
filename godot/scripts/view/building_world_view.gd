class_name BuildingWorldView
extends Node3D
## Draws the simulation's construction sites. Slice designs use the staged
## model from model_stages (the last entry once complete); legacy story designs
## use the scaffold asset scaled to their footprint while under construction and
## LegacyBuildingArt once finished. Under-construction sites carry a progress
## label, worn buildings are tinted and labelled for repair, and completed slice
## buildings get a box collider. Presentation only: never writes the world.

const SYNC_INTERVAL := 2.0
const LABEL_RANGE := 12.0
const LABEL_HEIGHT := 3.2
const COLLISION_HEIGHT := 2.5
const REPAIR_BELOW := 60.0
const REPAIR_OVERLAY := Color(0.02, 0.025, 0.04, 0.22)
const REPAIR_TEXT := "needs repair"
const LABEL_COLOR := Color("#f4f7ff")

var _nodes: Dictionary = {}        ## site id -> Node3D root
var _states: Dictionary = {}       ## site id -> {model, stage, state, repair}
var _scenes: Dictionary = {}       ## asset path -> PackedScene (or null)
var _repair_material: StandardMaterial3D = null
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
	match str(event.get("type", "")):
		"building_built", "building_repaired", "site_stage", "site_staked", "site_cancelled":
			_dirty = true


## Number of sites currently drawn (any state).
func site_count() -> int:
	return _nodes.size()


## Number of drawn sites whose simulation state is complete.
func complete_count() -> int:
	var count := 0
	for site_id in _states.keys():
		if str((_states[site_id] as Dictionary).get("state", "")) == "complete":
			count += 1
	return count


func sync() -> void:
	if Sim.world == null:
		_clear()
		return

	var sites := Sim.world.store("sites")
	var seen: Dictionary = {}
	for key in sites:
		var site_id := int(key)
		# Channels (line designs) are drawn by ChannelWorldView.
		if IrrigationSystem.is_line(sites[key]):
			continue
		seen[site_id] = true
		_sync_site(site_id, sites[key])

	for site_id in _nodes.keys():
		if not seen.has(site_id):
			_free(site_id)


func _sync_site(site_id: int, site: Dictionary) -> void:
	var design := Defs.design(str(site.get("design", "")))
	var state := str(site.get("state", ""))
	var stage := int(site.get("stage", 0))
	var model_key := _model_key(site, design)

	var root := _nodes.get(site_id) as Node3D
	if root == null or not is_instance_valid(root):
		root = Node3D.new()
		root.name = "Building%d" % site_id
		add_child(root)
		_nodes[site_id] = root
		_place(root, site)
		_clear_ground(root, design)

	var previous: Dictionary = _states.get(site_id, {})
	if str(previous.get("model", "")) != model_key:
		_swap_model(root, model_key, site, design)
		previous["model"] = model_key
		if bool(previous.get("repair", false)):
			_apply_repair_overlay(root, true)
		_states[site_id] = previous

	# Completed slice buildings get a simple footprint collider; legacy art
	# carries its own collision from LegacyBuildingArt.
	var legacy: Dictionary = design.get("legacy", {})
	if state == "complete" and legacy.is_empty():
		_ensure_body(root, design)

	var condition := float(site.get("condition", 100.0))
	var repairing := state == "complete" and condition < REPAIR_BELOW
	if repairing != bool(previous.get("repair", false)):
		_apply_repair_overlay(root, repairing)
		previous["repair"] = repairing

	var text := ""
	if state != "complete":
		text = _progress_text(site_id, site, design)
	elif repairing:
		text = "%s — %s" % [str(design.get("name", site.get("design", ""))), REPAIR_TEXT]
	_set_label(root, text)

	previous["state"] = state
	previous["stage"] = stage
	_states[site_id] = previous


## The asset ("asset:<id>", "scaffold") or legacy-art key for a site's stage.
func _model_key(site: Dictionary, design: Dictionary) -> String:
	var legacy: Dictionary = design.get("legacy", {})
	var complete := str(site.get("state", "")) == "complete"
	var models: Array = design.get("model_stages", [])
	if legacy.is_empty():
		if models.is_empty():
			return "box"
		var index := clampi(int(site.get("stage", 0)), 0, models.size() - 1)
		if complete:
			index = models.size() - 1
		return "asset:" + str(models[index])
	if complete:
		return "legacy:" + str(legacy.get("style", "house"))
	return "scaffold"


func _swap_model(root: Node3D, key: String, site: Dictionary, design: Dictionary) -> void:
	var old := root.get_node_or_null("Model")
	if old != null:
		root.remove_child(old)
		old.queue_free()
	var model := _make_model(key, site, design)
	if model == null:
		return
	model.name = "Model"
	root.add_child(model)


func _make_model(key: String, _site: Dictionary, design: Dictionary) -> Node3D:
	var footprint := _footprint(design)
	if key.begins_with("legacy:"):
		return LegacyBuildingArt.build(key.trim_prefix("legacy:"), footprint.x, footprint.y)

	var asset_id := ""
	if key == "scaffold":
		asset_id = "scaffold"
	elif key.begins_with("asset:"):
		asset_id = key.trim_prefix("asset:")
	if asset_id != "":
		var scene := _scene_for(_asset_path(asset_id))
		if scene != null:
			var instance := scene.instantiate()
			if instance is Node3D:
				var node := instance as Node3D
				if key == "scaffold":
					node.scale = Vector3(footprint.x, 1.0, footprint.y)
				return node
			instance.queue_free()

	# Fallback: a plain footprint box so a site never silently disappears.
	var mesh := BoxMesh.new()
	mesh.size = Vector3(footprint.x, 2.0, footprint.y)
	var box := MeshInstance3D.new()
	box.mesh = mesh
	box.position = Vector3(0.0, 1.0, 0.0)
	return box


## Buildings stand on bare, trodden soil: paint it under the footprint and
## keep grass from growing through the floor.
var _grass_rects: Dictionary = {}

func _clear_ground(root: Node3D, design: Dictionary) -> void:
	var fp := _footprint(design)
	var at := root.global_position
	var world = Game.world
	if world != null and world.has_method("paint_soil"):
		world.paint_soil(at, maxf(fp.x, fp.y) * 0.5 + 1.5)
	var half := maxf(fp.x, fp.y) * 0.5 + 1.0
	_grass_rects[root.get_instance_id()] = Rect2(at.x - half, at.z - half, half * 2.0, half * 2.0)
	_push_grass()


func _push_grass() -> void:
	var grass := get_tree().root.find_child("Grass", true, false) if is_inside_tree() else null
	if grass != null and grass.has_method("set_clear_rects"):
		grass.set_clear_rects(_grass_rects.values(), "buildings")


func _place(root: Node3D, site: Dictionary) -> void:
	var pos := Items.vec(site.get("pos", []))
	var x := pos.x
	var z := pos.z
	root.global_position = Vector3(x, _ground_y(x, z), z)
	root.rotation.y = float(site.get("rot", 0.0))


func _ensure_body(root: Node3D, design: Dictionary) -> void:
	if root.get_node_or_null("Body") != null:
		return
	var footprint := _footprint(design)
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	var box := BoxShape3D.new()
	box.size = Vector3(footprint.x, COLLISION_HEIGHT, footprint.y)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = box
	shape.position = Vector3(0.0, COLLISION_HEIGHT * 0.5, 0.0)
	body.add_child(shape)
	root.add_child(body)


func _progress_text(site_id: int, site: Dictionary, design: Dictionary) -> String:
	var stages: Array = design.get("stages", [])
	var total := stages.size()
	var stage := clampi(int(site.get("stage", 0)), 0, maxi(0, total - 1))
	var stage_name := ""
	if stage < total:
		stage_name = str((stages[stage] as Dictionary).get("name", ""))
	var building_name := str(design.get("name", site.get("design", "")))
	var first := "%s — %s (%d/%d)" % [building_name, stage_name, mini(stage + 1, total), total]
	var second := "building…"
	var needs := ConstructionSystem.site_needs(Sim.world, site_id)
	if not needs.is_empty():
		second = "needs: " + _needs_text(needs)
	return first + "\n" + second


func _needs_text(needs: Dictionary) -> String:
	var ids: Array = needs.keys()
	ids.sort()
	var parts := PackedStringArray()
	for key in ids:
		parts.append("%d %s" % [int(needs[key]), str(key)])
	return ", ".join(parts)


func _set_label(root: Node3D, text: String) -> void:
	var label := root.get_node_or_null("Progress") as Label3D
	if text == "":
		if label != null:
			label.visible = false
		return
	if label == null:
		label = Label3D.new()
		label.name = "Progress"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 40
		label.pixel_size = 0.005
		label.outline_size = 10
		label.outline_modulate = Color(0.02, 0.025, 0.04, 0.9)
		label.modulate = LABEL_COLOR
		label.visibility_range_end = LABEL_RANGE
		label.position = Vector3(0.0, LABEL_HEIGHT, 0.0)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		root.add_child(label)
	if label.text != text:
		label.text = text
	label.visible = true


func _apply_repair_overlay(root: Node3D, on: bool) -> void:
	if on and _repair_material == null:
		_repair_material = StandardMaterial3D.new()
		_repair_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_repair_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_repair_material.albedo_color = REPAIR_OVERLAY
		_repair_material.disable_receive_shadows = true
	var model := root.get_node_or_null("Model")
	if model == null:
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh != null:
			mesh.material_overlay = _repair_material if on else null


func _clear() -> void:
	for site_id in _nodes.keys():
		_free(site_id)


func _free(site_id: int) -> void:
	var node: Node = _nodes.get(site_id)
	if node != null and is_instance_valid(node):
		_grass_rects.erase(node.get_instance_id())
		node.queue_free()
		_push_grass()
	_nodes.erase(site_id)
	_states.erase(site_id)


func _ground_y(x: float, z: float) -> float:
	return Game.height_at(x, z) if Game.world != null else 0.0


func _footprint(design: Dictionary) -> Vector2:
	var footprint: Array = design.get("footprint", [4.0, 4.0])
	var w := float(footprint[0]) if footprint.size() > 0 else 4.0
	var d := float(footprint[1]) if footprint.size() > 1 else 4.0
	return Vector2(w, d)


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

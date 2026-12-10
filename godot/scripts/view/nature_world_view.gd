class_name NatureWorldView
extends Node3D
## Renders the simulation's M3 trees and outcrops in the legacy world.
## Every adopted legacy prop is hidden once (World.set_prop_hidden) and the sim
## state is drawn with the Brakewood models, so a fell or quarry is visible
## without rebuilding the baked world.
##
## Rendering is batched per asset: each MeshInstance3D part of the asset scene
## becomes one MultiMeshInstance3D, and every tree/outcrop record of that state
## is one instance. Marked items share a single ribbon MultiMesh, and collision
## stays one lightweight StaticBody3D per standing tree/outcrop (no mesh).
## Presentation only: never writes the world except through the prop-visibility
## helper.

const SYNC_INTERVAL := 2.0
const RIBBON_COLOR := Color("#a8452f")
const TREE_RIBBON_HEIGHT := 1.2
const OUTCROP_RIBBON_HEIGHT := 0.55
const TREE_RADIUS := 0.35
const TREE_HEIGHT := 6.0
const OUTCROP_BOX := Vector3(1.8, 1.2, 1.4)
const OUTCROP_FULL := 30.0
const SCALE_BUCKET := 100.0

## Culling bounds used whenever a batch has no instances (covers the settlement
## plus its adopted radius) so the MultiMesh is never wrongly culled.
const EMPTY_AABB := AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 100.0, 400.0))

const TREE_MODELS := {
	"standing": "brakewood_tree",
	"stump": "brakewood_stump",
	"sapling": "brakewood_sapling",
}
const OUTCROP_MODEL := "outcrop"

var _tree_states: Dictionary = {}   ## tree id -> state string
var _tree_bodies: Dictionary = {}   ## tree id -> StaticBody3D (standing only)
var _outcrop_bodies: Dictionary = {} ## outcrop id -> StaticBody3D
var _batches: Dictionary = {}       ## asset id -> {parts, sig}
var _scenes: Dictionary = {}        ## asset path -> PackedScene (or null)
var _hidden: Dictionary = {}        ## prop index -> true
var _ribbon_node: MultiMeshInstance3D = null
var _ribbon_sig: Array = []
var _ribbon_mesh: BoxMesh = null
var _ribbon_material: StandardMaterial3D = null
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
	if type == "tree_felled" or type == "stone_quarried" or type == "settlement_founded" \
			or type.begins_with("tree_") or type.begins_with("outcrop_") or type.begins_with("mark"):
		_dirty = true


func counts() -> Dictionary:
	var standing := 0
	var stumps := 0
	for key in _tree_states.keys():
		match str(_tree_states[key]):
			"standing":
				standing += 1
			"stump":
				stumps += 1
	return {"trees": standing, "stumps": stumps, "hidden_props": _hidden.size()}


func sync() -> void:
	if Sim.world == null:
		_clear_all()
		return

	## asset id -> transforms and its cheap change signature
	var pending: Dictionary = {}
	var signatures: Dictionary = {}
	var ribbon_xforms: Array = []
	var ribbon_sig: Array = []

	var trees := Sim.world.store("trees")
	var tree_keys: Array = trees.keys()
	tree_keys.sort()
	var seen_trees: Dictionary = {}
	for key in tree_keys:
		var tree_id := int(key)
		var record: Dictionary = trees[key]
		seen_trees[tree_id] = true

		var state := str(record.get("state", "standing"))
		if not TREE_MODELS.has(state):
			state = "standing"
		_tree_states[tree_id] = state

		var prop := int(record.get("prop", -1))
		var pos := Items.vec(record.get("pos", []))
		var origin := Vector3(pos.x, Game.height_at(pos.x, pos.z), pos.z)
		var wild_standing := bool(record.get("wild", false)) and state == "standing"
		if wild_standing:
			# A forest tree still standing keeps its own baked model (and
			# collision); only its ribbon is drawn here.
			_show_prop(prop)
			_free_body(_tree_bodies, tree_id)
			if bool(record.get("marked", false)):
				ribbon_xforms.append(Transform3D(Basis(), origin + Vector3(0.0, TREE_RIBBON_HEIGHT, 0.0)))
				ribbon_sig.append([0, tree_id, 0])
			continue
		_hide_prop(prop)
		var yaw := _prop_yaw(prop) if prop >= 0 else float(SimRng.hash_string("tree|%d" % tree_id) % 628) / 100.0

		var factor := 1.0
		var asset := str(TREE_MODELS[state])
		var growth := clampf(float(record.get("growth", 0.2)), 0.0, 1.0)
		if state == "sapling" and bool(record.get("planted", false)):
			# A fastwood: a knee-high sapling for the first ten days or so,
			# then a young tree filling out to full size at thirty.
			if growth < 0.35:
				factor = 0.25 + growth / 0.35 * 0.75
			else:
				asset = str(TREE_MODELS["standing"])
				factor = 0.3 + (growth - 0.35) / 0.65 * 0.7
		elif state == "sapling":
			factor = 0.4 + growth * 0.6
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * factor)
		if not pending.has(asset):
			pending[asset] = []
			signatures[asset] = []
		(pending[asset] as Array).append(Transform3D(basis, origin))
		(signatures[asset] as Array).append([tree_id, state, _scale_bucket(factor)])

		if state == "standing":
			_ensure_tree_body(tree_id, origin)
			if bool(record.get("marked", false)):
				ribbon_xforms.append(Transform3D(
						Basis(), origin + Vector3(0.0, TREE_RIBBON_HEIGHT, 0.0)))
				ribbon_sig.append([0, tree_id, 0])
		else:
			_free_body(_tree_bodies, tree_id)

	var stale_trees: Array = []
	for tree_id in _tree_states.keys():
		if not seen_trees.has(tree_id):
			stale_trees.append(tree_id)
	for tree_id in stale_trees:
		_tree_states.erase(tree_id)
		_free_body(_tree_bodies, tree_id)

	var outcrops := Sim.world.store("outcrops")
	var outcrop_keys: Array = outcrops.keys()
	outcrop_keys.sort()
	var seen_outcrops: Dictionary = {}
	for key in outcrop_keys:
		var outcrop_id := int(key)
		var record: Dictionary = outcrops[key]
		seen_outcrops[outcrop_id] = true

		var prop := int(record.get("prop", -1))
		_hide_prop(prop)

		var pos := Items.vec(record.get("pos", []))
		var origin := Vector3(pos.x, Game.height_at(pos.x, pos.z), pos.z)
		var yaw := _prop_yaw(prop)
		var factor := clampf(float(record.get("remaining", 0)) / OUTCROP_FULL, 0.4, 1.0)

		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * factor)
		if not pending.has(OUTCROP_MODEL):
			pending[OUTCROP_MODEL] = []
			signatures[OUTCROP_MODEL] = []
		(pending[OUTCROP_MODEL] as Array).append(Transform3D(basis, origin))
		(signatures[OUTCROP_MODEL] as Array).append([outcrop_id, "outcrop", _scale_bucket(factor)])

		_ensure_outcrop_body(outcrop_id, origin)
		if bool(record.get("marked", false)):
			var ribbon_scale := maxf(0.8, factor)
			ribbon_xforms.append(Transform3D(
					Basis().scaled(Vector3(ribbon_scale, 1.0, ribbon_scale)),
					origin + Vector3(0.0, OUTCROP_RIBBON_HEIGHT, 0.0)))
			ribbon_sig.append([1, outcrop_id, _scale_bucket(factor)])

	var stale_outcrops: Array = []
	for outcrop_id in _outcrop_bodies.keys():
		if not seen_outcrops.has(outcrop_id):
			stale_outcrops.append(outcrop_id)
	for outcrop_id in stale_outcrops:
		_free_body(_outcrop_bodies, outcrop_id)

	var assets: Dictionary = {}
	for asset in pending.keys():
		assets[asset] = true
	for asset in _batches.keys():
		assets[asset] = true
	for asset in assets.keys():
		_sync_batch(str(asset), pending.get(asset, []), signatures.get(asset, []))

	_sync_ribbons(ribbon_xforms, ribbon_sig)


# --- batching ----------------------------------------------------------------

## Build the per-asset batch once: one MultiMeshInstance3D per mesh part, with
## the mesh and its transform relative to the asset root already extracted.
func _batch_for(asset_id: String) -> Dictionary:
	if _batches.has(asset_id):
		return _batches[asset_id] as Dictionary
	var parts: Array = []
	var scene := _scene_for(_asset_path(asset_id))
	if scene != null:
		var template := scene.instantiate()
		var root := template as Node3D
		if root != null:
			for node in root.find_children("*", "MeshInstance3D", true, false):
				var mi := node as MeshInstance3D
				if mi == null or mi.mesh == null:
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = false
				mm.mesh = mi.mesh
				mm.instance_count = 0
				# Static instances, rebuilt between frames: no physics interpolation.
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "Batch_%s_%d" % [asset_id, parts.size()]
				mmi.multimesh = mm
				mmi.custom_aabb = EMPTY_AABB
				mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				add_child(mmi)
				parts.append({
					"mesh": mi.mesh,
					"rel": _relative_transform(mi, root),
					"mm": mm,
					"mmi": mmi,
				})
		template.free()
	var batch := {"parts": parts, "sig": []}
	_batches[asset_id] = batch
	return batch


## Rebuild one asset's MultiMeshes only when its instance list changed.
func _sync_batch(asset_id: String, transforms: Array, sig: Array) -> void:
	var batch := _batch_for(asset_id)
	if batch["sig"] == sig:
		return
	var parts: Array = batch["parts"]
	var bounds := EMPTY_AABB
	var has_bounds := false
	for part in parts:
		var mesh: Mesh = part["mesh"]
		var rel: Transform3D = part["rel"]
		var mm: MultiMesh = part["mm"]
		mm.instance_count = transforms.size()
		var mesh_aabb := mesh.get_aabb()
		for index in transforms.size():
			var xform: Transform3D = transforms[index] * rel
			mm.set_instance_transform(index, xform)
			var box: AABB = xform * mesh_aabb
			bounds = box if not has_bounds else bounds.merge(box)
			has_bounds = true
	if has_bounds:
		bounds = bounds.grow(0.5)
	for part in parts:
		(part["mmi"] as MultiMeshInstance3D).custom_aabb = bounds
	batch["sig"] = sig.duplicate(true)


## One MultiMesh for every marked tree/outcrop ribbon.
func _sync_ribbons(transforms: Array, sig: Array) -> void:
	if _ribbon_sig == sig:
		return
	_ensure_ribbon_resources()
	if _ribbon_node == null or not is_instance_valid(_ribbon_node):
		var fresh := MultiMesh.new()
		fresh.transform_format = MultiMesh.TRANSFORM_3D
		fresh.use_colors = false
		fresh.mesh = _ribbon_mesh
		fresh.instance_count = 0
		_ribbon_node = MultiMeshInstance3D.new()
		_ribbon_node.name = "Ribbons"
		_ribbon_node.multimesh = fresh
		_ribbon_node.material_override = _ribbon_material
		_ribbon_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ribbon_node.custom_aabb = EMPTY_AABB
		_ribbon_node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_ribbon_node)
	var multimesh := _ribbon_node.multimesh
	multimesh.instance_count = transforms.size()
	var bounds := EMPTY_AABB
	var has_bounds := false
	var mesh_aabb := _ribbon_mesh.get_aabb()
	for index in transforms.size():
		var xform: Transform3D = transforms[index]
		multimesh.set_instance_transform(index, xform)
		var box: AABB = xform * mesh_aabb
		bounds = box if not has_bounds else bounds.merge(box)
		has_bounds = true
	if has_bounds:
		bounds = bounds.grow(0.5)
	_ribbon_node.custom_aabb = bounds
	_ribbon_sig = sig.duplicate(true)


# --- collision ---------------------------------------------------------------

## Standing trees only: the body is created when a tree starts standing and
## freed as soon as it is felled, so no mesh or stale shape is kept around.
func _ensure_tree_body(tree_id: int, origin: Vector3) -> void:
	var body := _tree_bodies.get(tree_id) as StaticBody3D
	if body != null and is_instance_valid(body):
		body.position = origin
		return
	body = StaticBody3D.new()
	body.name = "TreeBody%d" % tree_id
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = origin
	add_child(body)
	var capsule := CapsuleShape3D.new()
	capsule.radius = TREE_RADIUS
	capsule.height = TREE_HEIGHT
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = capsule
	shape.position = Vector3(0.0, TREE_HEIGHT * 0.5, 0.0)
	body.add_child(shape)
	_tree_bodies[tree_id] = body


func _ensure_outcrop_body(outcrop_id: int, origin: Vector3) -> void:
	var body := _outcrop_bodies.get(outcrop_id) as StaticBody3D
	if body != null and is_instance_valid(body):
		body.position = origin
		return
	body = StaticBody3D.new()
	body.name = "OutcropBody%d" % outcrop_id
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = origin
	add_child(body)
	var box := BoxShape3D.new()
	box.size = OUTCROP_BOX
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = box
	shape.position = Vector3(0.0, OUTCROP_BOX.y * 0.5, 0.0)
	body.add_child(shape)
	_outcrop_bodies[outcrop_id] = body


func _free_body(bodies: Dictionary, key) -> void:
	var body: Node = bodies.get(key)
	if body != null and is_instance_valid(body):
		body.queue_free()
	bodies.erase(key)


func _free_bodies(bodies: Dictionary) -> void:
	var keys: Array = bodies.keys()
	for key in keys:
		_free_body(bodies, key)


## Drop every instance and body (the sim world is gone, e.g. at reset).
func _clear_all() -> void:
	_tree_states.clear()
	_free_bodies(_tree_bodies)
	_free_bodies(_outcrop_bodies)
	for asset in _batches.keys():
		var batch: Dictionary = _batches[asset]
		for part in batch["parts"]:
			(part["mm"] as MultiMesh).instance_count = 0
			(part["mmi"] as MultiMeshInstance3D).custom_aabb = EMPTY_AABB
		batch["sig"] = []
	if _ribbon_node != null and is_instance_valid(_ribbon_node):
		_ribbon_node.multimesh.instance_count = 0
		_ribbon_node.custom_aabb = EMPTY_AABB
	_ribbon_sig = []


# --- helpers -----------------------------------------------------------------

func _ensure_ribbon_resources() -> void:
	if _ribbon_mesh != null:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.9, 0.09, 0.9)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = RIBBON_COLOR
	mesh.material = material
	_ribbon_mesh = mesh
	_ribbon_material = material


func _hide_prop(prop: int) -> void:
	if prop < 0 or Game.world == null or _hidden.has(prop):
		return
	Game.world.set_prop_hidden(prop, true)
	_hidden[prop] = true


func _show_prop(prop: int) -> void:
	if prop < 0 or Game.world == null or not _hidden.has(prop):
		return
	Game.world.set_prop_hidden(prop, false)
	_hidden.erase(prop)


func _prop_yaw(prop: int) -> float:
	if prop < 0 or Game.world == null:
		return 0.0
	return float(Game.world.prop_info(prop).get("rot", 0.0))


func _scale_bucket(factor: float) -> int:
	return int(round(factor * SCALE_BUCKET))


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


## Transform of `node` relative to `root`, without relying on global_transform
## (the template is instantiated off-tree).
func _relative_transform(node: Node3D, root: Node3D) -> Transform3D:
	var t := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

class_name AssetBatches
extends RefCounted

## Draw many copies of generated assets with one MultiMeshInstance3D per mesh
## part. Each asset's batch is built once; set() rewrites its instances only
## when the caller's change signature differs, so steady syncs cost nothing.
## Presentation only.

const EMPTY_AABB := AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 100.0, 400.0))

var _parent: Node3D
var _batches: Dictionary = {}   ## asset id -> {parts, sig}
var _scenes: Dictionary = {}    ## path -> PackedScene or null
var cast_shadows := true


func _init(parent: Node3D) -> void:
	_parent = parent


## Replace the instances of asset_id. sig is any cheap value that changes when
## the transforms change (ids + states); equal sig = no work.
func set_instances(asset_id: String, transforms: Array, sig: Variant) -> void:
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
			var xform: Transform3D = (transforms[index] as Transform3D) * rel
			mm.set_instance_transform(index, xform)
			var box: AABB = xform * mesh_aabb
			bounds = box if not has_bounds else bounds.merge(box)
			has_bounds = true
	if has_bounds:
		bounds = bounds.grow(0.5)
	for part in parts:
		(part["mmi"] as MultiMeshInstance3D).custom_aabb = bounds
	batch["sig"] = sig.duplicate(true) if sig is Array or sig is Dictionary else sig


## Every asset that has a batch (for clearing assets no longer drawn).
func assets() -> Array:
	return _batches.keys()


func count(asset_id: String) -> int:
	if not _batches.has(asset_id):
		return 0
	var parts: Array = (_batches[asset_id] as Dictionary)["parts"]
	return 0 if parts.is_empty() else (parts[0]["mm"] as MultiMesh).instance_count


func clear() -> void:
	for asset in _batches.keys():
		set_instances(str(asset), [], [])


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
				mm.mesh = mi.mesh
				mm.instance_count = 0
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "Batch_%s_%d" % [asset_id, parts.size()]
				mmi.multimesh = mm
				mmi.custom_aabb = EMPTY_AABB
				mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				if not cast_shadows:
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_parent.add_child(mmi)
				parts.append({"mesh": mi.mesh, "rel": _relative(mi, root), "mm": mm, "mmi": mmi})
		template.free()
	var batch := {"parts": parts, "sig": []}
	_batches[asset_id] = batch
	return batch


static func _asset_path(asset_id: String) -> String:
	var record: Variant = Defs.assets.get(asset_id, {})
	return str((record as Dictionary).get("path", "")) if typeof(record) == TYPE_DICTIONARY else ""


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


static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var t := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

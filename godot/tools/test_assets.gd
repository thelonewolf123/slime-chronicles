extends Node

## Headless checks for the asset budgets in the validated game content autoload (Defs).

var failures: int = 0


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


func surface_tris(mesh: Mesh, surface: int) -> int:
	var arrays: Array = mesh.surface_get_arrays(surface)
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	if indices is PackedInt32Array and (indices as PackedInt32Array).size() > 0:
		return (indices as PackedInt32Array).size() / 3
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	return verts.size() / 3


func _ready() -> void:
	var ids: Array = Defs.assets.keys()
	ids.sort()
	for id in ids:
		var spec: Dictionary = Defs.assets[id]
		var asset_id: String = str(id)
		var path: String = str(spec.get("path", ""))
		var packed: PackedScene = load(path) as PackedScene
		check(asset_id + "_loads", packed != null, "cannot load %s" % path)
		if packed == null:
			continue

		var inst: Node = packed.instantiate()
		var tris: int = 0
		var mat_names: Dictionary = {}
		for node in inst.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				tris += surface_tris(mi.mesh, s)
				var m: Material = mi.mesh.surface_get_material(s)
				if m != null:
					mat_names[m.resource_name] = true

		var anim_names: Dictionary = {}
		for node in inst.find_children("*", "AnimationPlayer", true, false):
			var ap: AnimationPlayer = node as AnimationPlayer
			if ap == null:
				continue
			for anim in ap.get_animation_list():
				var full: String = str(anim)
				var bar: int = full.rfind("|")
				var short_name: String = full.substr(bar + 1) if bar >= 0 else full
				anim_names[short_name] = true

		var max_tris: int = int(spec.get("max_tris", 0))
		check(asset_id + "_tris", tris <= max_tris, "tris=%d max=%d" % [tris, max_tris])

		var missing_anims: Array[String] = []
		for anim in spec.get("anims", []):
			if not anim_names.has(str(anim)):
				missing_anims.append(str(anim))
		check(asset_id + "_anims", missing_anims.is_empty(),
			"missing %s (got %s)" % [str(missing_anims), str(anim_names.keys())])

		var missing_mats: Array[String] = []
		for mat_name in spec.get("materials", []):
			if not mat_names.has(str(mat_name)):
				missing_mats.append(str(mat_name))
		check(asset_id + "_materials", missing_mats.is_empty(),
			"missing %s (got %s)" % [str(missing_mats), str(mat_names.keys())])

		inst.free()

	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

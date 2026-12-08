extends Node
# godot --headless res://tools/check_model.tscn -- res://assets/models/characters/<name>.glb
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else "res://assets/models/characters/goblin.glb"
	var m := CreatureModel.new(); add_child(m)
	m.setup(path, 1.3)
	var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	print("GB anims: ", ap.get_animation_list())
	for n in ["Idle", "Walk", "Run", "Attack", "HitReact", "Death"]:
		print("GB has %s=%s" % [n, m.has_anim(n)])
	var meshes := m.find_children("*", "MeshInstance3D", true, false)
	var mi: MeshInstance3D = meshes[0]
	var mats := []
	for i in mi.mesh.get_surface_count(): mats.append(mi.mesh.surface_get_material(i).resource_name)
	print("GB tris=%d skinned=%s materials=%s" % [mi.mesh.get_faces().size() / 3, mi.skin != null, mats])
	get_tree().quit()

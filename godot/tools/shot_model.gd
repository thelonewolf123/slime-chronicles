extends Node3D
# godot res://tools/shot_model.tscn --resolution 1280x720 -- <res path .glb> <out.png> [height]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else "res://assets/models/characters/goblin.glb"
	var out: String = args[1] if args.size() > 1 else "user://model_shot.png"
	var height: float = float(args[2]) if args.size() > 2 else 1.3
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color("#8fb6d8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.42, 0.46, 0.52); env.environment.ambient_light_energy = 0.8; env.environment.tonemap_exposure = 0.9; env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 35, 0); sun.light_energy = 1.1; sun.shadow_enabled = true; add_child(sun)
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(10, 10); ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("#4f6e35"); ground.material_override = gm; add_child(ground)
	var cam := Camera3D.new(); add_child(cam); cam.position = Vector3(0.9, 0.95, 2.4) * maxf(1.0, height / 1.3); cam.look_at(Vector3(0, height * 0.45, 0))
	for i in 3:
		var m := CreatureModel.new(); add_child(m); m.setup(path, height, {}, not ("flat" in args))
		m.position = Vector3((i - 1) * height * 0.85, 0, 0); m.rotation.y = atan2(cam.position.x, cam.position.z) * (1 if i != 2 else 0)
		m.play(["Idle", "Walk", "Attack"][i])
	for f in 25: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()

class_name Juice
extends RefCounted
## Small, shared bits of game feel: hit flashes, particle bursts and hit-stop.
## Presentation only: nothing here touches the simulation or Game.state.

const ELEMENT_COLORS := {
	"physical": Color("#e9f2ff"),
	"water": Color("#7fd0ff"),
	"thorn": Color("#9be36b"),
	"earth": Color("#c9a26a"),
	"fire": Color("#ff9a4a"),
}

static var _flash_mat: StandardMaterial3D = null
static var _stop_serial := 0
static var stop_active := false


static func element_color(element: String) -> Color:
	return ELEMENT_COLORS.get(element, Color("#ffffff"))


## Tints every mesh under `root` with an additive overlay that fades out.
## The overlay a mesh had before is put back when the flash ends.
static func hit_flash(root: Node, color: Color = Color.WHITE, duration: float = 0.14) -> void:
	if root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return
	var mat := _flash_material().duplicate() as StandardMaterial3D
	mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	if meshes.is_empty():
		return
	for mi in meshes:
		if not mi.has_meta("juice_prev_overlay"):
			mi.set_meta("juice_prev_overlay", mi.material_overlay)
		mi.material_overlay = mat
	var tw := root.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: _clear_flash(meshes, mat))


static func _clear_flash(meshes: Array[MeshInstance3D], mat: Material) -> void:
	for mi in meshes:
		if not is_instance_valid(mi) or mi.material_overlay != mat:
			continue  # a newer flash owns it now
		mi.material_overlay = mi.get_meta("juice_prev_overlay", null)
		mi.remove_meta("juice_prev_overlay")


static func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).visible:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		if child is Label3D:
			continue
		_collect_meshes(child, out)


static func _flash_material() -> StandardMaterial3D:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_mat.cull_mode = BaseMaterial3D.CULL_BACK
	return _flash_mat


## A one-shot spray of little glowing cubes. Frees itself when done.
## `up` biases the spray upward (0 = sphere, 1 = fountain).
static func burst(host: Node, at: Vector3, color: Color, amount: int = 14, speed: float = 4.5,
		size: float = 0.1, life: float = 0.45, up: float = 0.35, gravity: float = -9.0) -> CPUParticles3D:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var p := CPUParticles3D.new()
	p.name = "JuiceBurst"
	p.add_to_group("juice_fx")
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = maxi(1, amount)
	p.lifetime = life
	p.local_coords = false
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = lerpf(180.0, 50.0, clampf(up, 0.0, 1.0))
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, gravity, 0.0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	mesh.material = mat
	p.mesh = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Place it before it enters the tree: world-space particles take their
	# emission point from the first transform they see.
	p.top_level = true
	p.position = at
	host.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## A flat ring of dust that puffs outward along the ground (landings, slams).
static func dust_ring(host: Node, at: Vector3, strength: float = 1.0) -> CPUParticles3D:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var p := CPUParticles3D.new()
	p.name = "DustRing"
	p.add_to_group("juice_fx")
	p.add_to_group("juice_dust")
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = int(lerpf(8.0, 22.0, clampf(strength, 0.0, 1.0)))
	p.lifetime = 0.55
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.45
	p.emission_ring_inner_radius = 0.3
	p.emission_ring_height = 0.05
	p.direction = Vector3(1.0, 0.15, 0.0)
	p.spread = 180.0
	p.flatness = 0.85
	p.initial_velocity_min = 1.2 + strength * 1.5
	p.initial_velocity_max = 2.2 + strength * 2.5
	p.gravity = Vector3(0.0, 0.9, 0.0)
	p.damping_min = 3.0
	p.damping_max = 5.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	var mesh := SphereMesh.new()
	mesh.radius = 0.22
	mesh.height = 0.32
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.8, 0.72, 0.6, 0.55)
	mat.vertex_color_use_as_albedo = false
	mesh.material = mat
	p.mesh = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.top_level = true
	p.position = at + Vector3(0.0, 0.08, 0.0)
	host.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## Freeze the action for a heartbeat so a blow lands with weight. Uses real
## time, so it ends even while time is slowed; overlapping calls extend it.
static func hitstop(duration: float, scale: float = 0.06) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.paused or duration <= 0.0:
		return
	if not bool(Game.state.get("settings", {}).get("hitstop", true)):
		return
	_stop_serial += 1
	var serial := _stop_serial
	stop_active = true
	Engine.time_scale = minf(Engine.time_scale, scale)
	await tree.create_timer(duration, true, false, true).timeout
	if serial == _stop_serial:
		Engine.time_scale = 1.0
		stop_active = false

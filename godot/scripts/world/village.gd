class_name VillageView
extends Node3D
## Hand-built villages from story.json "villages" (Emberfall): static building
## models with box collision, a split-rail fence ring with gaps where the paths
## leave, chimney/bell-tower smoke and a living fire at the hearth. The ground
## itself (clearing, flattening, soil, paths) is prepared by World.

const FENCE_SEGMENT := 3.0      ## metres per fence model
const GAP_HALF_DEG := 7.0       ## half-width of a gate gap in the fence ring

var _fires: Array[OmniLight3D] = []
var _t := 0.0


func _ready() -> void:
	var villages: Dictionary = Data.raw.get("villages", {})
	for id in villages:
		_build(villages[id] as Dictionary)


func _process(delta: float) -> void:
	_t += delta
	for i in _fires.size():
		var light := _fires[i]
		light.light_energy = 2.2 + sin(_t * 9.0 + i) * 0.25 + sin(_t * 23.0 + i * 2.0) * 0.15


func _build(v: Dictionary) -> void:
	var world: World = Game.world
	if world == null:
		return
	var centre := world.place_position(str(v.get("place", "")))
	var root := Node3D.new()
	root.name = "Village_" + str(v.get("place", ""))
	add_child(root)

	for entry in v.get("buildings", []):
		var b: Array = entry
		var x := centre.x + float(b[1])
		var z := centre.z + float(b[2])
		var k := float(b[4]) if b.size() > 4 else 1.0
		_place_model(root, str(b[0]), Vector3(x, world.height_at(x, z), z), float(b[3]), k, true)

	var fence: Dictionary = v.get("fence", {})
	if not fence.is_empty():
		_build_fence(root, centre, fence)

	for s in v.get("smoke", []):
		var p: Array = s
		var x := centre.x + float(p[0])
		var z := centre.z + float(p[2])
		var at := Vector3(x, world.height_at(x, z) + float(p[1]), z)
		root.add_child(_smoke(at))
		if float(p[1]) < 2.0:
			_add_fire(root, at)


func _place_model(root: Node3D, path: String, at: Vector3, yaw_deg: float, k: float, solid: bool) -> Node3D:
	if not ResourceLoader.exists(path):
		push_warning("village: missing model %s" % path)
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	root.add_child(node)
	node.global_position = at - Vector3(0, 0.05, 0)   # seat it into the soil
	node.rotation.y = deg_to_rad(yaw_deg)
	node.scale = Vector3.ONE * k
	if solid:
		var box := _local_aabb(node)
		if box.size.length_squared() > 0.0001:
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			var shape := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = box.size
			shape.shape = bs
			shape.position = box.get_center()
			body.add_child(shape)
			node.add_child(body)
	return node


## Union of the model's mesh bounds in its own space.
func _local_aabb(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var inv := node.global_transform.affine_inverse()
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var box := (inv * m.global_transform) * m.mesh.get_aabb()
		if first:
			out = box
			first = false
		else:
			out = out.merge(box)
	return out


func _build_fence(root: Node3D, centre: Vector3, fence: Dictionary) -> void:
	var world: World = Game.world
	var r := float(fence.get("radius", 30.0))
	var path := str(fence.get("model", ""))
	var gaps: Array = fence.get("gaps", [])
	var count := int(floor(TAU * r / FENCE_SEGMENT))
	for i in count:
		var a := TAU * (float(i) + 0.5) / float(count)
		var deg := fposmod(rad_to_deg(a), 360.0)
		var in_gap := false
		for g in gaps:
			if absf(angle_difference(deg_to_rad(deg), deg_to_rad(float(g)))) < deg_to_rad(GAP_HALF_DEG):
				in_gap = true
		if in_gap:
			continue
		var x := centre.x + cos(a) * r
		var z := centre.z + sin(a) * r
		# The model runs along X; turn it to follow the ring's tangent.
		_place_model(root, path, Vector3(x, world.height_at(x, z), z), -rad_to_deg(a) + 90.0, 1.0, true)


func _smoke(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	p.amount = 18
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25
	p.direction = Vector3(0.15, 1, 0.05)
	p.spread = 12.0
	p.gravity = Vector3(0.25, 0.35, 0.1)
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.0
	p.damping_min = 0.1
	p.damping_max = 0.2
	p.scale_amount_min = 0.9
	p.scale_amount_max = 1.4
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 2.6))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.55, 0.53, 0.5, 0.0))
	fade.add_point(0.12, Color(0.55, 0.53, 0.5, 0.42))
	fade.set_color(fade.get_point_count() - 1, Color(0.7, 0.7, 0.7, 0.0))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(1.2, 1.2)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _puff_texture()
	quad.material = mat
	p.mesh = quad
	return p


static var _puff: Texture2D = null

static func _puff_texture() -> Texture2D:
	if _puff != null:
		return _puff
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	_puff = t
	return _puff


func _add_fire(root: Node3D, at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.position = at + Vector3(0, 0.4, 0)
	light.light_color = Color("#ff9a4a")
	light.omni_range = 9.0
	light.light_energy = 2.2
	root.add_child(light)
	_fires.append(light)

	var flame := CPUParticles3D.new()
	flame.position = at - Vector3(0, 0.6, 0)
	flame.amount = 24
	flame.lifetime = 0.7
	flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flame.emission_sphere_radius = 0.3
	flame.direction = Vector3.UP
	flame.spread = 10.0
	flame.gravity = Vector3(0, 2.0, 0)
	flame.initial_velocity_min = 0.4
	flame.initial_velocity_max = 0.9
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1.0))
	shrink.add_point(Vector2(1, 0.1))
	flame.scale_amount_curve = shrink
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	ramp.set_color(1, Color(0.9, 0.25, 0.05, 0.0))
	flame.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(0.45, 0.45)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _puff_texture()
	quad.material = mat
	flame.mesh = quad
	root.add_child(flame)

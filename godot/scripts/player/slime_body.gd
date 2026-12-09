class_name SlimeBody
extends Node3D
## The slime's body: the Sculta model (assets/models/slime/slime.glb) with a
## soft-body jelly simulation.
##
## Fourteen spring nodes sit around the body (6 axes + 8 diagonals). Each holds
## a world-space offset driven by a damped spring, the body's acceleration
## (inertia: the top lags more than the base), the ground (nodes pressed into
## the floor flatten and bulge outwards to keep volume), hits (dents) and a slow
## idle breath. A vertex shader blends the offsets over the surface and rebuilds
## the normals, so starts, stops, turns, jumps and landings all wobble. The eyes
## ride the deformed surface and blink now and then.

const MODEL := "res://assets/models/slime/slime.glb"
const CENTRE := Vector3(0.0, 0.5, 0.0)    ## deformation centre, mesh space
const RADIUS := 0.6

const STIFFNESS := 68.0      ## ~1.3 Hz wobble
const DAMPING := 3.6        ## light damping: two or three visible swings
const INERTIA := 0.0085        ## metres of lag per m/s² of body acceleration
const MAX_OFFSET := 0.34
const BREATH := 0.012
const EYE_REST := [Vector3(-0.19, 0.6, -0.475), Vector3(0.19, 0.6, -0.475)]

const SHADER := """
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back, specular_schlick_ggx;

// Node directions are baked in (DIRS_CONST); offsets come as 14 plain
// uniforms because uniform arrays don't update reliably on the
// Compatibility renderer.
DIRS_CONST
OFF_UNIFORMS
uniform vec3 centre = vec3(0.0, 0.5, 0.0);
uniform float radius = 0.6;
uniform vec4 body_color : source_color = vec4(0.37, 0.82, 1.0, 0.78);
uniform vec3 deep_color : source_color = vec3(0.04, 0.32, 0.58);
uniform vec3 emission_color : source_color = vec3(0.1, 0.37, 0.5);
uniform float emission_energy = 0.25;

vec3 disp(vec3 p) {
	vec3 d = p - centre;
	float len = length(d);
	vec3 n = d / max(len, 1e-4);
	vec3 offs[14] = vec3[14](OFF_LIST);
	vec3 o = vec3(0.0);
	float wsum = 0.0;
	for (int k = 0; k < 14; k++) {
		float w = max(dot(n, DIRS[k]), 0.0);
		w = w * w * w;
		o += offs[k] * w;
		wsum += w;
	}
	return o / max(wsum, 1e-4) * clamp(len / radius, 0.0, 1.25);
}

void vertex() {
	vec3 p = VERTEX;
	vec3 up = abs(NORMAL.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 t1 = normalize(cross(NORMAL, up));
	vec3 t2 = cross(NORMAL, t1);
	float e = 0.025;
	vec3 p0 = p + disp(p);
	vec3 pa = p + t1 * e + disp(p + t1 * e);
	vec3 pb = p + t2 * e + disp(p + t2 * e);
	vec3 nn = normalize(cross(pa - p0, pb - p0));
	if (dot(nn, NORMAL) < 0.0) {
		nn = -nn;
	}
	VERTEX = p0;
	NORMAL = nn;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - facing, 2.4);
	// Thick in the middle (deep colour), bright and glassy at the rim.
	ALBEDO = mix(deep_color, body_color.rgb, 0.5 + 0.5 * fres);
	ALPHA = mix(body_color.a, 0.97, fres);
	ROUGHNESS = 0.05;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	RIM = 0.55;
	RIM_TINT = 0.35;
	EMISSION = emission_color * emission_energy + body_color.rgb * 0.10 * facing;
}
"""

const _OFF_NAMES := ["off0", "off1", "off2", "off3", "off4", "off5", "off6", "off7", "off8", "off9", "off10", "off11", "off12", "off13"]

var _dirs: Array[Vector3] = []
var _off: Array[Vector3] = []     ## world-space offsets
var _vel: Array[Vector3] = []
var _prev_velocity := Vector3.ZERO
var _was_floor := true
var _t := 0.0
var _blink := 0.0
var _next_blink := 2.5

var _mesh: MeshInstance3D = null
var _material: ShaderMaterial = null
var _eyes: Array[Node3D] = []
var _player: CharacterBody3D = null


func _ready() -> void:
	_player = _find_player()
	for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
		_dirs.append(d)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_dirs.append(Vector3(sx, sy, sz).normalized())
	for i in _dirs.size():
		_off.append(Vector3.ZERO)
		_vel.append(Vector3.ZERO)
	_build_mesh()
	_build_eyes()
	if _player != null:
		_prev_velocity = _player.velocity


func _find_player() -> CharacterBody3D:
	var n: Node = get_parent()
	while n != null:
		if n is CharacterBody3D:
			return n as CharacterBody3D
		n = n.get_parent()
	return null


func _build_mesh() -> void:
	_material = ShaderMaterial.new()
	var shader := Shader.new()
	var dir_src: Array[String] = []
	var off_src: Array[String] = []
	var off_names: Array[String] = []
	for k in _dirs.size():
		var d := _dirs[k]
		dir_src.append("vec3(%f, %f, %f)" % [d.x, d.y, d.z])
		off_src.append("uniform vec3 off%d = vec3(0.0);" % k)
		off_names.append("off%d" % k)
	shader.code = SHADER \
		.replace("DIRS_CONST", "const vec3 DIRS[14] = vec3[14](%s);" % ", ".join(dir_src)) \
		.replace("OFF_UNIFORMS", "\n".join(off_src)) \
		.replace("OFF_LIST", ", ".join(off_names))
	_material.shader = shader
	_material.set_shader_parameter("centre", CENTRE)
	_material.set_shader_parameter("radius", RADIUS)
	_push_offsets()

	var body_mesh: Mesh = null
	var core_node: MeshInstance3D = null
	if ResourceLoader.exists(MODEL):
		var scene := (load(MODEL) as PackedScene).instantiate()
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.name.to_lower().contains("core"):
				core_node = m.duplicate() as MeshInstance3D
			elif body_mesh == null:
				body_mesh = m.mesh
		scene.free()
	if body_mesh == null:
		var sphere := SphereMesh.new()
		sphere.radius = 0.6
		sphere.height = 1.1
		sphere.radial_segments = 48
		sphere.rings = 24
		body_mesh = sphere
	_mesh = MeshInstance3D.new()
	_mesh.name = "Body"
	_mesh.mesh = body_mesh
	_mesh.material_override = _material
	if body_mesh is SphereMesh:
		_mesh.position = Vector3(0, 0.55, 0)
	add_child(_mesh)
	if core_node != null:
		core_node.name = "Core"
		core_node.transform = Transform3D.IDENTITY
		var core_mat := StandardMaterial3D.new()
		# The darker blue heart you can see through the jelly.
		core_mat.albedo_color = Color(0.40, 0.58, 0.88, 0.85)
		core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		core_mat.emission_enabled = true
		core_mat.emission = Color("#3f74c4")
		core_mat.emission_energy_multiplier = 0.35
		core_mat.roughness = 0.35
		core_node.material_override = core_mat
		add_child(core_node)


func _build_eyes() -> void:
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color("#0d0d12")
	eye_mat.roughness = 0.06
	var glint_mat := StandardMaterial3D.new()
	glint_mat.albedo_color = Color.WHITE
	glint_mat.emission_enabled = true
	glint_mat.emission = Color.WHITE
	glint_mat.emission_energy_multiplier = 1.5
	glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in EYE_REST.size():
		var side := -1.0 if i == 0 else 1.0
		var eye := MeshInstance3D.new()
		eye.name = "EyeL" if i == 0 else "EyeR"
		var em := SphereMesh.new()
		em.radius = 0.068
		em.height = 0.15
		em.radial_segments = 20
		em.rings = 10
		eye.mesh = em
		eye.material_override = eye_mat
		add_child(eye)
		var glint := MeshInstance3D.new()
		glint.name = "Glint"
		var gm := SphereMesh.new()
		gm.radius = 0.019
		gm.height = 0.038
		gm.radial_segments = 8
		gm.rings = 4
		glint.mesh = gm
		glint.material_override = glint_mat
		glint.position = Vector3(0.022 * side, 0.032, -0.06)
		eye.add_child(glint)
		_eyes.append(eye)


## Body colours: the translucent skin, the deep core and its glow.
func set_palette(body: Color, deep: Color, emission: Color) -> void:
	if _material != null:
		_material.set_shader_parameter("body_color", body)
		_material.set_shader_parameter("deep_color", Vector3(deep.r, deep.g, deep.b))
		_material.set_shader_parameter("emission_color", emission)


## Damage glow: colour and strength of the body's emission.
func set_emission(color: Color, energy: float) -> void:
	if _material != null:
		_material.set_shader_parameter("emission_color", color)
		_material.set_shader_parameter("emission_energy", energy)


## A hit from a world position: the side facing it dents in and wobbles.
func hit(from: Vector3, strength := 1.0) -> void:
	var dir := global_position + Vector3(0, CENTRE.y, 0) - from
	dir.y *= 0.3
	if dir.length_squared() < 0.0001:
		dir = Vector3.UP
	dir = dir.normalized()
	var basis := global_transform.basis.orthonormalized()
	for k in _dirs.size():
		var facing := -(basis * _dirs[k]).dot(dir)
		if facing > 0.0:
			_vel[k] += dir * facing * 3.2 * strength
		else:
			_vel[k] += dir * 0.6 * strength


## A hard landing: flatten and splash outwards a little extra.
func land(fall_speed: float) -> void:
	var k := clampf((fall_speed - 4.0) / 18.0, 0.0, 1.0)
	if k <= 0.0:
		return
	var basis := global_transform.basis.orthonormalized()
	for i in _dirs.size():
		var d := basis * _dirs[i]
		var flat := Vector3(d.x, 0.0, d.z)
		_vel[i] += Vector3(0.0, -3.4 * k * maxf(0.2, _dirs[i].y + 0.6), 0.0) + flat * 1.4 * k


func _physics_process(delta: float) -> void:
	if _player == null or delta <= 0.0 or not is_visible_in_tree():
		return
	_t += delta
	var v := _player.velocity
	var acc := (v - _prev_velocity) / delta
	_prev_velocity = v
	if acc.length() > 90.0:
		acc = acc.normalized() * 90.0
	var on_floor := _player.is_on_floor()
	_was_floor = on_floor

	var basis := global_transform.basis.orthonormalized()
	var floor_y := _player.global_position.y
	var centre_w := global_transform * CENTRE
	var top_squash := 0.0

	# Two substeps keep the stiff springs stable at 60 Hz.
	var dt := delta * 0.5
	for _s in 2:
		for k in _dirs.size():
			var local_dir := _dirs[k]
			var inertia := 0.45 + 0.55 * (local_dir.y * 0.5 + 0.5)
			var breath := Vector3(0.0, sin(_t * 2.1) * BREATH * maxf(local_dir.y, 0.0), 0.0)
			var a := (breath - _off[k]) * STIFFNESS - _vel[k] * DAMPING - acc * INERTIA * STIFFNESS * inertia
			_vel[k] += a * dt
			_off[k] += _vel[k] * dt

			if on_floor:
				# Nodes pushed below the floor flatten and spread to keep volume.
				var d := basis * local_dir
				var rest := centre_w + d * (RADIUS * (0.92 if local_dir.y < 0.0 else 1.0))
				var y := rest.y + _off[k].y
				if y < floor_y:
					var pen := floor_y - y
					_off[k].y += pen
					if _vel[k].y < 0.0:
						_vel[k].y = 0.0
					var flat := Vector3(d.x, 0.0, d.z)
					if flat.length_squared() > 0.0001:
						_off[k] += flat.normalized() * pen * 0.5

			if _off[k].length() > MAX_OFFSET:
				_off[k] = _off[k].normalized() * MAX_OFFSET
		# Squashed from above: the equator bulges.
		top_squash = maxf(0.0, -_off[2].y)
		for k in [0, 1, 4, 5]:
			var d := basis * _dirs[k]
			_off[k] += Vector3(d.x, 0.0, d.z) * top_squash * 0.04

	_push_offsets()
	_update_eyes(delta)


func _push_offsets() -> void:
	if _material == null:
		return
	var inv := global_transform.basis.orthonormalized().inverse() if is_inside_tree() else Basis.IDENTITY
	for k in _off.size():
		_material.set_shader_parameter(_OFF_NAMES[k], inv * _off[k])


## Same blend as the shader, on the CPU, for points that ride the surface.
func _disp(p: Vector3, local_off: PackedVector3Array) -> Vector3:
	var d := p - CENTRE
	var len := d.length()
	var n := d / maxf(len, 0.0001)
	var o := Vector3.ZERO
	var wsum := 0.0
	for k in _dirs.size():
		var w := maxf(n.dot(_dirs[k]), 0.0)
		w = w * w * w
		o += local_off[k] * w
		wsum += w
	return o / maxf(wsum, 0.0001) * clampf(len / RADIUS, 0.0, 1.25)


func _update_eyes(delta: float) -> void:
	var inv := global_transform.basis.orthonormalized().inverse()
	var local := PackedVector3Array()
	local.resize(_off.size())
	for k in _off.size():
		local[k] = inv * _off[k]
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink = 0.14
		_next_blink = randf_range(2.2, 5.5)
	_blink = maxf(0.0, _blink - delta)
	var lid := 0.12 if _blink > 0.0 else 1.0
	for i in _eyes.size():
		var rest: Vector3 = EYE_REST[i]
		_eyes[i].position = rest + _disp(rest, local)
		_eyes[i].scale = Vector3(1.0, lid, 1.0)

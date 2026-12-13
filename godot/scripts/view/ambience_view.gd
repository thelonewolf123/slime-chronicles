class_name AmbienceView
extends Node3D

## The world's background life, around the player:
##   - drifting motes in daylight, fireflies after dusk (both hide in rain)
##   - birdsong by day (a dawn chorus early on), an owl now and then at night
##   - the rain loop while the sim says it is raining
##   - the fight music while ordinary enemies are engaged nearby
## Presentation only: reads Game.state.time, the sim weather and enemy states.

const BOX := Vector3(44.0, 7.0, 44.0)
const COMBAT_RADIUS := 32.0
const COMBAT_RELEASE := 4.0   ## seconds of calm before the fight music lets go
const DAWN := 5.5
const DUSK := 19.5
const BIRDS := ["bird_a", "bird_b", "bird_c"]

var motes: GPUParticles3D
var fireflies: GPUParticles3D

var _rng := RandomNumberGenerator.new()
var _bird_timer := 2.0
var _owl_timer := 12.0
var _combat_poll := 0.0
var _calm_for := 0.0


func _ready() -> void:
	_rng.randomize()
	motes = _make_field("Motes", 80, 9.0, Color(1.0, 0.95, 0.78, 0.5), 0.05, 0.8)
	fireflies = _make_field("Fireflies", 60, 5.0, Color(0.78, 1.0, 0.45, 1.0), 0.1, 3.5)
	add_child(motes)
	add_child(fireflies)


func _exit_tree() -> void:
	Audio.set_rain(false)
	Audio.set_combat(false)


## A box of slow, wandering specks that fade in and out over their life.
func _make_field(node_name: String, amount: int, life: float, color: Color,
		size: float, glow: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = node_name
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.randomness = 0.5
	p.emitting = false
	p.visibility_aabb = AABB(-BOX * 0.5 - Vector3(0.0, 2.0, 0.0), BOX + Vector3(0.0, 4.0, 0.0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = BOX * 0.5
	pm.direction = Vector3(0.3, 0.4, 0.1)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.35
	pm.gravity = Vector3(0.0, 0.0, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_noise_speed_random = 0.4
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.set_color(1, Color(1, 1, 1, 0))
	ramp.add_point(0.2, Color(1, 1, 1, 1))
	ramp.add_point(0.45, Color(1, 1, 1, 0.35))
	ramp.add_point(0.65, Color(1, 1, 1, 1))
	ramp.add_point(0.85, Color(1, 1, 1, 0.8))
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	pm.color_ramp = tex
	p.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(color.r * glow, color.g * glow, color.b * glow, color.a)
	mat.albedo_texture = _dot_texture()
	quad.material = mat
	p.draw_pass_1 = quad
	return p


static var _dot: GradientTexture2D = null


static func _dot_texture() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.6))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 32
		_dot.height = 32
	return _dot


# --- state ---------------------------------------------------------------------

func hour() -> float:
	return fposmod(float(Game.state.get("time", 12.0)), 24.0)


func is_night() -> bool:
	var h := hour()
	return h >= DUSK or h < DAWN


func raining() -> bool:
	return Sim.world != null and WeatherSystem.raining(Sim.world)


func _anchor() -> Vector3:
	var player := Game.player as Node3D
	if player != null and is_instance_valid(player):
		return player.global_position
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera != null else Vector3.ZERO


func _process(delta: float) -> void:
	var at := _anchor()
	global_position = at + Vector3(0.0, BOX.y * 0.35, 0.0)

	var wet := raining()
	var night := is_night()
	_set_emitting(motes, not wet and not night)
	_set_emitting(fireflies, not wet and night)
	Audio.set_rain(wet)

	_tick_wildlife(delta, at, wet, night)

	_combat_poll -= delta
	if _combat_poll <= 0.0:
		_combat_poll = 0.5
		_tick_combat(0.5, at)


func _set_emitting(p: GPUParticles3D, on: bool) -> void:
	if p.emitting != on:
		p.emitting = on


# --- wildlife ------------------------------------------------------------------

func _tick_wildlife(delta: float, at: Vector3, wet: bool, night: bool) -> void:
	if wet:
		return
	if not night:
		_bird_timer -= delta
		if _bird_timer <= 0.0:
			var h := hour()
			var chorus := h >= DAWN and h < 8.5
			_bird_timer = _rng.randf_range(2.5, 6.0) if chorus else _rng.randf_range(6.0, 14.0)
			Audio.play_ambient(BIRDS[_rng.randi() % BIRDS.size()], _around(at, 12.0, 30.0, 5.0, 10.0))
	else:
		_owl_timer -= delta
		if _owl_timer <= 0.0:
			_owl_timer = _rng.randf_range(16.0, 34.0)
			Audio.play_ambient("owl", _around(at, 20.0, 40.0, 4.0, 9.0), 0.05)


func _around(at: Vector3, near: float, far: float, low: float, high: float) -> Vector3:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(near, far)
	return at + Vector3(cos(a) * r, _rng.randf_range(low, high), sin(a) * r)


# --- fight music ---------------------------------------------------------------

## True when a non-boss enemy within COMBAT_RADIUS is alert to, or fighting, us.
func enemies_engaged(at: Vector3) -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		var n := e as Node3D
		if n == null or not is_instance_valid(n):
			continue
		if bool(n.get("is_boss")):
			continue
		if n.global_position.distance_to(at) > COMBAT_RADIUS:
			continue
		if n.has_method("_is_engaged") and bool(n.call("_is_engaged")):
			return true
	return false


func _tick_combat(step: float, at: Vector3) -> void:
	if enemies_engaged(at):
		_calm_for = 0.0
		Audio.set_combat(true)
		return
	_calm_for += step
	if _calm_for >= COMBAT_RELEASE:
		Audio.set_combat(false)

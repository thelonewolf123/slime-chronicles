class_name WeatherView
extends Node3D

## Rain around the camera while the sim says it is raining. The particle box
## follows the camera, so the cost is fixed no matter where the player is.

const BOX := Vector3(30.0, 14.0, 30.0)

var _rain: GPUParticles3D


func _ready() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = 1800
	_rain.lifetime = 1.2
	_rain.preprocess = 1.0
	_rain.visibility_aabb = AABB(-BOX * 0.5 - Vector3(0, 10, 0), BOX + Vector3(0, 20, 0))
	_rain.emitting = false
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(BOX.x * 0.5, 0.5, BOX.z * 0.5)
	process.direction = Vector3(0.08, -1.0, 0.0)
	process.spread = 2.0
	process.initial_velocity_min = 14.0
	process.initial_velocity_max = 17.0
	process.gravity = Vector3(0.0, -9.8, 0.0)
	_rain.process_material = process
	var streak := QuadMesh.new()
	streak.size = Vector2(0.02, 0.45)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.75, 0.82, 0.9, 0.35)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	streak.material = mat
	_rain.draw_pass_1 = streak
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)


func raining() -> bool:
	return Sim.world != null and WeatherSystem.raining(Sim.world)


func _process(_delta: float) -> void:
	var on := raining()
	if _rain.emitting != on:
		_rain.emitting = on
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		global_position = camera.global_position + Vector3(0.0, BOX.y * 0.5, 0.0)

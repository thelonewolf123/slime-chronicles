class_name CameraRig
extends Node3D
## Third-person orbit camera built entirely in code: a SpringArm3D keeps the
## view out of walls, and yaw/pitch are driven by the mouse or the right stick.

const MIN_PITCH := -1.2
const MAX_PITCH := 0.45
const FOLLOW_HEIGHT := 1.1
const FOLLOW_RATE := 14.0
const LOCK_RATE := 8.0

var target: Node3D = null
var lock_target: Node3D = null
## During a story scene: who the camera frames (Events.scene_focus).
var focus: Node3D = null
var yaw := 0.0
var pitch := -0.35

var spring: SpringArm3D = null
var camera: Camera3D = null

var _shake := 0.0
var _snapped := false


func _ready() -> void:
	# The rig follows the already-interpolated player in _process.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	spring = SpringArm3D.new()
	spring.name = "SpringArm"
	spring.spring_length = 6.5
	spring.collision_mask = 1
	spring.margin = 0.3
	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	spring.shape = sphere
	add_child(spring)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 62.0
	camera.near = 0.05
	camera.far = 900.0
	camera.current = true
	spring.add_child(camera)

	rotation = Vector3(pitch, yaw, 0.0)
	Events.scene_focus.connect(func(node: Node3D) -> void: focus = node)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return

	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		yaw -= motion.relative.x * Inputs.mouse_sensitivity
		pitch = clampf(pitch - motion.relative.y * Inputs.mouse_sensitivity, MIN_PITCH, MAX_PITCH)


var _idle_look := 0.0


func _process(delta: float) -> void:
	var look := Inputs.stick_look(delta)
	yaw += look.x
	pitch = clampf(pitch - look.y, MIN_PITCH, MAX_PITCH)
	_auto_follow(delta)

	_frame_scene(delta)

	if lock_target != null and is_instance_valid(lock_target):
		var to_target := lock_target.global_position - global_position
		if to_target.length_squared() > 0.0001:
			var want_yaw := atan2(-to_target.x, -to_target.z)
			yaw = lerp_angle(yaw, want_yaw, 1.0 - exp(-LOCK_RATE * delta))
		pitch = lerpf(pitch, -0.3, 1.0 - exp(-LOCK_RATE * delta))

	if target != null and is_instance_valid(target):
		var want := target.global_position + Vector3(0.0, FOLLOW_HEIGHT, 0.0)
		if _snapped:
			global_position = global_position.lerp(want, 1.0 - exp(-FOLLOW_RATE * delta))
		else:
			global_position = want
			_snapped = true

	rotation = Vector3(pitch, yaw, 0.0)
	_update_shake(delta)


const SCENE_RATE := 3.0
const SCENE_LENGTH := 4.6     ## closer than play (6.5) for conversations
const SCENE_SIDE := 0.42      ## radians off the line of sight: over the shoulder


## Story scenes: swing round behind Ethan's shoulder to frame whoever is
## speaking, pull in a little, and look up at anything big. Released (and the
## arm eased back) when the scene ends.
func _frame_scene(delta: float) -> void:
	var length := 6.5
	if focus != null and is_instance_valid(focus) and target != null and is_instance_valid(target):
		var to := focus.global_position - target.global_position
		to.y = 0.0
		var dist := to.length()
		if dist > 0.3:
			var k := 1.0 - exp(-SCENE_RATE * delta)
			yaw = lerp_angle(yaw, atan2(-to.x, -to.z) + SCENE_SIDE, k)
			# Look up at a creature that towers over Ethan (the boss).
			var tall := 0.0
			if focus is Enemy:
				tall = clampf(float((focus as Enemy).model_height) / maxf(dist, 1.0), 0.0, 0.5)
			pitch = lerpf(pitch, -0.14 + tall * 0.6, k)
			length = clampf(dist * 0.8 + 2.4, 3.6, SCENE_LENGTH) if not (focus is Enemy) else 6.5
	elif focus != null and not is_instance_valid(focus):
		focus = null
	if spring != null:
		spring.spring_length = lerpf(spring.spring_length, length, 1.0 - exp(-4.0 * delta))


## On a controller, when the player is running and has left the right stick
## alone for a moment, swing gently in behind the direction of travel (never
## when running towards the camera) and ease the pitch back to the default.
func _auto_follow(delta: float) -> void:
	if Inputs.mode != "gamepad" or (lock_target != null and is_instance_valid(lock_target)):
		_idle_look = 0.0
		return
	if Inputs.is_looking():
		_idle_look = 0.0
		return
	_idle_look += delta
	if _idle_look < 0.7 or target == null or not (target is CharacterBody3D):
		return
	var v := (target as CharacterBody3D).velocity
	var flat := Vector2(v.x, v.z)
	if flat.length() < 2.0:
		return
	var want := atan2(-v.x, -v.z)
	var diff := angle_difference(yaw, want)
	if absf(diff) > deg_to_rad(115.0):
		return
	var rate := 0.9 * clampf(flat.length() / 7.5, 0.3, 1.5)
	yaw = lerp_angle(yaw, want, 1.0 - exp(-rate * delta))
	pitch = lerpf(pitch, -0.32, 1.0 - exp(-0.8 * delta))


## Camera-relative ground direction pointing "into" the screen.
func forward_flat() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()


## Camera-relative ground direction pointing to the right of the screen.
func right_flat() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw)).normalized()


## Kick the view; strength is in metres of camera offset (decays quickly).
## Respects the "Camera shake" setting.
func shake(strength: float) -> void:
	if not bool(Game.state.get("settings", {}).get("shake", true)):
		return
	_shake = maxf(_shake, strength)


func _update_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake > 0.001:
		_shake = maxf(0.0, _shake - delta * 1.8)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake * 0.25
		camera.v_offset = randf_range(-1.0, 1.0) * _shake * 0.25
	else:
		_shake = 0.0
		camera.h_offset = move_toward(camera.h_offset, 0.0, delta * 2.0)
		camera.v_offset = move_toward(camera.v_offset, 0.0, delta * 2.0)

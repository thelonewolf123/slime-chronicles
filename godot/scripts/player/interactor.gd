class_name Interactor
extends Node
## Player-side use detector. Each physics frame it scores nearby Interactables
## by distance, facing and priority, requiring a clear line of sight. It also
## owns the "[F] Talk" hint and the hold-to-use progress.

const MAX_VERTICAL := 2.0
const FACING_LIMIT := 75.0 * PI / 180.0
const ANGLE_WEIGHT := 1.5
const PRIORITY_WEIGHT := 10.0

var current: Interactable = null
var hold_progress: float = 0.0

var player: Player = null

var _hold_armed := true
var _hint_text := ""


func _ready() -> void:
	_resolve_player()
	Events.input_mode_changed.connect(_on_input_mode_changed)


func _exit_tree() -> void:
	if _hint_text != "":
		_hint_text = ""
		Events.interact_hint.emit("")


func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		_resolve_player()
	if player == null:
		return

	if player.input_locked:
		hold_progress = 0.0
		_hold_armed = true
		_set_current(null)
		return

	var origin := player.global_position
	var facing := _player_facing()
	var best: Interactable = null
	var best_score := INF
	for node in get_tree().get_nodes_in_group("interactables"):
		var target := node as Interactable
		if target == null:
			continue
		var score := _evaluate(target, origin, facing)
		if score < best_score:
			best_score = score
			best = target

	_set_current(best)
	_handle_input(delta, origin, facing)


func _resolve_player() -> void:
	var parent := get_parent()
	if parent is Player:
		player = parent as Player
	elif Game.player is Player:
		player = Game.player as Player
	else:
		player = null


func _player_facing() -> Vector3:
	var facing := Vector3.FORWARD
	if player != null and player.body != null and is_instance_valid(player.body):
		facing = -player.body.global_transform.basis.z
	elif player != null:
		facing = -player.global_transform.basis.z
	facing.y = 0.0
	if facing.length_squared() < 0.0001:
		return Vector3.FORWARD
	return facing.normalized()


## Returns the target's score, or INF when it is not usable right now.
func _evaluate(target: Interactable, origin: Vector3, facing: Vector3) -> float:
	if target == null or not is_instance_valid(target):
		return INF
	if not target.is_inside_tree() or not target.enabled or not target.is_visible_in_tree():
		return INF

	var delta := target.global_position - origin
	var flat := Vector3(delta.x, 0.0, delta.z)
	var distance := flat.length()
	if distance > target.radius:
		return INF
	if absf(delta.y) >= MAX_VERTICAL:
		return INF

	var direction := facing
	if distance > 0.001:
		direction = flat / distance
	var angle := facing.angle_to(direction)
	if target.require_facing and distance >= 1.0 and angle >= FACING_LIMIT:
		return INF

	if not _line_of_sight(target, origin):
		return INF

	return distance + angle * ANGLE_WEIGHT - float(target.priority) * PRIORITY_WEIGHT


func _line_of_sight(target: Interactable, origin: Vector3) -> bool:
	if player == null:
		return false
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return false

	var from := origin + Vector3(0.0, 0.5, 0.0)
	var to := target.global_position + Vector3(0.0, 0.8, 0.0)
	var exclude: Array[RID] = [player.get_rid()]
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return true

	var collider = hit.get("collider")
	return collider == target or collider == target.get_parent()


func _set_current(target: Interactable) -> void:
	if target != null and not is_instance_valid(target):
		target = null

	var changed := false
	if current != null and not is_instance_valid(current):
		current = null
		changed = true
	if target != current:
		current = target
		hold_progress = 0.0
		_hold_armed = true
		changed = true

	if changed:
		_emit_hint()


func _emit_hint(force := false) -> void:
	var text := ""
	if current != null and is_instance_valid(current):
		text = Inputs.prompt("interact", current.prompt_text)
	if not force and text == _hint_text:
		return
	_hint_text = text
	Events.interact_hint.emit(text)


func _handle_input(delta: float, origin: Vector3, facing: Vector3) -> void:
	if current == null:
		hold_progress = 0.0
		_hold_armed = true
		return

	# Re-validate on the exact frame we might interact.
	if _evaluate(current, origin, facing) == INF:
		_set_current(null)
		return

	if current.hold_time <= 0.0:
		hold_progress = 0.0
		if Input.is_action_just_pressed("interact"):
			_fire(origin, facing)
		return

	if not Input.is_action_pressed("interact"):
		hold_progress = 0.0
		_hold_armed = true
		return
	if Input.is_action_just_pressed("interact"):
		_hold_armed = true
		hold_progress = 0.0
	if not _hold_armed:
		return

	hold_progress = minf(1.0, hold_progress + delta / maxf(current.hold_time, 0.0001))
	if hold_progress >= 1.0:
		_hold_armed = false
		_fire(origin, facing)


func _fire(origin: Vector3, facing: Vector3) -> void:
	if current == null or not is_instance_valid(current):
		return
	if _evaluate(current, origin, facing) == INF:
		_set_current(null)
		return
	current.interact(player)


func _on_input_mode_changed(_mode: String, _family: String) -> void:
	_emit_hint(true)

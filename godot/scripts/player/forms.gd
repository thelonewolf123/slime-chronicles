class_name Forms
extends Node
## Shape-shifting for the slime. Lives under the Player as "Forms": owns which
## shape is worn, its essence pool, its attacks and its collision/visual swap.
## Slime is the fallback shape and never costs essence.

const SKILL_ESSENCE := 15.0
const ARCH_HEIGHT := 2.5

## Rules (filled from Data.raw.form_rules in _ready).
var _switch_time := 0.6
var _switch_cooldown := 3.0
var _essence_max := 100.0
var _drain := 4.0
var _regen := 8.0
var _overheat := 20.0

var player: Player = null

## Multiplier on incoming damage while a shape is worn (1.0 = slime).
var damage_taken_mult := 1.0

var _form := "slime"
var _essence: Dictionary = {}   ## form id -> current essence
var _lockout: Dictionary = {}   ## form id -> seconds until usable again

var _switch_cool := 0.0
var _morph := 0.0
var _attack_cool := 0.0
var _skill_cool := 0.0
var _anim_lock := 0.0
var _model: CreatureModel = null
var _morph_tween: Tween = null

## Charge skill state.
var _charge_left := 0.0
var _charge_speed := 0.0
var _charge_damage := 0.0
var _charge_dir := Vector3.FORWARD
var _charge_hit: Array[int] = []


func _ready() -> void:
	player = get_parent() as Player
	var rules: Dictionary = Data.raw.get("form_rules", {})
	_switch_time = _rule(rules, "switch_time", _switch_time)
	_switch_cooldown = _rule(rules, "cooldown", _switch_cooldown)
	_essence_max = _rule(rules, "essence_max", _essence_max)
	_drain = _rule(rules, "essence_drain", _drain)
	_regen = _rule(rules, "essence_regen", _regen)
	_overheat = _rule(rules, "overheat", _overheat)

	_init_essence()
	Events.player_damaged.connect(_on_player_damaged)

	var saved := String(Game.state.get("form", "slime"))
	if saved != "slime" and _unlocked().has(saved) and lockout(saved) <= 0.0:
		_apply(saved, true)
	else:
		_apply("slime", true)


func _exit_tree() -> void:
	if Events.player_damaged.is_connected(_on_player_damaged):
		Events.player_damaged.disconnect(_on_player_damaged)


func _init_essence() -> void:
	var raw_forms: Dictionary = Data.raw.get("forms", {})
	for id in raw_forms.keys():
		var key := String(id)
		if key == "slime":
			continue
		if not _essence.has(key):
			_essence[key] = _essence_max


func _rule(rules: Dictionary, key: String, fallback: float) -> float:
	if rules.has(key):
		return float(rules[key])
	return fallback


# --- queries ----------------------------------------------------------------

func current() -> String:
	return _form


func is_slime() -> bool:
	return _form == "slime"


func is_morphing() -> bool:
	return _morph > 0.0


## Essence left for a form (slime is always full).
func essence(form_id: String) -> float:
	if form_id == "slime":
		return _essence_max
	return float(_essence.get(form_id, _essence_max))


## Seconds until a spent form becomes usable again.
func lockout(form_id: String) -> float:
	return float(_lockout.get(form_id, 0.0))


## Switch cooldown, for the HUD.
func cooldown_left() -> float:
	return _switch_cool


# --- loop -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return

	_tick(delta)

	if _morph > 0.0:
		return
	if player.input_locked or _is_dead():
		return

	if _charge_left > 0.0:
		_tick_charge(delta)
		return

	if Input.is_action_just_pressed("form_cycle"):
		_cycle()

	if _form == "slime":
		return
	if Input.is_action_just_pressed("attack") and _attack_cool <= 0.0:
		_form_attack()
	if Input.is_action_just_pressed("skill") and _skill_cool <= 0.0:
		_form_skill()


func _process(delta: float) -> void:
	_animate(delta)


func _tick(delta: float) -> void:
	_switch_cool = maxf(0.0, _switch_cool - delta)
	_attack_cool = maxf(0.0, _attack_cool - delta)
	_skill_cool = maxf(0.0, _skill_cool - delta)
	_anim_lock = maxf(0.0, _anim_lock - delta)

	for id in _lockout.keys():
		_lockout[id] = maxf(0.0, float(_lockout[id]) - delta)

	if _morph > 0.0:
		_morph = maxf(0.0, _morph - delta)
		if _morph <= 0.0:
			player.move_speed = _speed_of(_form)

	# Worn shapes burn essence; all the others refill.
	if _form != "slime":
		_essence[_form] = maxf(0.0, essence(_form) - _drain * delta)
		if essence(_form) <= 0.0:
			_exhaust()

	for id in _essence.keys():
		if String(id) == _form:
			continue
		if lockout(String(id)) > 0.0:
			continue
		_essence[id] = minf(_essence_max, float(_essence[id]) + _regen * delta)


func _animate(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if _model == null or not is_instance_valid(_model):
		return

	# Models are authored facing +Z; the slime Body faces -Z.
	var yaw := 0.0
	if player.body != null and is_instance_valid(player.body):
		yaw = player.body.rotation.y
	_model.rotation.y = yaw + PI

	if _anim_lock > 0.0:
		return

	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	if not player.is_on_floor():
		_model.play(["Idle", "Walk"], 0.2, 1.0)
	elif speed < 1.0:
		_model.play("Idle")
	elif speed > player.move_speed * 0.75:
		_model.play(["Gallop", "Run", "Walk"], 0.15, 1.0)
	else:
		_model.play(["Run", "Walk", "Idle"], 0.2, 1.0)


func _is_dead() -> bool:
	return float(Game.state.get("hp", 1.0)) <= 0.0


# --- switching --------------------------------------------------------------

## Unlocked shapes in Data.raw.forms order, slime always included.
func _unlocked() -> Array[String]:
	var out: Array[String] = []
	var raw_forms: Dictionary = Data.raw.get("forms", {})
	var have: Array = Game.state.get("forms", ["slime"])
	for id in raw_forms.keys():
		var key := String(id)
		if key == "slime" or have.has(key):
			out.append(key)
	if not out.has("slime"):
		out.push_front("slime")
	return out


func _cycle() -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.input_locked or _is_dead():
		return
	if _morph > 0.0 or _switch_cool > 0.0:
		return
	if not player.is_on_floor():
		Events.toast.emit("Can't change shape mid-air")
		return

	var list := _unlocked()
	if list.size() <= 1:
		return
	var at := list.find(_form)
	for step in range(1, list.size()):
		var id := list[(at + step) % list.size()]
		if id == _form:
			continue
		if lockout(id) > 0.0:
			continue
		_apply(id, false)
		return


func _apply(id: String, instant: bool) -> void:
	if player == null or not is_instance_valid(player):
		return
	if id == _form and not instant:
		return

	var f := Data.form(id)
	if f.is_empty():
		id = "slime"
		f = Data.form(id)

	_form = id
	Game.state.form = id
	damage_taken_mult = float(f.get("damage_taken", 1.0))

	_clear_model()
	if id == "slime":
		if player.body != null and is_instance_valid(player.body):
			player.body.visible = true
	else:
		if player.body != null and is_instance_valid(player.body):
			player.body.visible = false
		_build_model(f)

	player.move_speed = _speed_of(id)
	player.jump_velocity = _jump_of(id)
	_fit_collision(f, id)
	# Pull the camera back for big shapes so they never fill the screen.
	var rig = player.camera_rig
	if rig != null and is_instance_valid(rig) and rig.spring != null:
		var h := float(f.get("height", 1.1)) if id != "slime" else 1.1
		var tw := create_tween()
		tw.tween_property(rig.spring, "spring_length", 6.5 * maxf(1.0, h / 1.4), 0.5).set_trans(Tween.TRANS_SINE)

	if instant:
		_switch_cool = 0.0
		_morph = 0.0
		if _model != null:
			_model.scale = Vector3.ONE
	else:
		_switch_cool = _switch_cooldown
		_morph = _switch_time
		# Morphs are sluggish; the full speed comes back when the tween ends.
		player.move_speed = _speed_of(id) * 0.5
		_squash()

	Events.form_changed.emit(id)


func _speed_of(id: String) -> float:
	if id == "slime":
		return Player.DEFAULT_MOVE_SPEED
	var f := Data.form(id)
	if f.has("speed"):
		return float(f["speed"])
	return Player.DEFAULT_MOVE_SPEED


func _jump_of(id: String) -> float:
	if id == "slime":
		return Player.DEFAULT_JUMP_VELOCITY
	var f := Data.form(id)
	if f.has("jump"):
		return float(f["jump"])
	return Player.DEFAULT_JUMP_VELOCITY


func _build_model(f: Dictionary) -> void:
	var path := String(f.get("model", ""))
	if path == "":
		return
	_model = CreatureModel.new()
	_model.name = "Model"
	player.add_child(_model)
	var tint: Dictionary = f.get("tint", {})
	_model.setup(path, float(f.get("height", 1.5)), tint)


func _clear_model() -> void:
	if _model != null and is_instance_valid(_model):
		_model.queue_free()
	_model = null


func _fit_collision(f: Dictionary, id: String) -> void:
	var col := player.get_node_or_null("Collision") as CollisionShape3D
	if col == null:
		return
	var sphere := col.shape as SphereShape3D
	if sphere == null:
		return

	var radius := Player.COLLISION_RADIUS
	if id != "slime":
		radius = clampf(float(f.get("height", 1.5)) * 0.3, 0.55, 1.1)
	sphere.radius = radius
	# Keep the sphere resting on the ground.
	col.position = Vector3(0.0, radius, 0.0)


func _squash() -> void:
	if _morph_tween != null and _morph_tween.is_valid():
		_morph_tween.kill()
	var node: Node3D = _model
	if node == null and player.body != null:
		node = player.body
	if node == null:
		return
	node.scale = Vector3(0.45, 1.65, 0.45)
	_morph_tween = create_tween()
	_morph_tween.tween_property(node, "scale", Vector3.ONE, _switch_time) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Essence ran out: snap back to slime and lock the shape away for a while.
func _exhaust() -> void:
	var id := _form
	if id == "slime":
		return
	var spent := String(Data.form(id).get("name", id))
	_lockout[id] = _overheat
	_apply("slime", true)
	Events.toast.emit("%s is spent: %ds" % [spent, int(round(_overheat))])


# --- form attacks -----------------------------------------------------------

func _form_attack() -> void:
	var a: Dictionary = Data.form(_form).get("attack", {})
	if a.is_empty():
		return
	_attack_cool = float(a.get("cooldown", 0.5))
	_anim_lock = 0.45
	if _model != null and is_instance_valid(_model):
		_model.play_once("Attack", "Idle")

	if String(a.get("kind", "melee")) == "melee":
		_melee(a)
		if player.camera_rig != null and is_instance_valid(player.camera_rig):
			player.camera_rig.shake(0.25)
		Events.sfx.emit("enemy_attack", player.global_position)


func _melee(a: Dictionary) -> void:
	var reach := float(a.get("range", 3.0))
	var half_arc := deg_to_rad(float(a.get("arc", 80.0)) * 0.5)
	var damage := float(a.get("damage", 20.0))
	var fwd := player.facing()

	for node in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("villagers"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e) or not node.has_method("take_hit"):
			continue
		var to := e.global_position - player.global_position
		to.y = 0.0
		var dist := to.length()
		if dist > reach:
			continue
		if dist > 0.001 and fwd.dot(to.normalized()) < cos(half_arc):
			continue
		node.call("take_hit", damage, "physical", player.global_position)


func _form_skill() -> void:
	var s: Dictionary = Data.form(_form).get("skill", {})
	if s.is_empty():
		return

	match String(s.get("kind", "nova")):
		"nova":
			if not _spend_skill():
				return
			_nova(s)
		"pounce":
			var target := _pounce_target(s)
			if target == null:
				return
			if not _spend_skill():
				return
			_pounce(target, s)
		"charge":
			if not _spend_skill():
				return
			_start_charge(s)


func _spend_skill() -> bool:
	if essence(_form) < SKILL_ESSENCE:
		Events.toast.emit("Not enough essence")
		return false
	_essence[_form] = essence(_form) - SKILL_ESSENCE
	_anim_lock = 0.5
	if _model != null and is_instance_valid(_model):
		_model.play_once("Attack", "Idle")
	return true


func _nova(s: Dictionary) -> void:
	var radius := float(s.get("radius", 8.0))
	var damage := float(s.get("damage", 60.0))
	var at := player.global_position

	for node in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("villagers"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e) or not node.has_method("take_hit"):
			continue
		var flat := Vector3(e.global_position.x - at.x, 0.0, e.global_position.z - at.z)
		if flat.length() <= radius:
			node.call("take_hit", damage, "physical", at)

	if player.camera_rig != null and is_instance_valid(player.camera_rig):
		player.camera_rig.shake(0.6)
	Events.sfx.emit("quake", at)


## Nearest enemy inside `range` and a 40 degree cone ahead.
func _pounce_target(s: Dictionary) -> Node3D:
	var reach := float(s.get("range", 16.0))
	var fwd := player.facing()
	var cone := cos(deg_to_rad(20.0))
	var best: Node3D = null
	var best_dist := reach

	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e) or not node.has_method("take_hit"):
			continue
		var to := e.global_position - player.global_position
		to.y = 0.0
		var dist := to.length()
		if dist > reach or dist < 0.001:
			continue
		if fwd.dot(to / dist) < cone:
			continue
		if dist < best_dist:
			best_dist = dist
			best = e
	return best


func _pounce(target: Node3D, s: Dictionary) -> void:
	var damage := float(s.get("damage", 60.0))
	player.velocity = Vector3.ZERO

	var start := player.global_position
	var to_target := target.global_position - start
	to_target.y = 0.0
	var dir := player.facing()
	if to_target.length_squared() > 0.001:
		dir = to_target.normalized()
	var end := target.global_position - dir * 1.2
	end.y = Game.height_at(end.x, end.z)
	var peak := maxf(start.y, end.y) + ARCH_HEIGHT

	var t := create_tween()
	t.tween_method(_pounce_step.bind(start, end, peak), 0.0, 1.0, 0.3) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await t.finished

	if player == null or not is_instance_valid(player):
		return
	if target != null and is_instance_valid(target) and target.has_method("take_hit"):
		target.call("take_hit", damage, "physical", player.global_position)
	Events.sfx.emit("enemy_attack", end)


func _pounce_step(k: float, start: Vector3, end: Vector3, peak: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var p := start.lerp(end, k)
	p.y = lerpf(start.y, end.y, k) + sin(k * PI) * (peak - maxf(start.y, end.y))
	player.global_position = p


func _start_charge(s: Dictionary) -> void:
	_charge_dir = player.facing()
	if _charge_dir.length_squared() < 0.001:
		_charge_dir = Vector3.FORWARD
	_charge_speed = float(s.get("speed", 26.0))
	_charge_left = float(s.get("time", 0.7))
	_charge_damage = float(s.get("damage", 60.0))
	_charge_hit.clear()
	Events.sfx.emit("dash", player.global_position)


func _tick_charge(delta: float) -> void:
	# Slide with collision so walls stop the rampage.
	player.velocity = Vector3.ZERO
	var hit := player.move_and_collide(_charge_dir * _charge_speed * delta)
	if hit != null:
		_charge_hit_node(hit.get_collider())

	var at := player.global_position
	for node in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("villagers"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e):
			continue
		var flat := Vector3(e.global_position.x - at.x, 0.0, e.global_position.z - at.z)
		if flat.length() <= 1.6:
			_charge_hit_node(node)

	_charge_left = maxf(0.0, _charge_left - delta)


func _charge_hit_node(node: Object) -> void:
	if node == null or not is_instance_valid(node):
		return
	var n := node as Node
	if n == null or not (n.is_in_group("enemies") or n.is_in_group("villagers")) or not n.has_method("take_hit"):
		return
	var key := int(n.get_instance_id())
	if _charge_hit.has(key):
		return
	_charge_hit.append(key)
	n.call("take_hit", _charge_damage, "physical", player.global_position)


# --- damage ----------------------------------------------------------------

## Game.damage has already subtracted the full amount; undo the difference so
## the worn shape's multiplier is what actually lands.
func _on_player_damaged(amount: float) -> void:
	if amount <= 0.0:
		return
	if damage_taken_mult < 1.0:
		Game.heal(amount * (1.0 - damage_taken_mult))
	elif damage_taken_mult > 1.0:
		var hp := float(Game.state.get("hp", 0.0))
		Game.state.hp = maxf(0.0, hp - amount * (damage_taken_mult - 1.0))

class_name Enemy
extends CharacterBody3D
## Fair, readable monster with data-driven archetypes.
##
## Perception is deliberately generous only up close: it sees the player inside
## a 130 degree cone with line of sight, or anything within 5 m regardless.
## It announces itself with an ALERT beat, telegraphs every swing with a
## WINDUP, and only two enemies may lunge at the player at a time.
##
## Archetypes (from Data.enemy(kind).archetype) change the attack:
## pack (melee + howl + flank), charger (straight rush + stun), brute (slam
## ring), caster (bolt + blink) and thief (raids the camp stores and runs off
## with food). Bosses use their `base` archetype and gain phases and summons.
## `dormant` creatures stand and watch (a boss listening to its intro).

enum State {
	IDLE,
	PATROL,
	ALERT,
	CHASE,
	WINDUP,
	ATTACK,
	RECOVER,
	HURT,
	FLEE,
	RETURN,
	CHARGE_WINDUP,
	CHARGING,
	STUNNED,
	SLAM,
	CAST,
	ROAR,
	DEAD
}

const GRAVITY := 24.0
const BRAKE := 28.0
const KNOCKBACK := 5.0
const AVOID_DISTANCE := 2.5
const AVOID_ANGLE := 30.0

const CLOSE_RANGE := 5.0
const HALF_FOV_DOT := 0.4226  # cos(65 deg) -> a 130 degree forward cone
const LOSE_TIME := 4.0
const LEASH := 45.0
const ENGAGED_SIGHT := 55.0   ## tracking range once fighting (Aqua Bolt reaches ~51 m)

const ALERT_TIME := 0.5
const WINDUP_TIME := 0.45
const ATTACK_TIME := 0.2
const HIT_TIME := 0.15
const RECOVER_TIME := 0.8
const HURT_TIME := 0.25
const FLEE_TIME := 4.0
const LUNGE_SPEED := 4.0

const PATROL_RADIUS := 10.0
const PATROL_SPEED_MULT := 0.35
const FLEE_SPEED_MULT := 1.1
const CIRCLE_RADIUS := 4.5

const MAX_ATTACKERS := 2
const DROP_PATH := "res://scripts/core/devourable.gd"
const ENEMY_PATH := "res://scripts/enemy/enemy.gd"
const HP_BAR_WIDTH := 1.0
const HP_BAR_HEIGHT := 0.1
const HP_BAR_LINGER := 4.0

## Path following.
const NAV_INTERVAL := 0.6
const NAV_DIRECT_DIST := 8.0
const NAV_REACH := 1.2

## Performance culling.
const FAR_SKIP_DIST := 90.0
const FAR_HIDE_DIST := 140.0
const FAR_GRAVITY_EVERY := 4

## pack
const HOWL_ALERT_RADIUS := 25.0

## charger
const CHARGE_MIN := 6.0
const CHARGE_MAX := 16.0
const CHARGE_WINDUP_TIME := 0.8
const CHARGE_SPEED := 15.0
const CHARGE_TIME := 1.1
const CHARGE_HIT_RADIUS := 1.4
const CHARGE_COOLDOWN := 3.0
const STUN_TIME := 1.6
const STUN_DAMAGE_MULT := 1.5

## brute
const SLAM_WINDUP_TIME := 1.0
const SLAM_RADIUS := 4.0
const SLAM_COOLDOWN := 2.5

## caster
const CAST_MIN_RANGE := 8.0
const CAST_MAX_RANGE := 13.0
const CAST_BACKOFF := 6.0
const CAST_INTERVAL := 2.2
const CAST_WINDUP_TIME := 0.7
const BOLT_SPEED := 18.0
const BLINK_RANGE := 4.0
const BLINK_DISTANCE := 6.0
const BLINK_COOLDOWN := 6.0

## boss
const BOSS_SIGHT := 40.0
const BOSS_PHASE_1 := 0.66
const BOSS_PHASE_2 := 0.33
const BOSS_ROAR_TIME := 1.2
const BOSS_ATTACK_SPEED := 0.85

## Enemies currently allowed to wind up or swing. Shared by every instance.
static var attackers: Array = []

var kind := "wolf"
var display_name := "Fang Wolf"
var model_path := "res://assets/models/characters/thornwolf.glb"
var model_height := 1.3
var tint: Dictionary = {}

var max_hp := 60.0
var damage := 12.0
var speed := 6.5
var attack_range := 2.0
var sight := 18.0
## A villager this beast is hunting instead of Ethan (see _look_for_prey).
var prey: Node3D = null
var _prey_scan := 0.0
const PREY_LEASH := 30.0

var weakness := ""  ## element that deals x1.5
var resist := ""    ## element that deals x0.5

var home: Vector3 = Vector3.ZERO
var drops := "beast_core"  ## devourable kind dropped on death ("" for none)
var flee_below := 0.0      ## hp fraction that triggers FLEE (0 = never)

## Data-driven behaviour.
var archetype := "pack"
var is_boss := false
var dormant := false   ## stands still, facing the player, until woken (Story)
var adds := ""   ## enemy kind summoned by a boss
var base := ""   ## archetype a boss fights like

var _state: int = -1
var state: String:  ## readable state name, for debugging and tests
	get: return State.keys()[_state] if _state >= 0 else "NONE"
var hp: float:
	get: return _hp
var _time_in_state := 0.0
var _hp := 0.0

var _model: CreatureModel = null
var _hp_bar: Node3D = null
var _hp_fill: MeshInstance3D = null
var _hp_fill_mat: StandardMaterial3D = null
var _hp_bar_timer := 0.0
var _telegraph: Tween = null

var _seen_time := 0.0
var _idle_timer := 0.0
var _patrol_timer := 0.0
var _patrol_point := Vector3.ZERO

var _has_token := false
var _attack_dir := Vector3.FORWARD
var _hit_done := false

## Pathing.
var _path := PackedVector3Array()
var _path_index := 0
var _nav_timer := 0.0

## Cooldowns.
var _charge_cd := 0.0
var _slam_cd := 0.0
var _cast_cd := 0.0
var _blink_cd := 0.0
var _invuln_timer := 0.0

## Boss phase state.
var _phase := 0
var _boss_awoken := false
var _speed_mult := 1.0
var _cooldown_mult := 1.0

## Archetype visuals / helpers.
var _charge_dir := Vector3.FORWARD
var _charge_light: OmniLight3D = null
var _charge_tween: Tween = null
var _cast_orb: MeshInstance3D = null
var _cast_tween: Tween = null
var _slam_ring: MeshInstance3D = null
var _slam_tween: Tween = null

## Far culling.
var _far_tick := 0

# thief
const THIEF_GRAB_RANGE := 3.0
const THIEF_FIGHT_RANGE := 5.0
var _loot := false
static var _theft_toast_at := -100.0


## Call before add_child. Missing fields keep their defaults.
func configure(kind_id: String) -> void:
	if kind_id != "":
		kind = kind_id

	var d := Data.enemy(kind)
	if d.is_empty():
		return

	if d.has("name"):
		display_name = String(d["name"])
	if d.has("model"):
		model_path = String(d["model"])
	if d.has("height"):
		model_height = float(d["height"])
	if d.has("tint"):
		tint = d["tint"] as Dictionary
	if d.has("hp"):
		max_hp = float(d["hp"])
	if d.has("damage"):
		damage = float(d["damage"])
	if d.has("speed"):
		speed = float(d["speed"])
	if d.has("weakness"):
		weakness = String(d["weakness"])
	if d.has("resist"):
		resist = String(d["resist"])
	if d.has("drops"):
		drops = String(d["drops"])
	if d.has("archetype"):
		archetype = String(d["archetype"])
	if d.has("boss"):
		is_boss = bool(d["boss"])
	if d.has("adds"):
		adds = String(d["adds"])
	if d.has("base"):
		base = String(d["base"])

	if is_boss:
		sight = BOSS_SIGHT
		flee_below = 0.0


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1 | 2 | 4

	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)

	_hp = max_hp
	if home == Vector3.ZERO:
		home = global_position

	_build_collision()
	_build_model()
	_build_hp_bar()
	_set_state(State.IDLE)


func _exit_tree() -> void:
	_release_token()


# --- construction -----------------------------------------------------------

func _build_collision() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = clampf(model_height * 0.28, 0.25, 0.6)
	shape.height = maxf(model_height, shape.radius * 2.0 + 0.1)

	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	col.position = Vector3(0.0, shape.height * 0.5, 0.0)
	add_child(col)


func _build_model() -> void:
	_model = CreatureModel.new()
	_model.name = "Model"
	add_child(_model)
	_model.setup(model_path, model_height, tint)


func _build_hp_bar() -> void:
	_hp_bar = Node3D.new()
	_hp_bar.name = "HealthBar"
	_hp_bar.position = Vector3(0.0, model_height + 0.4, 0.0)
	_hp_bar.visible = false
	add_child(_hp_bar)

	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.04, 0.04, 0.06, 0.85)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	bg_mat.disable_receive_shadows = true

	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(HP_BAR_WIDTH + 0.05, HP_BAR_HEIGHT + 0.05)
	var bg := MeshInstance3D.new()
	bg.mesh = bg_mesh
	bg.material_override = bg_mat
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar.add_child(bg)

	_hp_fill_mat = StandardMaterial3D.new()
	_hp_fill_mat.albedo_color = Color(0.35, 0.95, 0.4)
	_hp_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	_hp_fill_mat.disable_receive_shadows = true

	var fill_mesh := QuadMesh.new()
	fill_mesh.size = Vector2(HP_BAR_WIDTH, HP_BAR_HEIGHT)
	_hp_fill = MeshInstance3D.new()
	_hp_fill.mesh = fill_mesh
	_hp_fill.material_override = _hp_fill_mat
	_hp_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar.add_child(_hp_fill)

	_refresh_hp_bar()


# --- main loop --------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_time_in_state += delta
	_tick_hp_bar(delta)

	if _state == State.DEAD:
		velocity.x = 0.0
		velocity.z = 0.0
		_apply_gravity(delta)
		move_and_slide()
		return

	if dormant:
		_brake(delta)
		var watcher := _player()
		if watcher != null:
			_face_dir(_flat_to(watcher.global_position), delta)
		_model.play(["Idle", "Idle_2"])
		_apply_gravity(delta)
		move_and_slide()
		return

	# Performance: enemies far from the player run almost no AI.
	var near_p := _player()
	var dist_to_player := 0.0
	if near_p != null:
		dist_to_player = _flat_dist_to(near_p.global_position)
	if dist_to_player > FAR_SKIP_DIST:
		if _model != null:
			_model.visible = dist_to_player <= FAR_HIDE_DIST
		_far_tick += 1
		if _far_tick % FAR_GRAVITY_EVERY != 0:
			return
		_apply_gravity(delta)
		move_and_slide()
		return
	if _model != null:
		_model.visible = true

	_tick_cooldowns(delta)
	_look_for_prey(delta)

	var p := _player()
	var seen := p != null and _player_alive() and _can_see(p)
	if seen:
		_seen_time = 0.0
	else:
		_seen_time += delta

	if seen:
		_announce_boss()

	# Thieves never idle: they are always after the stores.
	if archetype == "thief" and _state in [State.IDLE, State.PATROL, State.RETURN, State.FLEE]:
		_set_state(State.CHASE)

	# Bosses never leash or give up; thieves roam the whole camp.
	if not is_boss and archetype != "thief":
		if _state != State.RETURN and _flat_dist_to(home) > LEASH:
			_set_state(State.RETURN)
		elif _is_engaged() and (p == null or _seen_time >= LOSE_TIME):
			_set_state(State.RETURN)

	match _state:
		State.IDLE:
			_state_idle(delta, seen)
		State.PATROL:
			_state_patrol(delta, seen)
		State.ALERT:
			_state_alert(delta, p)
		State.CHASE:
			_state_chase(delta, p)
		State.WINDUP:
			_state_windup(delta, p)
		State.ATTACK:
			_state_attack(delta)
		State.RECOVER:
			_state_recover(delta)
		State.HURT:
			_state_hurt(delta)
		State.FLEE:
			_state_flee(delta, p)
		State.RETURN:
			_state_return(delta)
		State.CHARGE_WINDUP:
			_state_charge_windup(delta, p)
		State.CHARGING:
			_state_charging(delta)
		State.STUNNED:
			_state_stunned(delta)
		State.SLAM:
			_state_slam(delta)
		State.CAST:
			_state_cast(delta, p)
		State.ROAR:
			_state_roar(delta)

	_apply_gravity(delta)
	move_and_slide()


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta


func _tick_cooldowns(delta: float) -> void:
	_charge_cd = maxf(0.0, _charge_cd - delta)
	_slam_cd = maxf(0.0, _slam_cd - delta)
	_cast_cd = maxf(0.0, _cast_cd - delta)
	_blink_cd = maxf(0.0, _blink_cd - delta)
	_invuln_timer = maxf(0.0, _invuln_timer - delta)


# --- states -----------------------------------------------------------------

func _state_idle(delta: float, seen: bool) -> void:
	_brake(delta)
	_model.play(["Idle", "Walk"])

	if seen:
		_set_state(State.ALERT)
		return

	_idle_timer -= delta
	if _idle_timer <= 0.0:
		_set_state(State.PATROL)


func _state_patrol(delta: float, seen: bool) -> void:
	if seen:
		_set_state(State.ALERT)
		return

	_model.play(["Walk", "Gallop", "Idle"], 0.2, 0.9)
	_patrol_timer -= delta
	if _patrol_timer <= 0.0 or _flat_dist_to(_patrol_point) <= 0.9:
		_set_state(State.IDLE)
		return

	_move(_steer(_patrol_point), _speed() * PATROL_SPEED_MULT, delta)


func _state_alert(delta: float, p: Node3D) -> void:
	_brake(delta)
	if p != null:
		_face_dir(_flat_to(p.global_position), delta)
	if _time_in_state >= ALERT_TIME:
		_set_state(State.CHASE)


func _state_chase(delta: float, p: Node3D) -> void:
	if p == null:
		_set_state(State.IDLE if is_boss else State.RETURN)
		return

	var can_attack := _can_attack()
	var dist := _flat_dist_to(p.global_position)
	var style := _effective_archetype()

	if not can_attack:
		# Player is dead or in dialogue -- keep circling, never swing.
		_circle(delta, p, _speed() * 0.8)
		_model.play(["Walk", "Gallop", "Idle"], 0.2, 0.7)
		return

	match style:
		"thief":
			if dist > THIEF_FIGHT_RANGE:
				_thief_raid(delta)
				return
		"charger":
			if _charge_cd <= 0.0 and dist >= CHARGE_MIN and dist <= CHARGE_MAX \
					and _line_of_sight(p) and _take_token():
				_set_state(State.CHARGE_WINDUP)
				return
		"brute":
			if _slam_cd <= 0.0 and dist <= SLAM_RADIUS and _take_token():
				_set_state(State.SLAM)
				return
			if dist > SLAM_RADIUS * 0.9:
				_move(_steer_to(p.global_position, delta), _speed(), delta)
				_model.play(["Walk", "Gallop"], 0.2, 0.9)
			else:
				_circle(delta, p, _speed() * 0.5)
				_model.play(["Walk", "Idle"], 0.2, 0.8)
			return
		"caster":
			if _caster_movement(delta, p, dist):
				return
			if _cast_cd <= 0.0 and _line_of_sight(p):
				_take_token()
				_set_state(State.CAST)
			return

	# Melee (pack and everything else).
	if dist <= attack_range and _take_token():
		_set_state(State.WINDUP)
		return

	# Wait your turn on a ring instead of stacking on the player. Packs
	# prefer the flank away from their packmates.
	if not _has_free_token() and dist <= CIRCLE_RADIUS + 1.0:
		if style == "pack":
			_flank(delta, p, _speed() * 0.8)
			_model.play(["Gallop", "Run", "Walk"], 0.2, 0.85)
		else:
			_circle(delta, p, _speed() * 0.8)
			_model.play(["Gallop", "Run", "Walk"], 0.2, 0.85)
		return

	_move(_steer_to(p.global_position, delta), _speed(), delta)
	_model.play(["Gallop", "Run", "Walk"])


func _state_windup(delta: float, p: Node3D) -> void:
	_brake(delta)

	if p == null or not _can_attack():
		_set_state(State.CHASE)
		return

	_face_dir(_flat_to(p.global_position), delta)

	if _time_in_state >= WINDUP_TIME:
		_set_state(State.ATTACK)


func _state_attack(_delta: float) -> void:
	velocity.x = _attack_dir.x * LUNGE_SPEED
	velocity.z = _attack_dir.z * LUNGE_SPEED

	if not _hit_done and _time_in_state >= HIT_TIME:
		_hit_done = true
		_land_hit()

	if _time_in_state >= ATTACK_TIME:
		_set_state(State.RECOVER)


func _state_recover(delta: float) -> void:
	_brake(delta)
	if _time_in_state >= RECOVER_TIME:
		if _is_low_hp():
			_set_state(State.FLEE)
		else:
			_seen_time = 0.0
			_set_state(State.CHASE)


func _state_hurt(delta: float) -> void:
	# Let the knockback bleed off instead of snapping to a stop.
	velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)

	if _time_in_state >= HURT_TIME:
		if _is_low_hp():
			_set_state(State.FLEE)
		else:
			_seen_time = 0.0
			_set_state(State.CHASE)


func _state_flee(delta: float, p: Node3D) -> void:
	_model.play(["Gallop", "Run", "Walk"], 0.2, 1.0)

	var away := Vector3.ZERO
	if p != null:
		away = _flat_to(p.global_position) * -1.0
	else:
		away = _flat_to(home)
		if away.length_squared() < 0.0001:
			away = _forward() * -1.0

	_move(away, _speed() * FLEE_SPEED_MULT, delta)

	if _time_in_state >= FLEE_TIME:
		_set_state(State.RETURN)


func _state_return(delta: float) -> void:
	# Walk home. Wounds only knit once it is home and the player has truly
	# left; healing on the way made enemies effectively unkillable when they
	# lost sight of the player for a moment mid-fight.
	if _flat_dist_to(home) <= 1.2:
		var p := _player()
		if p == null or _flat_dist_to(p.global_position) > maxf(sight, ENGAGED_SIGHT):
			_hp = max_hp
			_refresh_hp_bar()
		_seen_time = 0.0
		_set_state(State.IDLE)
		return

	_model.play(["Walk", "Gallop", "Idle"], 0.2, 1.0)
	_move(_steer_to(home, delta), _speed(), delta)


# --- charger ----------------------------------------------------------------

func _state_charge_windup(delta: float, p: Node3D) -> void:
	_brake(delta)
	if p != null:
		_face_dir(_flat_to(p.global_position), delta)

	# Paw the ground: a jitter in place plus the pulsing orange light.
	if _model != null:
		_model.position.x = randf_range(-0.05, 0.05)
		_model.position.z = randf_range(-0.05, 0.05)

	if _time_in_state >= CHARGE_WINDUP_TIME:
		_set_state(State.CHARGING)


func _state_charging(delta: float) -> void:
	# The previous move_and_slide reports what we hit on our way forward.
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var collider := c.get_collider()
		if collider == null or collider == _player():
			continue
		# Only the world (layer 1) counts as a wall; bumping a packmate does not.
		if collider is CollisionObject3D \
				and ((collider as CollisionObject3D).collision_layer & 1) == 0:
			continue
		if c.get_normal().dot(_charge_dir) < -0.4:
			_set_state(State.STUNNED)
			return

	velocity.x = _charge_dir.x * CHARGE_SPEED
	velocity.z = _charge_dir.z * CHARGE_SPEED
	_face_dir(_charge_dir, delta)

	if not _hit_done:
		var p := _player()
		if p != null and _flat_dist_to(p.global_position) <= CHARGE_HIT_RADIUS + 0.2:
			_hit_done = true
			_hurt_target(damage)
			Events.sfx.emit("enemy_attack", global_position)

	if _time_in_state >= CHARGE_TIME:
		_charge_cd = CHARGE_COOLDOWN * _cooldown_mult
		_set_state(State.RECOVER)


func _state_stunned(delta: float) -> void:
	_brake(delta)
	if _time_in_state >= STUN_TIME:
		_seen_time = 0.0
		_set_state(State.CHASE)


# --- brute ------------------------------------------------------------------

func _state_slam(delta: float) -> void:
	_brake(delta)

	if _time_in_state >= SLAM_WINDUP_TIME:
		_slam_cd = SLAM_COOLDOWN * _cooldown_mult
		_stop_slam_ring()
		Events.sfx.emit("slam", global_position)

		var p := _player()
		if p != null and _flat_dist_to(p.global_position) <= SLAM_RADIUS:
			_hurt_target(damage)
			Events.sfx.emit("enemy_attack", global_position)
			if prey == null:
				_shake_camera(0.6)

		_model.play_once("Attack", "Idle")
		_set_state(State.RECOVER)


# --- caster -----------------------------------------------------------------

func _caster_movement(delta: float, p: Node3D, dist: float) -> bool:
	# Blink out when the player closes in.
	if dist < BLINK_RANGE and _blink_cd <= 0.0:
		_blink(p)
		return true

	var style_dir := Vector3.ZERO
	if dist < CAST_BACKOFF:
		var away := _flat_to(p.global_position) * -1.0
		if away.length_squared() < 0.0001:
			away = _forward() * -1.0
		style_dir = _steer_to(global_position + away.normalized() * 4.0, delta)
		_model.play(["Gallop", "Run", "Walk"], 0.2, 0.9)
	elif dist > CAST_MAX_RANGE:
		style_dir = _steer_to(p.global_position, delta)
		_model.play(["Walk", "Gallop"], 0.2, 0.9)
	else:
		# Hold the band and strafe, keeping the player in view.
		var radial := _flat_to(p.global_position).normalized()
		var tangent := Vector3(-radial.z, 0.0, radial.x)
		if get_instance_id() % 2 == 0:
			tangent = tangent * -1.0
		style_dir = _steer(global_position + tangent * 3.0)
		_model.play(["Walk", "Idle"], 0.2, 0.7)

	_move(style_dir, _speed() * 0.8, delta)
	return false


func _state_cast(delta: float, p: Node3D) -> void:
	_brake(delta)
	if p != null:
		_face_dir(_flat_to(p.global_position), delta)

	if _time_in_state >= CAST_WINDUP_TIME:
		if p != null:
			_fire_bolt(p)
		_stop_cast_orb()
		_cast_cd = CAST_INTERVAL * _cooldown_mult
		_model.play_once("Attack", "Idle")
		_set_state(State.RECOVER)


func _blink(p: Node3D) -> void:
	_blink_cd = BLINK_COOLDOWN * _cooldown_mult

	var away := _flat_to(p.global_position) * -1.0
	if away.length_squared() < 0.0001:
		away = _forward() * -1.0
	away = away.normalized()

	var dest := global_position + away * BLINK_DISTANCE
	dest.y = Game.height_at(dest.x, dest.z)

	if Game.nav != null and not Game.nav.is_walkable(dest):
		dest = global_position + away * BLINK_DISTANCE * 0.5
		dest.y = Game.height_at(dest.x, dest.z)

	if _model != null:
		var t := create_tween()
		t.tween_property(_model, "scale", Vector3.ONE * 0.05, 0.12)
		await t.finished

	global_position = dest
	velocity = Vector3.ZERO
	_clear_nav()

	if _model != null:
		var t2 := create_tween()
		t2.tween_property(_model, "scale", Vector3.ONE, 0.12)


func _fire_bolt(p: Node3D) -> void:
	var host := get_parent()
	if host == null:
		return

	var origin := _cast_origin()
	var target := p.global_position + Vector3(0.0, 0.8, 0.0)

	var bolt := Bolt.new()
	bolt.damage = damage
	bolt.color = _bolt_color()
	bolt.dir = (target - origin).normalized()
	host.add_child(bolt)
	bolt.global_position = origin


func _cast_origin() -> Vector3:
	return global_position + Vector3(0.0, model_height * 0.55, 0.0) + _forward() * 0.5


func _bolt_color() -> Color:
	if kind == "vesper" or weakness == "fire":
		return Color("#ff7a3d")
	return Color("#b48aff")


# --- boss -------------------------------------------------------------------

func _state_roar(delta: float) -> void:
	_brake(delta)
	if _time_in_state >= BOSS_ROAR_TIME:
		_seen_time = 0.0
		_set_state(State.CHASE)


func _announce_boss() -> void:
	if not is_boss or _boss_awoken:
		return
	_boss_awoken = true
	Events.boss_changed.emit(self)


func _check_boss_phase() -> void:
	if not is_boss or _state == State.DEAD:
		return

	var frac := _hp / maxf(max_hp, 0.001)
	var want := 0
	if frac <= BOSS_PHASE_2:
		want = 2
	elif frac <= BOSS_PHASE_1:
		want = 1

	if want <= _phase:
		return
	_phase = want

	_speed_mult *= 1.15
	_cooldown_mult *= 0.8
	_summon_adds()
	_set_state(State.ROAR)


func _summon_adds() -> void:
	if adds == "":
		return

	var host := get_parent()
	if host == null:
		return

	var enemy_script: GDScript = load(ENEMY_PATH) as GDScript
	if enemy_script == null:
		return

	for i in 2:
		var e := enemy_script.new() as Enemy
		if e == null:
			continue
		e.configure(adds)

		var angle := randf() * TAU
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * randf_range(2.5, 5.5)
		var pos := global_position + offset
		pos.y = Game.height_at(pos.x, pos.z)

		host.add_child(e)
		e.global_position = pos
		e.home = pos
		e._set_state(State.CHASE)


# --- thief ------------------------------------------------------------------

## Where a raider goes: the camp stores while empty-handed, home with loot.
func _thief_raid(delta: float) -> void:
	var stores := _stores_position()
	if stores == Vector3.INF:
		_move(_steer_to(home, delta), _speed(), delta)
		_model.play(["Gallop", "Run", "Walk"])
		return
	var goal := home if _loot else stores
	if _flat_dist_to(goal) <= (2.0 if _loot else THIEF_GRAB_RANGE):
		if _loot:
			_loot = false            # stash dropped in its burrow; back for more
		else:
			_steal()
		return
	_move(_steer_to(goal, delta), _speed() * (1.15 if _loot else 1.0), delta)
	_model.play(["Gallop", "Run", "Walk"])


func _stores_position() -> Vector3:
	if Sim.world == null:
		return Vector3.INF
	var settlement: Dictionary = Sim.world.flags.get("settlement", {})
	if settlement.is_empty():
		return Vector3.INF
	return Items.vec(settlement.get("pos", []))


## Take a mouthful of whatever food the camp has.
func _steal() -> void:
	_loot = true
	if Sim.world == null:
		return
	for def_id in ["berries", "root", "dried_meat", "cooked_meal", "grain"]:
		if Items.stockpile_total(Sim.world, def_id) >= 2:
			Sim.execute(SimCommand.new("consume_stockpiled", {"cost": {def_id: 2}}, 0))
			Events.resources_changed.emit()
			break
	Events.sfx.emit("enemy_attack", global_position)
	var now := Time.get_ticks_msec() / 1000.0
	if now - _theft_toast_at > 4.0:
		_theft_toast_at = now
		Events.toast.emit("A scavenger is running off with the food!")


## True while a raider is carrying stolen food.
func has_loot() -> bool:
	return _loot


# --- perception -------------------------------------------------------------

func _can_see(p: Node3D) -> bool:
	var to := p.global_position - global_position
	var dist := to.length()
	# Once in a fight an enemy keeps track of the player: no vision cone (it
	# circles and flanks facing away) and it follows them out to the leash, so
	# a player who shoots from beyond `sight` is still hunted instead of the
	# enemy giving up and walking home.
	var engaged := _is_engaged()
	if dist > (maxf(sight, ENGAGED_SIGHT) if engaged else sight):
		return false
	if dist <= CLOSE_RANGE:
		return true

	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length_squared() < 0.0001:
		return true
	if not engaged and _forward().dot(flat.normalized()) < HALF_FOV_DOT:
		return false
	return _line_of_sight(p)


func _line_of_sight(p: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true

	var from := global_position + Vector3(0.0, maxf(0.6, model_height * 0.75), 0.0)
	var to := p.global_position + Vector3(0.0, 0.8, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var exclude: Array[RID] = [get_rid()]
	query.exclude = exclude

	var hit := space.intersect_ray(query)
	return hit.is_empty() or hit.get("collider") == p


func _is_engaged() -> bool:
	return _state in [
		State.ALERT,
		State.CHASE,
		State.WINDUP,
		State.ATTACK,
		State.RECOVER,
		State.HURT,
		State.CHARGE_WINDUP,
		State.CHARGING,
		State.STUNNED,
		State.SLAM,
		State.CAST,
		State.ROAR
	]


# --- pack -------------------------------------------------------------------

func _howl() -> void:
	_model.play_once(["Idle_2", "Idle"], "Idle")
	_alert_pack()


func _alert_pack() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e == self or not is_instance_valid(e):
			continue
		if String(e.get("kind")) != kind:
			continue
		var other := e as Enemy
		if other == null or other._state == State.DEAD:
			continue
		if _flat_dist_to(other.global_position) > HOWL_ALERT_RADIUS:
			continue
		other.alert_from_pack()


func alert_from_pack() -> void:
	if _state == State.DEAD or is_boss:
		return
	_seen_time = 0.0
	if _state == State.IDLE or _state == State.PATROL or _state == State.HURT \
			or _state == State.FLEE or _state == State.RETURN:
		_set_state(State.CHASE)


func _flank(delta: float, p: Node3D, spd: float) -> void:
	var to := _flat_to(p.global_position)
	var dist := to.length()
	if dist < 0.001:
		to = _forward()
		dist = 0.001

	var radial := to.normalized()
	var tangent := Vector3(-radial.z, 0.0, radial.x)

	# Find which lateral side our packmates already cover; go the other way.
	var side := 0.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if e == self or not is_instance_valid(e):
			continue
		var other := e as Enemy
		if other == null or other.kind != kind or other._state == State.DEAD:
			continue
		var d := other.global_position - global_position
		if d.length() > 8.0:
			continue
		side += signf(tangent.dot(d))

	var pick := 1.0 if get_instance_id() % 2 == 0 else -1.0
	if absf(side) > 0.01:
		pick = -signf(side)
	tangent = tangent * pick

	var want := radial * clampf(dist - CIRCLE_RADIUS, -1.0, 1.0) * 0.6 + tangent
	_move(_steer(global_position + want.normalized() * 3.0), spd, delta)


# --- steering ---------------------------------------------------------------

func _steer_to(target: Vector3, delta: float) -> Vector3:
	if Game.nav == null:
		return _steer(target)

	if _flat_dist_to(target) <= NAV_DIRECT_DIST and _direct_clear(target):
		_clear_nav()
		return _steer(target)

	_nav_timer -= delta
	if _nav_timer <= 0.0:
		_nav_timer = NAV_INTERVAL
		_path = Game.nav.find_path(global_position, target)
		_path_index = 0

	if _path.size() > 0:
		while _path_index < _path.size() and _flat_dist_to(_path[_path_index]) <= NAV_REACH:
			_path_index += 1
		if _path_index < _path.size():
			return _steer(_path[_path_index])
		_clear_nav()

	return _steer(target)


func _direct_clear(target: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true

	var eye := maxf(0.6, model_height * 0.75)
	var from := global_position + Vector3(0.0, eye, 0.0)
	var to := target + Vector3(0.0, eye, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var exclude: Array[RID] = [get_rid()]
	query.exclude = exclude
	return space.intersect_ray(query).is_empty()


func _clear_nav() -> void:
	_path = PackedVector3Array()
	_path_index = 0


func _steer(target: Vector3) -> Vector3:
	var to := _flat_to(target)
	if to.length_squared() < 0.0001:
		return Vector3.ZERO

	var dir := to.normalized()
	var space := get_world_3d().direct_space_state
	if space == null:
		return dir

	var ignore: Array[RID] = [get_rid()]
	var p := _player()
	if p is CollisionObject3D:
		ignore.append((p as CollisionObject3D).get_rid())

	var origin := global_position + Vector3(0.0, maxf(0.5, model_height * 0.45), 0.0)
	var left := dir.rotated(Vector3.UP, deg_to_rad(AVOID_ANGLE))
	var right := dir.rotated(Vector3.UP, deg_to_rad(-AVOID_ANGLE))
	var hit_left := _ray_blocked(space, origin, origin + left * AVOID_DISTANCE, ignore)
	var hit_right := _ray_blocked(space, origin, origin + right * AVOID_DISTANCE, ignore)

	if hit_left and not hit_right:
		dir = (dir + right).normalized()
	elif hit_right and not hit_left:
		dir = (dir + left).normalized()
	elif hit_left and hit_right:
		var side := 1.0 if get_instance_id() % 2 == 0 else -1.0
		dir = (dir + left * side * 1.5).normalized()

	return dir


func _ray_blocked(
	space: PhysicsDirectSpaceState3D,
	from: Vector3,
	to: Vector3,
	ignore: Array[RID]
) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.exclude = ignore
	return not space.intersect_ray(query).is_empty()


func _circle(delta: float, p: Node3D, spd: float) -> void:
	var to := _flat_to(p.global_position)
	var dist := to.length()
	if dist < 0.001:
		to = _forward()
		dist = 0.001

	var radial := to.normalized()
	var tangent := Vector3(-radial.z, 0.0, radial.x)
	if get_instance_id() % 2 == 0:
		tangent = tangent * -1.0

	# Push out when too close, drift in when too far, and always strafe.
	var want := radial * clampf(dist - CIRCLE_RADIUS, -1.0, 1.0) * 0.6 + tangent
	_move(_steer(global_position + want.normalized() * 3.0), spd, delta)


func _move(dir: Vector3, spd: float, delta: float) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		_brake(delta)
		return

	flat = flat.normalized()
	velocity.x = flat.x * spd
	velocity.z = flat.z * spd
	_face_dir(flat, delta)


func _brake(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, BRAKE * delta)
	velocity.z = move_toward(velocity.z, 0.0, BRAKE * delta)


func _face_dir(dir: Vector3, delta: float) -> void:
	if _model == null or dir.length_squared() < 0.0001:
		return
	# Models are authored facing +Z.
	var want := atan2(dir.x, dir.z)
	_model.rotation.y = lerp_angle(_model.rotation.y, want, 1.0 - exp(-12.0 * delta))


func _forward() -> Vector3:
	var yaw := _model.rotation.y if _model != null else 0.0
	return Vector3(sin(yaw), 0.0, cos(yaw))


func _flat_to(target: Vector3) -> Vector3:
	var d := target - global_position
	d.y = 0.0
	return d


func _flat_dist_to(target: Vector3) -> float:
	return _flat_to(target).length()


func _effective_archetype() -> String:
	if is_boss and base != "":
		return base
	return archetype


func _speed() -> float:
	return speed * _speed_mult


# --- combat -----------------------------------------------------------------

func take_hit(amount: float, element: String, from: Vector3) -> void:
	if _state == State.DEAD or _invuln_timer > 0.0:
		return

	_announce_boss()

	var dealt := amount
	var is_weak := weakness != "" and element == weakness
	var is_resist := resist != "" and element == resist
	if is_weak:
		dealt *= 1.5
	elif is_resist:
		dealt *= 0.5
	if _state == State.STUNNED:
		dealt *= STUN_DAMAGE_MULT

	_hp -= dealt
	_show_hp_bar()
	_spawn_damage_number(dealt, is_weak, is_resist)
	Events.sfx.emit("enemy_hit", global_position)
	_hit_feedback(element, is_weak, _hp <= 0.0, from)

	if _hp <= 0.0:
		_die()
		return

	# Brutes have poise: they plant their feet and ignore knockback.
	if _effective_archetype() != "brute":
		var away := global_position - from
		away.y = 0.0
		if away.length_squared() < 0.0001:
			away = _forward() * -1.0
		away = away.normalized()
		velocity.x = away.x * KNOCKBACK
		velocity.z = away.z * KNOCKBACK

	if is_boss:
		_check_boss_phase()

	if _state == State.IDLE or _state == State.PATROL:
		_seen_time = 0.0
		_set_state(State.ALERT)
		return

	_seen_time = 0.0
	if _is_low_hp():
		_set_state(State.FLEE)
	elif _state != State.STUNNED:
		_set_state(State.HURT)


## Flash, spark and a beat of hit-stop so a blow reads as a blow.
## Only hits that come from Ethan's side shake his camera.
func _hit_feedback(element: String, is_weak: bool, killing: bool, from: Vector3 = Vector3.INF) -> void:
	var col := Juice.element_color(element)
	Juice.hit_flash(_model, Color(1.0, 0.95, 0.9) if not is_weak else Color(1.0, 0.85, 0.35),
		0.14 if not is_boss else 0.24)
	var host := get_parent()
	var chest := global_position + Vector3(0.0, model_height * 0.55, 0.0)
	# Spray from the side that was struck, not from inside the body.
	if from != Vector3.INF:
		var to_hit := Vector3(from.x - chest.x, 0.0, from.z - chest.z)
		if to_hit.length() > 0.01:
			chest += to_hit.normalized() * model_height * 0.35
	Juice.burst(host, chest, col, 10 if not is_weak else 16, 4.0 + model_height, 0.07 + model_height * 0.02, 0.35)
	if killing:
		return  # _die adds the heavier beat
	_shake_camera(0.1 if not is_weak else 0.18)
	Juice.hitstop(0.035 if not is_weak else 0.06)


func _land_hit() -> void:
	var p := _player()
	if p == null or not _can_attack():
		return

	var to := _flat_to(p.global_position)
	var dist := to.length()
	if dist > attack_range + 0.6:
		return

	if dist > 0.001:
		var dir := _attack_dir if _attack_dir.length_squared() > 0.001 else _forward()
		if dir.dot(to.normalized()) < cos(deg_to_rad(35.0)):
			return

	_hurt_target(damage)
	Events.sfx.emit("enemy_attack", global_position)


func _is_low_hp() -> bool:
	if is_boss:
		return false
	return flee_below > 0.0 and _hp <= flee_below * max_hp


# --- attack tokens ----------------------------------------------------------

func _take_token() -> bool:
	_prune_attackers()
	if _has_token and attackers.has(self):
		return true
	if attackers.size() >= MAX_ATTACKERS:
		return false
	attackers.append(self)
	_has_token = true
	return true


func _has_free_token() -> bool:
	if _has_token:
		return true
	_prune_attackers()
	return attackers.size() < MAX_ATTACKERS


func _release_token() -> void:
	if _has_token or attackers.has(self):
		attackers.erase(self)
	_has_token = false


func _prune_attackers() -> void:
	var i := attackers.size() - 1
	while i >= 0:
		if not is_instance_valid(attackers[i]):
			attackers.remove_at(i)
		i -= 1


# --- state plumbing ---------------------------------------------------------

func _set_state(next: int) -> void:
	if _state == next:
		return

	if next != State.WINDUP:
		_stop_telegraph()
	if next != State.CHARGE_WINDUP:
		_stop_charge_telegraph()
	if next != State.SLAM:
		_stop_slam_ring()
	if next != State.CAST:
		_stop_cast_orb()

	# A token is only for the windup + swing; recovery frees it so another
	# enemy gets a turn while this one is vulnerable.
	if next not in [
		State.WINDUP,
		State.ATTACK,
		State.CHARGE_WINDUP,
		State.CHARGING,
		State.SLAM,
		State.CAST
	]:
		_release_token()

	_state = next
	_time_in_state = 0.0
	_on_enter(next)


func _on_enter(next: int) -> void:
	_set_anim_speed(1.0)
	match next:
		State.IDLE:
			_idle_timer = randf_range(1.0, 2.8)
		State.PATROL:
			_pick_patrol_point()
		State.ALERT:
			# The "it noticed you" beat.
			if _effective_archetype() == "pack":
				_howl()
			else:
				_model.play_once(["Idle_2", "Idle"], "Idle")
		State.WINDUP:
			_start_telegraph()
		State.ATTACK:
			_stop_telegraph()
			_hit_done = false
			var dir := Vector3.ZERO
			var p := _player()
			if p != null:
				dir = _flat_to(p.global_position)
			if dir.length_squared() < 0.0001:
				dir = _forward()
			_attack_dir = dir.normalized()
			_model.play_once("Attack", "Idle")
			if is_boss:
				_set_anim_speed(BOSS_ATTACK_SPEED)
		State.HURT:
			_model.play_once(["Idle_HitReact_Left", "HitReact", "HitRecieve", "Idle"], "Idle")
		State.CHARGE_WINDUP:
			_charge_dir = _forward()
			_hit_done = false
			_start_charge_telegraph()
			_model.play(["Idle", "Walk"])
		State.CHARGING:
			_stop_charge_telegraph()
			_hit_done = false
			_charge_dir = _forward()
			_model.play(["Gallop", "Run"], 0.2, 1.0)
		State.STUNNED:
			_charge_cd = CHARGE_COOLDOWN * _cooldown_mult
			_model.play_once(["HitReact", "Idle_HitReact_Left", "Idle"], "Idle")
		State.SLAM:
			_start_slam_ring()
			_model.play(["Raise", "Idle", "Walk"])  # Raise: fists overhead, if the model has it
		State.CAST:
			_start_cast_orb()
			_model.play_once(["Idle_2", "Idle"], "Idle")
		State.ROAR:
			_invuln_timer = BOSS_ROAR_TIME
			_model.play_once(["Idle_2", "Attack", "Idle"], "Idle")
		State.DEAD:
			pass


func _pick_patrol_point() -> void:
	var angle := randf() * TAU
	var radius := randf_range(2.0, PATROL_RADIUS)
	_patrol_point = home + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
	_patrol_point.y = Game.height_at(_patrol_point.x, _patrol_point.z)
	_patrol_timer = randf_range(3.0, 6.0)


func _set_anim_speed(value: float) -> void:
	if _model == null:
		return
	var player := _model.get("_player") as AnimationPlayer
	if player != null:
		player.speed_scale = value


# --- telegraphs -------------------------------------------------------------

func _start_telegraph() -> void:
	_stop_telegraph()
	if _model == null:
		return
	_telegraph = create_tween()
	_telegraph.set_loops(3)
	_telegraph.tween_property(_model, "scale", Vector3(1.14, 1.1, 1.14), 0.09)
	_telegraph.tween_property(_model, "scale", Vector3.ONE, 0.09)


func _stop_telegraph() -> void:
	if _telegraph != null and _telegraph.is_valid():
		_telegraph.kill()
	_telegraph = null
	if _model != null:
		_model.scale = Vector3.ONE


func _start_charge_telegraph() -> void:
	_stop_charge_telegraph()
	_charge_light = OmniLight3D.new()
	_charge_light.name = "ChargeFlash"
	_charge_light.light_color = Color("#ff8a3d")
	_charge_light.light_energy = 0.5
	_charge_light.omni_range = 4.5
	_charge_light.position = Vector3(0.0, model_height * 0.6, 0.0)
	add_child(_charge_light)

	var t := create_tween()
	_charge_tween = t
	t.set_loops(4)
	t.tween_property(_charge_light, "light_energy", 3.0, 0.1)
	t.tween_property(_charge_light, "light_energy", 0.6, 0.1)


func _stop_charge_telegraph() -> void:
	if _charge_tween != null and _charge_tween.is_valid():
		_charge_tween.kill()
	_charge_tween = null
	if _charge_light != null and is_instance_valid(_charge_light):
		_charge_light.queue_free()
	_charge_light = null
	if _model != null:
		_model.position = Vector3.ZERO


func _start_slam_ring() -> void:
	_stop_slam_ring()

	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 8

	_slam_ring = MeshInstance3D.new()
	_slam_ring.name = "SlamRing"
	_slam_ring.mesh = torus
	_slam_ring.material_override = _glow_material(Color(1.0, 0.18, 0.12, 0.55))
	_slam_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_slam_ring.position = Vector3(0.0, 0.09, 0.0)
	_slam_ring.scale = Vector3(0.15, 1.0, 0.15)
	add_child(_slam_ring)

	_slam_tween = create_tween()
	_slam_tween.tween_property(
		_slam_ring, "scale", Vector3(SLAM_RADIUS, 1.0, SLAM_RADIUS), SLAM_WINDUP_TIME
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _stop_slam_ring() -> void:
	if _slam_tween != null and _slam_tween.is_valid():
		_slam_tween.kill()
	_slam_tween = null
	if _slam_ring != null and is_instance_valid(_slam_ring):
		_slam_ring.queue_free()
	_slam_ring = null


func _start_cast_orb() -> void:
	_stop_cast_orb()

	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32

	_cast_orb = MeshInstance3D.new()
	_cast_orb.name = "CastOrb"
	_cast_orb.mesh = sphere
	_cast_orb.material_override = _glow_material(_bolt_color())
	_cast_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cast_orb.position = _cast_origin() - global_position
	add_child(_cast_orb)

	var t := create_tween()
	_cast_tween = t
	t.tween_property(_cast_orb, "scale", Vector3.ONE * 1.6, CAST_WINDUP_TIME * 0.5)
	t.tween_property(_cast_orb, "scale", Vector3.ONE * 1.1, CAST_WINDUP_TIME * 0.5)


func _stop_cast_orb() -> void:
	if _cast_tween != null and _cast_tween.is_valid():
		_cast_tween.kill()
	_cast_tween = null
	if _cast_orb != null and is_instance_valid(_cast_orb):
		_cast_orb.queue_free()
	_cast_orb = null


func _glow_material(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission = Color(c.r, c.g, c.b, 1.0)
	mat.emission_energy_multiplier = 2.0
	mat.disable_receive_shadows = true
	return mat


func _shake_camera(amount: float) -> void:
	var p := _player()
	if p == null:
		return
	var rig = p.get("camera_rig")
	if rig != null and is_instance_valid(rig) and rig.has_method("shake"):
		rig.shake(amount)


# --- death ------------------------------------------------------------------

func _die() -> void:
	if _state == State.DEAD:
		return

	_set_state(State.DEAD)
	_stop_telegraph()
	_stop_charge_telegraph()
	_stop_slam_ring()
	_stop_cast_orb()
	_hp = 0.0
	_refresh_hp_bar()
	if _hp_bar != null:
		_hp_bar.visible = false

	_release_token()

	# Keep colliding with the floor so the corpse rests, but nothing can
	# target it any more (layer 0 removes it from every other mask).
	collision_layer = 0
	collision_mask = 1
	velocity = Vector3.ZERO

	_model.play_once("Death", "Idle")
	# Drop first, so a quest that ends on this kill sees the remains already
	# lying there and does not spawn its fallback copy.
	_drop_loot()
	Events.enemy_killed.emit(kind, global_position)
	if _prey_ok():
		prey.call("brain_saved", self)   # Ethan killed the beast that was on them
	prey = null
	for v in get_tree().get_nodes_in_group("villagers"):
		if v.has_method("brain_beast_gone"):
			v.call("brain_beast_gone", self)
	Events.sfx.emit("enemy_die", global_position)
	_death_feedback()
	if is_boss:
		Events.boss_changed.emit(null)

	var res: Dictionary = {}
	if Data.raw.has("kill_resources"):
		res = Data.raw["kill_resources"].get(kind, {})
	if not res.is_empty():
		Game.add_resources(res, global_position)

	_sink_and_free()


## A puff of the creature's colour and motes of essence rising off it.
func _death_feedback() -> void:
	var host := get_parent()
	var mid := global_position + Vector3(0.0, model_height * 0.45, 0.0)
	var tint_col := Color("#d9d2c4")
	for key in ["Main", "Body", "Skin"]:
		var v := str(tint.get(key, ""))
		if v.contains("#"):
			tint_col = Color(v.substr(v.find("#")))
			break
	# Lighten the body colour so the burst reads against grass and shadow.
	Juice.burst(host, mid, tint_col.lightened(0.35), 22 if not is_boss else 60, 5.5 + model_height, 0.16 + model_height * 0.03, 0.6)
	Juice.burst(host, mid, Color("#9ff3df"), 16 if not is_boss else 40, 2.2, 0.1, 1.6, 1.0, 1.2)
	Juice.dust_ring(host, global_position, 0.6 if not is_boss else 1.0)
	_shake_camera(0.28 if not is_boss else 0.7)
	Juice.hitstop(0.07 if not is_boss else 0.16, 0.04)


func _sink_and_free() -> void:
	await get_tree().create_timer(1.2).timeout
	if not is_inside_tree() or _model == null:
		return

	var tween := create_tween()
	tween.tween_property(_model, "position:y", -model_height * 1.2, 0.8) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished

	if is_inside_tree():
		queue_free()


func _drop_loot() -> void:
	if drops == "":
		return

	if not ResourceLoader.exists(DROP_PATH):
		push_warning("Enemy: missing drop script '%s'" % DROP_PATH)
		return

	var drop_script: GDScript = load(DROP_PATH) as GDScript
	if drop_script == null:
		return

	var host := get_parent()
	if host == null:
		return

	var d: Node = drop_script.new() as Node
	if d == null:
		return

	var info := Data.collectible(drops)

	d.set("kind", drops)
	d.set("display_name", String(info.get("name", "Beast Core")))
	d.set("look", String(info.get("look", "core")))
	d.set("color", Color(String(info.get("color", "#ff9a7a"))))
	d.set("id", "")
	if info.has("heal"):
		d.set("heal", float(info["heal"]))
	if info.has("mana"):
		d.set("mana", float(info["mana"]))

	host.add_child(d)
	if d is Node3D:
		(d as Node3D).global_position = global_position + Vector3(0.0, 0.4, 0.0)
		(d as Node3D).reset_physics_interpolation()


# --- hud --------------------------------------------------------------------

func _show_hp_bar() -> void:
	_hp_bar_timer = HP_BAR_LINGER
	if _hp_bar != null:
		_hp_bar.visible = true
	_refresh_hp_bar()


func _tick_hp_bar(delta: float) -> void:
	if _hp_bar_timer <= 0.0:
		return
	_hp_bar_timer = maxf(0.0, _hp_bar_timer - delta)
	if _hp_bar_timer <= 0.0 and _hp_bar != null:
		_hp_bar.visible = false


func _refresh_hp_bar() -> void:
	if _hp_fill == null or _hp_fill_mat == null:
		return

	var ratio := clampf(_hp / maxf(max_hp, 0.001), 0.0, 1.0)
	_hp_fill.scale = Vector3(maxf(ratio, 0.001), 1.0, 1.0)
	_hp_fill.position.x = -HP_BAR_WIDTH * 0.5 + HP_BAR_WIDTH * ratio * 0.5

	if ratio > 0.5:
		_hp_fill_mat.albedo_color = Color(0.35, 0.95, 0.4)
	elif ratio > 0.25:
		_hp_fill_mat.albedo_color = Color(0.95, 0.85, 0.25)
	else:
		_hp_fill_mat.albedo_color = Color(0.95, 0.3, 0.25)


func _spawn_damage_number(value: float, is_weak: bool, is_resist: bool) -> void:
	var label := Label3D.new()
	label.text = str(int(round(value)))
	label.font_size = 64
	label.outline_size = 16
	label.pixel_size = 0.004
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.double_sided = true
	label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)

	if is_weak:
		label.modulate = Color(1.0, 0.85, 0.2)
	elif is_resist:
		label.modulate = Color(0.72, 0.72, 0.75)
	else:
		label.modulate = Color(1.0, 1.0, 1.0)

	label.position = Vector3(
		randf_range(-0.25, 0.25),
		model_height + 0.6,
		randf_range(-0.15, 0.15)
	)
	add_child(label)

	var tw := create_tween()
	tw.tween_property(label, "position:y", label.position.y + 1.0, 0.7) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(label, "modulate:a", 0.0, 0.5).set_delay(0.2)
	tw.chain().tween_callback(label.queue_free)


# --- player helpers ---------------------------------------------------------

## The current target: a villager it is hunting (prey), else Ethan.
func _player() -> Node3D:
	if _prey_ok():
		return prey
	var p := Game.player
	if p == null or not is_instance_valid(p):
		return null
	return p


func _player_alive() -> bool:
	var p := _player()
	if p == null:
		return false
	if p == prey:
		return true
	return float(Game.state.get("hp", 0.0)) > 0.0


func _can_attack() -> bool:
	var p := _player()
	if p == null or not _player_alive():
		return false
	if p == prey:
		return true
	return not bool(p.get("input_locked"))


# --- villagers as prey (docs/NPC_AI.md §5.6) -----------------------------------

func _prey_ok() -> bool:
	if prey == null or not is_instance_valid(prey) or not prey.is_inside_tree():
		prey = null
		return false
	if not bool(prey.call("brain_alive")) or _flat_dist_to(prey.global_position) > PREY_LEASH:
		prey = null
		return false
	return true


## Every so often an idle beast looks for a villager closer than Ethan.
func _look_for_prey(delta: float) -> void:
	_prey_scan -= delta
	if _prey_scan > 0.0:
		return
	_prey_scan = 0.6
	if _prey_ok():
		var gp := Game.player
		# Ethan stepping in draws it off the villager.
		if gp != null and is_instance_valid(gp) and _flat_dist_to(gp.global_position) < _flat_dist_to(prey.global_position) * 0.6:
			prey = null
		return
	var player_d := INF
	if Game.player != null and is_instance_valid(Game.player):
		player_d = _flat_dist_to(Game.player.global_position)
	var best: Node3D = null
	var best_d := minf(sight, player_d * 0.8)
	for n in get_tree().get_nodes_in_group("villagers"):
		var v := n as Node3D
		if v == null or not v.is_visible_in_tree() or not bool(v.call("brain_alive")):
			continue
		var d := _flat_dist_to(v.global_position)
		if d < best_d and (d <= CLOSE_RANGE or _forward().dot(_flat_to(v.global_position).normalized()) >= HALF_FOV_DOT):
			best = v
			best_d = d
	if best != null:
		prey = best
		best.call("brain_hunted", self)


## Deal a blow to whoever it is fighting.
func _hurt_target(amount: float) -> void:
	if _prey_ok():
		prey.call("take_hit", amount, "beast", self)
		return
	Game.damage(amount)


# --- projectiles ------------------------------------------------------------

## Simple travelling sphere. Collides with the world and the player only.
class Bolt extends Area3D:
	var speed := 18.0
	var damage := 12.0
	var dir := Vector3.FORWARD
	var color := Color("#b48aff")
	var life := 3.0

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 1 | 2
		monitoring = true
		monitorable = false

		var shape := SphereShape3D.new()
		shape.radius = 0.35
		var col := CollisionShape3D.new()
		col.shape = shape
		add_child(col)

		var mat := StandardMaterial3D.new()
		var c := color
		c.a = 0.9
		mat.albedo_color = c
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b, 1.0)
		mat.emission_energy_multiplier = 2.5

		var sphere := SphereMesh.new()
		sphere.radius = 0.22
		sphere.height = 0.44
		var mi := MeshInstance3D.new()
		mi.mesh = sphere
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

		body_entered.connect(_on_body_entered)

	func _physics_process(delta: float) -> void:
		global_position += dir * speed * delta
		life -= delta
		if life <= 0.0:
			queue_free()

	func _on_body_entered(body: Node3D) -> void:
		if body == Game.player:
			Game.damage(damage)
		elif body.is_in_group("villagers") and body.has_method("take_hit"):
			body.call("take_hit", damage, "beast", self)
			Events.sfx.emit("enemy_attack", global_position)
		queue_free()

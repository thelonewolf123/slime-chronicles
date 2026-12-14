class_name Player
extends CharacterBody3D
## The slime avatar. Everything is built in code: physics body, translucent
## body mesh, eyes, camera fallback, movement, glide, dash, water bolt attack,
## squash-and-stretch and death/respawn.

const COLLISION_RADIUS := 0.55
const DEFAULT_MOVE_SPEED := 7.5
const DEFAULT_JUMP_VELOCITY := 10.5
const ACCEL_GROUND := 55.0
const ACCEL_AIR := 18.0
const FRICTION := 40.0
const GRAVITY := 28.0
const GRAVITY_RISE := 24.0
const GRAVITY_FALL := 40.0
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.12
const GLIDE_FALL := -3.0

const DASH_SPEED := 22.0
const DASH_TIME := 0.18
const DASH_COOLDOWN := 1.1
const DASH_COST := 10.0

const ATTACK_COOLDOWN := 0.35
const ATTACK_COST := 6.0
const BOLT_DAMAGE := 18.0
const BOLT_SPEED := 32.0
const BOLT_LIFE := 1.6

const MANA_REGEN := 4.0
const REGEN_DELAY := 1.0

## Ethan's body: a pale, translucent creature with a lifeblood core.
# Sky-blue jelly: pale and see-through in the middle, a deeper blue at the rim.
const BODY_COLOR := Color(0.56, 0.80, 0.98, 0.52)
const DEEP_COLOR := Color(0.80, 0.91, 0.98)
const EMISSION_COLOR := Color(0.26, 0.48, 0.70)
const BODY_SCALE := 0.8
const SCALE_K := 180.0
const SCALE_DAMPING := 14.0

var camera_rig: CameraRig = null

var respawn_point := Vector3.ZERO
var input_locked := false

## Movement numbers are public so a worn form can override them and slime can
## restore the defaults.
var move_speed := DEFAULT_MOVE_SPEED
var jump_velocity := DEFAULT_JUMP_VELOCITY

var body: Node3D = null
var slime: SlimeBody = null
var _scale_vel := Vector3.ZERO

var _dead := false
var _coyote := 0.0
var _jump_buffer := 0.0
var _jump_cut := false
var _dash_time := 0.0
var _dash_cool := 0.0
var _dash_dir := Vector3.FORWARD
var _attack_cool := 0.0
var _skill_cool := 0.0
var _burst_cool := 0.0
var _since_attack := REGEN_DELAY
var _flash := 0.0
var _step_dist := 0.0
## Metres between the soft "squelch" footfalls while moving on the ground.
const STEP_LENGTH := 1.9


func _ready() -> void:
	name = "Player"
	collision_layer = 2
	collision_mask = 1 | 4

	var shape := SphereShape3D.new()
	shape.radius = COLLISION_RADIUS
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	col.position = Vector3(0.0, COLLISION_RADIUS, 0.0)
	add_child(col)

	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	safe_margin = 0.02

	_build_visual()

	respawn_point = global_position
	Game.player = self

	# Forms live under the player so a worn shape can own movement numbers,
	# the visual and the collision sphere.
	if get_node_or_null("Forms") == null:
		var forms_script := load("res://scripts/player/forms.gd") as GDScript
		if forms_script != null:
			var forms: Node = forms_script.new()
			forms.name = "Forms"
			add_child(forms)

	Events.player_damaged.connect(_on_damaged)
	Events.player_died.connect(_on_died)

	if camera_rig == null:
		camera_rig = CameraRig.new()
		camera_rig.name = "CameraRig"
		var parent := get_parent()
		if parent != null:
			parent.add_child.call_deferred(camera_rig)
		camera_rig.target = self


func _exit_tree() -> void:
	if Events.player_damaged.is_connected(_on_damaged):
		Events.player_damaged.disconnect(_on_damaged)
	if Events.player_died.is_connected(_on_died):
		Events.player_died.disconnect(_on_died)


func _build_visual() -> void:
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	# The Sculta-modelled slime with soft-body jelly physics (slime_body.gd).
	slime = SlimeBody.new()
	slime.name = "Slime"
	slime.scale = Vector3.ONE * BODY_SCALE
	body.add_child(slime)
	slime.set_palette(BODY_COLOR, DEEP_COLOR, EMISSION_COLOR)


func _physics_process(delta: float) -> void:
	_coyote = maxf(0.0, _coyote - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_dash_cool = maxf(0.0, _dash_cool - delta)
	_dash_time = maxf(0.0, _dash_time - delta)
	_attack_cool = maxf(0.0, _attack_cool - delta)
	_skill_cool = maxf(0.0, _skill_cool - delta)
	_burst_cool = maxf(0.0, _burst_cool - delta)
	_since_attack += delta

	var was_air := not is_on_floor()
	var fall_speed := -velocity.y

	if is_on_floor() and velocity.y <= 0.0:
		_coyote = COYOTE_TIME
		_jump_cut = false

	var skill_gale := _has_skill("gale_step")
	var forms := _forms()
	var is_slime := forms == null or bool(forms.call("is_slime"))

	if Input.is_action_just_pressed("jump") and not input_locked and not _dead:
		_jump_buffer = JUMP_BUFFER

	_tick_lock_on()
	_handle_lock_on()

	if not input_locked and not _dead:
		# Only the slime owns the base attacks; other shapes handle their own
		# attack/skill through Forms.
		if is_slime and not _morphing():
			_handle_dash(skill_gale)
			_handle_attack()
			_handle_skill()
			_handle_burst()
	else:
		_dash_time = 0.0

	# --- dash burst -----------------------------------------------------------
	if _dash_time > 0.0 and not _dead:
		velocity = _dash_dir * DASH_SPEED
	else:
		var move_input := Vector2.ZERO
		if not input_locked and not _dead:
			move_input = Inputs.move_vector()

		var wish := Vector3.ZERO
		if camera_rig != null and is_instance_valid(camera_rig):
			wish = camera_rig.right_flat() * move_input.x - camera_rig.forward_flat() * move_input.y
		else:
			wish = Vector3(move_input.x, 0.0, move_input.y)
		if wish.length() > 1.0:
			wish = wish.normalized()

		var horiz := Vector3(velocity.x, 0.0, velocity.z)
		if wish.length_squared() > 0.001 and _dash_time <= 0.0:
			var accel := ACCEL_GROUND if is_on_floor() else ACCEL_AIR
			horiz = horiz.move_toward(wish * move_speed, accel * delta)
			if not _dead:
				_face_move(wish, delta)
		else:
			var decel := FRICTION if (is_on_floor() or input_locked or _dead) else ACCEL_AIR * 0.5
			horiz = horiz.move_toward(Vector3.ZERO, decel * delta)
		velocity.x = horiz.x
		velocity.z = horiz.z

		# --- jump / glide ------------------------------------------------------
		if _jump_buffer > 0.0 and _coyote > 0.0 and jump_velocity > 0.0 \
				and not input_locked and not _dead:
			velocity.y = jump_velocity
			_jump_buffer = 0.0
			_coyote = 0.0
			_jump_cut = false
			Events.sfx.emit("jump", global_position)
			if is_on_floor():
				Juice.dust_ring(_host(), global_position - Vector3(0.0, COLLISION_RADIUS, 0.0), 0.15)

		if not _dead and Input.is_action_just_released("jump") and velocity.y > 0.0 and not _jump_cut:
			velocity.y *= 0.5
			_jump_cut = true

		# --- gravity ----------------------------------------------------------
		if not is_on_floor():
			var g := GRAVITY
			if velocity.y > 0.0 and Input.is_action_pressed("jump"):
				g = GRAVITY_RISE
			elif velocity.y < 0.0:
				g = GRAVITY_FALL
			velocity.y -= g * delta

			if skill_gale and is_slime and not input_locked and not _dead:
				if Input.is_action_pressed("jump") and velocity.y < 0.0:
					velocity.y = maxf(velocity.y, GLIDE_FALL)
		elif velocity.y < 0.0:
			velocity.y = 0.0

	move_and_slide()

	if was_air and is_on_floor() and fall_speed > 6.0 and not _dead:
		if slime != null:
			slime.land(fall_speed)
		Inputs.rumble(0.2, clampf((fall_speed - 6.0) / 20.0, 0.0, 0.5), 0.12)
		Events.sfx.emit("land", global_position)
		Juice.dust_ring(_host(), global_position - Vector3(0.0, COLLISION_RADIUS, 0.0),
			clampf((fall_speed - 6.0) / 14.0, 0.2, 1.0))
		_step_dist = 0.0

	_tick_steps(delta)

	if not _dead and global_position.y < -40.0:
		teleport(respawn_point)


func _process(delta: float) -> void:
	if camera_rig != null and is_instance_valid(camera_rig) and camera_rig.target == null:
		camera_rig.target = self
	_animate_body(delta)
	_regen(delta)
	_tick_flash(delta)


func _animate_body(delta: float) -> void:
	if body == null or _dead:
		return
	# Motion, landings and hits wobble the jelly itself (SlimeBody); the body
	# node's scale is only used by morph/death tweens, so ease it back to one.
	var remaining := delta
	while remaining > 0.0:
		var dt := minf(1.0 / 120.0, remaining)
		var acc := (Vector3.ONE - body.scale) * SCALE_K - _scale_vel * SCALE_DAMPING
		_scale_vel += acc * dt
		body.scale += _scale_vel * dt
		remaining -= dt


## Turn to look at a point (whoever Ethan is about to talk to). Movement
## turns him again as soon as he moves.
func face_towards(at: Vector3) -> void:
	var dir := at - global_position
	dir.y = 0.0
	if dir.length_squared() > 0.0001 and body != null:
		var tw := create_tween()
		tw.tween_method(func(y: float) -> void: body.rotation.y = y,
			body.rotation.y, body.rotation.y + angle_difference(body.rotation.y, atan2(-dir.x, -dir.z)), 0.3)


func _face_move(wish: Vector3, delta: float) -> void:
	var want := atan2(-wish.x, -wish.z)
	body.rotation.y = lerp_angle(body.rotation.y, want, 1.0 - exp(-12.0 * delta))


func _handle_dash(skill_gale: bool) -> void:
	var dash_id := "gale_step" if skill_gale else ("scurry" if _has_skill("scurry") else "")
	if dash_id == "" or _dash_cool > 0.0 or not Input.is_action_just_pressed("dash"):
		return
	if not Game.spend_mana(_skill_num(dash_id, "mana", DASH_COST)):
		Events.toast.emit("Not enough lifeblood")
		return
	var dir := -body.global_transform.basis.z
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		dir = Vector3.FORWARD
	_dash_dir = dir.normalized()
	_dash_time = DASH_TIME
	_dash_cool = maxf(0.05, _skill_num(dash_id, "cooldown", DASH_COOLDOWN))
	Events.sfx.emit("dash", global_position)


func _handle_attack() -> void:
	if _has_skill("tendril_lash"):
		_handle_lash()
		return
	if not _has_skill("water_bolt") or _attack_cool > 0.0:
		return
	# Hold to keep firing at the skill's cooldown (RT on a pad, LMB, J).
	if not Input.is_action_pressed("attack"):
		return
	if not Game.spend_mana(_skill_num("water_bolt", "mana", ATTACK_COST)):
		Events.toast.emit("Not enough lifeblood")
		return
	_attack_cool = maxf(0.05, _skill_num("water_bolt", "cooldown", ATTACK_COOLDOWN))
	_since_attack = 0.0

	var origin := global_position + Vector3(0.0, 0.6, 0.0)
	var dir := _aim_direction(origin)
	if dir.length_squared() < 0.001:
		dir = -global_transform.basis.z
	dir = dir.normalized()

	var spawn := origin + dir * 0.7
	var bolt := WaterBolt.new()
	bolt.direction = dir
	bolt.speed = BOLT_SPEED
	bolt.life = BOLT_LIFE
	bolt.damage = _skill_num("water_bolt", "damage", BOLT_DAMAGE)
	bolt.owner_node = self
	var host := get_tree().current_scene
	if host == null:
		host = get_parent()
	if host != null:
		host.add_child(bolt)
		bolt.global_position = spawn
		bolt.reset_physics_interpolation()

	Events.sfx.emit("shoot", spawn)
	Inputs.rumble(0.18, 0.0, 0.06)
	body.rotation.y = atan2(-dir.x, -dir.z)
	if slime != null:
		slime.hit(spawn + dir * 0.5, 0.25)   # a little recoil wobble


## Aqua Bolt flies in a straight line:
## - locked on: straight at the centre of the target's body (not its feet,
##   which made bolts dive into the ground short of the target);
## - camera pointing at an enemy: straight at that enemy's centre;
## - otherwise level along the camera's heading. The third-person camera looks
##   down at the slime, so using its pitch sent every bolt into the ground.
func _aim_direction(origin: Vector3) -> Vector3:
	if camera_rig != null and is_instance_valid(camera_rig):
		if camera_rig.lock_target != null and is_instance_valid(camera_rig.lock_target):
			return (_aim_point(camera_rig.lock_target) - origin).normalized()
		if camera_rig.camera != null and is_instance_valid(camera_rig.camera):
			var cam: Camera3D = camera_rig.camera
			var cam_dir := -cam.global_transform.basis.z
			var target := _enemy_under_crosshair(cam.global_position, cam_dir)
			if target == null and Inputs.mode == "gamepad":
				target = _aim_assist_target(cam.global_position, cam_dir)
			if target != null:
				return (_aim_point(target) - origin).normalized()
			var flat := Vector3(cam_dir.x, 0.0, cam_dir.z)
			if flat.length_squared() > 0.0001:
				# Allow aiming upward (ledges, flyers) but never down into the floor.
				return Vector3(flat.normalized().x, clampf(cam_dir.y, 0.0, 0.35), flat.normalized().z).normalized()
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD


func _aim_point(target: Node3D) -> Vector3:
	var h := 1.0
	var mh = target.get("model_height")
	if mh != null:
		h = float(mh)
	return target.global_position + Vector3(0.0, h * 0.5, 0.0)


## Controller aim assist: the living enemy closest to the centre of the view
## within a narrow cone (and in range, with line of sight).
const AIM_ASSIST_DEG := 13.0
const AIM_ASSIST_RANGE := 45.0

func _aim_assist_target(from: Vector3, dir: Vector3) -> Node3D:
	var best: Node3D = null
	var best_angle := deg_to_rad(AIM_ASSIST_DEG)
	var flat_dir := Vector3(dir.x, 0.0, dir.z).normalized()
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e):
			continue
		var hp: Variant = node.get("hp")
		if hp != null and float(hp) <= 0.0:
			continue
		var to := _aim_point(e) - global_position
		if to.length() > AIM_ASSIST_RANGE:
			continue
		var flat := Vector3(to.x, 0.0, to.z).normalized()
		var angle := flat_dir.angle_to(flat)
		if angle < best_angle and _clear_shot(e):
			best_angle = angle
			best = e
	return best


func _clear_shot(e: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 0.6, 0)
	var q := PhysicsRayQueryParameters3D.create(from, _aim_point(e), 1)
	return space.intersect_ray(q).is_empty()


func _enemy_under_crosshair(from: Vector3, dir: Vector3) -> Node3D:
	var space := get_world_3d().direct_space_state
	if space == null:
		return null
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, 1 | 4)
	var exclude: Array[RID] = [get_rid()]
	query.exclude = exclude
	var hit := space.intersect_ray(query)
	var other := hit.get("collider") as Node3D
	if other != null and other.is_in_group("enemies"):
		return other
	return null


# --- slime skills -----------------------------------------------------------

## Foxfire Burst: an expanding ring of fire that scorches everything close.
func _handle_skill() -> void:
	var id := "thorn_burst" if _has_skill("thorn_burst") else ("flame_burst" if _has_skill("flame_burst") else "")
	if id == "" or _skill_cool > 0.0:
		return
	if not Input.is_action_just_pressed("skill"):
		return
	var cost := _skill_num(id, "mana", 18.0)
	if not Game.spend_mana(cost):
		Events.toast.emit("Not enough lifeblood")
		return
	_skill_cool = maxf(0.05, _skill_num(id, "cooldown", 4.0))
	var radius := _skill_num(id, "radius", 5.0)
	var damage := _skill_num(id, "damage", 40.0)

	if id == "thorn_burst":
		_thorn_ring(radius)
		_damage_ring(radius, damage, str(Data.skill(id).get("element", "thorn")))
	else:
		_flame_ring(radius)
		_damage_ring(radius, damage, "fire")
	Events.sfx.emit("burst", global_position)


func _flame_ring(radius: float) -> void:
	var host := _host()
	if host == null:
		return
	var at := global_position

	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 10

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.42, 0.08, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission = Color("#ff7a1a")
	mat.emission_energy_multiplier = 3.0
	mat.disable_receive_shadows = true

	var ring := MeshInstance3D.new()
	ring.name = "FlameBurst"
	ring.mesh = torus
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(ring)
	ring.global_position = at + Vector3(0.0, 0.12, 0.0)
	ring.scale = Vector3(0.2, 1.0, 0.2)

	var light := OmniLight3D.new()
	light.light_color = Color("#ff8a3a")
	light.light_energy = 6.0
	light.omni_range = radius * 1.4
	host.add_child(light)
	light.global_position = at + Vector3(0.0, 0.6, 0.0)

	var t := create_tween()
	t.tween_property(ring, "scale", Vector3(radius, 1.0, radius), 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.5).set_delay(0.1)
	t.parallel().tween_property(light, "light_energy", 0.0, 0.5)
	t.parallel().tween_property(light, "omni_range", 0.0, 0.5)
	t.tween_callback(ring.queue_free)
	t.tween_callback(light.queue_free)


## Earthshatter: stone spikes erupt in a ring and a line ahead.
func _handle_burst() -> void:
	var id := "stone_surge" if _has_skill("stone_surge") else ("earthshatter" if _has_skill("earthshatter") else "")
	if id == "" or _burst_cool > 0.0:
		return
	if not Input.is_action_just_pressed("burst"):
		return
	var cost := _skill_num(id, "mana", 35.0)
	if not Game.spend_mana(cost):
		Events.toast.emit("Not enough lifeblood")
		return
	_burst_cool = maxf(0.05, _skill_num(id, "cooldown", 10.0))
	var radius := _skill_num(id, "radius", 8.0)
	var damage := _skill_num(id, "damage", 85.0)

	_stone_spikes(radius)
	_damage_ring(radius, damage, "earth")
	if camera_rig != null and is_instance_valid(camera_rig):
		camera_rig.shake(0.6)
	Events.sfx.emit("quake", global_position)


func _stone_spikes(radius: float) -> void:
	var host := _host()
	if host == null:
		return
	var ground := Game.height_at(global_position.x, global_position.z)
	var ahead := facing()
	if ahead.length_squared() < 0.001:
		ahead = Vector3.FORWARD

	# Five around the caster, five marching forward.
	for i in 5:
		var angle := TAU * float(i) / 5.0
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * (radius * 0.45)
		_spike(host, Vector3(global_position.x + offset.x, ground, global_position.z + offset.z), float(i) * 0.02)

	for i in 5:
		var dist := radius * (0.25 + 0.18 * float(i))
		var at := global_position + ahead * dist
		_spike(host, Vector3(at.x, Game.height_at(at.x, at.z), at.z), 0.12 + float(i) * 0.05)


func _spike(host: Node, at: Vector3, delay: float) -> void:
	var height := randf_range(1.0, 2.1)
	var prism := PrismMesh.new()
	prism.size = Vector3(randf_range(0.35, 0.65), height, randf_range(0.35, 0.65))

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#7d7a74")
	mat.roughness = 0.95
	mat.metallic = 0.0

	var spike := MeshInstance3D.new()
	spike.name = "Spike"
	spike.mesh = prism
	spike.material_override = mat
	host.add_child(spike)
	spike.global_position = Vector3(at.x, at.y - height * 0.9, at.z)
	spike.rotation.y = randf() * TAU

	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(spike, "global_position:y", at.y + height * 0.35, 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.45)
	tw.tween_property(spike, "global_position:y", at.y - height, 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(spike.queue_free)


## Thorn Burst: a ring of thorns punches out of the hide.
func _thorn_ring(radius: float) -> void:
	var host := _host()
	if host == null:
		return
	var count := 14
	for i in count:
		var angle := TAU * float(i) / float(count)
		for ring_i in 2:
			var r := radius * (0.45 + 0.4 * float(ring_i))
			var at := global_position + Vector3(cos(angle + ring_i * 0.2), 0.0, sin(angle + ring_i * 0.2)) * r
			at.y = Game.height_at(at.x, at.z)
			_thorn(host, at, 0.03 * float(ring_i) + randf() * 0.04, Vector3(cos(angle), 0.0, sin(angle)))


func _thorn(host: Node, at: Vector3, delay: float, out: Vector3) -> void:
	var height := randf_range(0.7, 1.2)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = randf_range(0.08, 0.14)
	cone.height = height
	cone.radial_segments = 5
	cone.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#6f7a3a").lerp(Color("#a3915e"), randf())
	mat.roughness = 0.8
	var thorn := MeshInstance3D.new()
	thorn.mesh = cone
	thorn.material_override = mat
	thorn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(thorn)
	thorn.global_position = at - Vector3(0.0, height, 0.0)
	# Lean outwards, like quills.
	thorn.rotation = Vector3(out.z * 0.5, 0.0, -out.x * 0.5)
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(thorn, "global_position:y", at.y + height * 0.3, 0.1) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.35)
	tw.tween_property(thorn, "global_position:y", at.y - height, 0.3)
	tw.tween_callback(thorn.queue_free)


# --- Tendril Lash ----------------------------------------------------------

const LASH_MAX_TARGETS := 3

## A short-range whip in the aim direction. Hits up to three creatures in a
## cone; holding attack keeps lashing at the skill's cooldown.
func _handle_lash() -> void:
	if _attack_cool > 0.0 or not Input.is_action_pressed("attack"):
		return
	var info := Data.skill("tendril_lash")
	_attack_cool = maxf(0.05, float(info.get("cooldown", 0.42)))
	_since_attack = 0.0
	var reach := float(info.get("range", 4.4))
	var arc := deg_to_rad(float(info.get("arc", 75.0)) * 0.5)
	var damage := float(info.get("damage", 16.0))
	var element := str(info.get("element", "physical"))

	var origin := global_position + Vector3(0.0, 0.5, 0.0)
	var dir := _aim_direction(origin)
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		dir = facing()
	dir = dir.normalized()
	body.rotation.y = atan2(-dir.x, -dir.z)

	var hits: Array = []
	for node in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("villagers"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e) or not node.has_method("take_hit"):
			continue
		if "state" in node and str(node.get("state")) == "DEAD":
			continue
		var to := e.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		var size := 0.6 + float(node.get("model_height")) * 0.25 if "model_height" in node else 0.6
		if dist > reach + size:
			continue
		if dist > 0.4 and dir.angle_to(to / dist) > arc:
			continue
		hits.append([dist, node])
	hits.sort_custom(func(a, b): return a[0] < b[0])

	var tip := origin + dir * reach
	if not hits.is_empty():
		var first := hits[0][1] as Node3D
		tip = first.global_position + Vector3(0.0, 0.5, 0.0)
	for i in mini(hits.size(), LASH_MAX_TARGETS):
		(hits[i][1] as Node).call("take_hit", damage, element, global_position)
	_lash_visual(origin, tip)
	Events.sfx.emit("shoot" if hits.is_empty() else "enemy_hit", global_position)
	Inputs.rumble(0.15, 0.1 if hits.is_empty() else 0.35, 0.07)
	if slime != null:
		slime.hit(origin + dir * 0.5, 0.3)


func _lash_visual(from: Vector3, to: Vector3) -> void:
	var host := _host()
	if host == null:
		return
	var length := maxf(0.5, from.distance_to(to))
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.035
	mesh.bottom_radius = 0.11
	mesh.height = 1.0
	mesh.radial_segments = 6
	var mat := StandardMaterial3D.new()
	# A jelly pseudopod flicked out of the body, same sky blue as the slime.
	mat.albedo_color = Color(0.62, 0.84, 0.98, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color("#5aa8e8")
	mat.emission_energy_multiplier = 0.8
	var whip := MeshInstance3D.new()
	whip.mesh = mesh
	whip.material_override = mat
	whip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pivot := Node3D.new()
	host.add_child(pivot)
	pivot.add_child(whip)
	pivot.global_position = from
	pivot.look_at(to, Vector3.UP)
	# The cylinder's axis is +Y; lay it along the pivot's -Z, starting at the pivot.
	whip.rotation.x = -PI * 0.5
	whip.position = Vector3(0.0, 0.0, -0.5)
	pivot.scale = Vector3(1.0, 1.0, 0.05)
	var tw := create_tween()
	tw.tween_property(pivot, "scale", Vector3(1.0, 1.0, length), 0.07) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pivot, "scale", Vector3(0.6, 0.6, 0.05), 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(pivot.queue_free)


func _damage_ring(radius: float, damage: float, element: String) -> void:
	var at := global_position
	for node in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("villagers"):
		if node == null or not is_instance_valid(node):
			continue
		var e := node as Node3D
		if e == null or not node.has_method("take_hit"):
			continue
		var flat := Vector3(e.global_position.x - at.x, 0.0, e.global_position.z - at.z)
		if flat.length() <= radius:
			node.call("take_hit", damage, element, at)


func _skill_num(id: String, key: String, fallback: float) -> float:
	var d := Data.skill(id)
	if d.has(key):
		return float(d[key])
	return fallback


## Footfalls: the slime squelches as it rolls along; other shapes thud.
func _tick_steps(delta: float) -> void:
	if _dead or not is_on_floor() or _dash_time > 0.0:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < 1.5:
		_step_dist = minf(_step_dist, STEP_LENGTH * 0.6)
		return
	_step_dist += speed * delta
	var stride := STEP_LENGTH
	var forms := _forms()
	var is_slime := forms == null or bool(forms.call("is_slime"))
	if not is_slime:
		stride = STEP_LENGTH * 1.25
	if _step_dist < stride:
		return
	_step_dist = 0.0
	Events.sfx.emit("squelch" if is_slime else "step", global_position - Vector3(0.0, COLLISION_RADIUS, 0.0))


func _host() -> Node:
	var host := get_tree().current_scene
	if host == null:
		host = get_parent()
	return host


## Flattened forward of the visual body (models face -Z), for aiming/arcs.
func facing() -> Vector3:
	var dir := Vector3.FORWARD
	if body != null and is_instance_valid(body):
		dir = -body.global_transform.basis.z
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return Vector3.FORWARD
	return dir.normalized()


func _forms() -> Node:
	var node := get_node_or_null("Forms")
	if node != null and node.has_method("is_slime"):
		return node
	return null


func _morphing() -> bool:
	var forms := _forms()
	return forms != null and forms.has_method("is_morphing") and bool(forms.call("is_morphing"))


# --- lock-on ----------------------------------------------------------------

var _switch_cool := 0.0

func _handle_lock_on() -> void:
	_switch_cool = maxf(0.0, _switch_cool - get_physics_process_delta_time())
	if camera_rig != null and is_instance_valid(camera_rig) and camera_rig.lock_target != null \
			and not input_locked and not _dead and _switch_cool <= 0.0:
		# Flick the right stick (or move the mouse hard) to hop to the next
		# enemy on that side while locked on.
		var flick := Input.get_action_raw_strength("look_right") - Input.get_action_raw_strength("look_left")
		if absf(flick) > 0.8:
			var next := _side_enemy(camera_rig.lock_target, signf(flick))
			if next != null:
				camera_rig.lock_target = next
				Inputs.rumble(0.25, 0.0, 0.05)
			_switch_cool = 0.35
	if not Input.is_action_just_pressed("lock_on") or input_locked or _dead:
		return
	if camera_rig == null or not is_instance_valid(camera_rig):
		return

	if camera_rig.lock_target != null and is_instance_valid(camera_rig.lock_target):
		camera_rig.lock_target = null
		return
	camera_rig.lock_target = _nearest_front_enemy()


func _nearest_front_enemy() -> Node3D:
	var cam_pos := global_position
	var cam_fwd := -global_transform.basis.z
	if camera_rig != null and is_instance_valid(camera_rig):
		if camera_rig.camera != null and is_instance_valid(camera_rig.camera):
			cam_pos = camera_rig.camera.global_position
			cam_fwd = -camera_rig.camera.global_transform.basis.z
		else:
			cam_fwd = camera_rig.forward_flat()

	var best: Node3D = null
	var best_dist := 25.0
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e):
			continue
		var hp: Variant = node.get("hp")
		if hp != null and float(hp) <= 0.0:
			continue
		var dist := cam_pos.distance_to(e.global_position)
		if dist > 25.0:
			continue
		var dir := (e.global_position + Vector3(0.0, 0.9, 0.0) - cam_pos).normalized()
		if cam_fwd.dot(dir) <= 0.5:
			continue
		if dist < best_dist:
			best_dist = dist
			best = e
	return best


func _side_enemy(current: Node3D, side: float) -> Node3D:
	var right := camera_rig.right_flat()
	var best: Node3D = null
	var best_score := INF
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == null or e == current or not is_instance_valid(e):
			continue
		var hp: Variant = node.get("hp")
		if hp != null and float(hp) <= 0.0:
			continue
		if global_position.distance_to(e.global_position) > 30.0:
			continue
		var lateral := (e.global_position - current.global_position).dot(right) * side
		if lateral <= 0.5:
			continue
		var score := lateral + current.global_position.distance_to(e.global_position) * 0.3
		if score < best_score:
			best_score = score
			best = e
	return best


func _tick_lock_on() -> void:
	if camera_rig == null or not is_instance_valid(camera_rig):
		return
	var t := camera_rig.lock_target
	if t == null:
		return
	if not is_instance_valid(t):
		camera_rig.lock_target = null
		return
	var hp: Variant = t.get("hp")
	if hp != null and float(hp) <= 0.0:
		camera_rig.lock_target = null
		return
	if global_position.distance_to(t.global_position) > 35.0:
		camera_rig.lock_target = null


func _regen(delta: float) -> void:
	if _dead or _since_attack < REGEN_DELAY:
		return
	var mana_max: float = float(Game.state.get("mana_max", 60.0))
	var mana: float = float(Game.state.get("mana", 0.0))
	if mana < mana_max:
		Game.state.mana = minf(mana_max, mana + MANA_REGEN * delta)


func _on_damaged(_amount: float) -> void:
	Events.sfx.emit("hurt", global_position)
	Inputs.rumble(0.45, 0.7, 0.18)
	if slime == null:
		return
	_flash = 0.15
	slime.set_emission(Color("#ff2a2a"), 2.5)
	var from := global_position - (-body.global_transform.basis.z) * 2.0
	var near := _nearest_threat()
	if near != null:
		from = near.global_position
	slime.hit(from, 1.0)
	if camera_rig != null and is_instance_valid(camera_rig):
		camera_rig.shake(0.25)


func _nearest_threat() -> Node3D:
	var best: Node3D = null
	var best_d := 6.0
	for e in get_tree().get_nodes_in_group("enemies"):
		var n := e as Node3D
		if n == null:
			continue
		var d := n.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


func _tick_flash(delta: float) -> void:
	if _flash <= 0.0:
		return
	_flash = maxf(0.0, _flash - delta)
	if _flash <= 0.0 and slime != null:
		slime.set_emission(EMISSION_COLOR, 0.25)


func _on_died() -> void:
	if _dead:
		return
	_dead = true
	input_locked = true
	velocity = Vector3.ZERO
	_dash_time = 0.0
	if body != null:
		var tween := create_tween()
		tween.tween_property(body, "scale", Vector3(0.05, 0.05, 0.05), 0.6) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await tween.finished
	await get_tree().create_timer(1.5).timeout
	if not is_inside_tree():
		return
	_respawn()


func _respawn() -> void:
	var pos := respawn_point
	var built: Array = Game.state.get("built", [])
	if built.has("hearth"):
		pos = Game.design_position("hearth")
	teleport(pos)
	Game.state.hp = float(Game.state.get("hp_max", 100.0))
	Game.state.mana = float(Game.state.get("mana_max", 60.0))
	if body != null:
		body.scale = Vector3.ONE
	_scale_vel = Vector3.ZERO
	_flash = 0.0
	if slime != null:
		slime.set_emission(EMISSION_COLOR, 0.25)
	_dead = false
	input_locked = false
	Events.player_respawned.emit()


func _has_skill(id: String) -> bool:
	var skills: Dictionary = Game.state.get("skills", {})
	return bool(skills.get(id, false))


## Move the player instantly and keep the camera from lagging behind.
func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_dash_time = 0.0
	_jump_buffer = 0.0
	_coyote = 0.0
	reset_physics_interpolation()
	if camera_rig != null and is_instance_valid(camera_rig):
		camera_rig.global_position = pos + Vector3(0.0, 1.1, 0.0)
		camera_rig.reset_physics_interpolation()


## Short-lived water projectile. Area-based so it can hit enemies and terrain
## without needing its own physics body handling.
class WaterBolt extends Area3D:
	var direction := Vector3.FORWARD
	var speed := 32.0
	var life := 1.6
	var damage := 18.0
	var owner_node: Node3D = null

	var _shape: SphereShape3D = null

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 1 | 4
		monitoring = true
		monitorable = false
		set_physics_process(true)

		_shape = SphereShape3D.new()
		_shape.radius = 0.25
		var col := CollisionShape3D.new()
		col.shape = _shape
		add_child(col)

		var sphere := SphereMesh.new()
		sphere.radius = 0.22
		sphere.height = 0.44
		sphere.radial_segments = 16
		sphere.rings = 8

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#7fdcff")
		mat.emission_enabled = true
		mat.emission = Color("#7fdcff")
		mat.emission_energy_multiplier = 2.2
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

		var mesh := MeshInstance3D.new()
		mesh.mesh = sphere
		mesh.material_override = mat
		add_child(mesh)

		var light := OmniLight3D.new()
		light.light_color = Color("#7fdcff")
		light.light_energy = 1.8
		light.omni_range = 3.0
		add_child(light)

		body_entered.connect(_on_body_entered)

	func _physics_process(delta: float) -> void:
		var step := direction * speed * delta
		if _blocked_by(global_position + step):
			return
		global_position += step
		life -= delta
		if life <= 0.0:
			queue_free()

	## Swept shape query so the bolt cannot tunnel through thin walls between
	## physics ticks; body_entered still handles anything the query misses.
	func _blocked_by(at: Vector3) -> bool:
		var state := get_world_3d().direct_space_state
		if state == null:
			return false
		var params := PhysicsShapeQueryParameters3D.new()
		params.shape = _shape
		params.transform = Transform3D(Basis.IDENTITY, at)
		params.collision_mask = 1 | 4
		var exclude: Array[RID] = [get_rid()]
		params.exclude = exclude
		var hits := state.intersect_shape(params, 4)
		for hit: Dictionary in hits:
			var other: Node = hit.get("collider") as Node
			if other == null or other == owner_node:
				continue
			_impact(other)
			return true
		return false

	func _impact(other: Node) -> void:
		if is_queued_for_deletion():
			return
		if other != null and other.has_method("take_hit"):
			other.call("take_hit", damage, "water", global_position)
		queue_free()

	func _on_body_entered(other: Node3D) -> void:
		if other == owner_node:
			return
		_impact(other)

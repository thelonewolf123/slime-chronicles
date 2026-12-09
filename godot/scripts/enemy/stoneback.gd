extends Enemy
## Stoneback, the Dam-King (STORY.md, Chapter 3): the first great battle.
##
## Stone plates armour its front and flanks: hits there deal a quarter damage.
## The roots that grow between its plates glow on its back: hits from behind
## deal full damage. After its Ground Slam it is stuck in the earth for a few
## seconds with every root exposed (x1.6 from any side).
##
## It controls the ground: Rising Earth throws a line of stone pillars at the
## player, and from the second phase a Stone Cage rings the player in pillars.
## Pillars are solid and block movement until they sink again.
##
## Defeat does not kill it: it falls and stays, so the story can offer the
## choice to absorb or spare it.

const FRONT_MULT := 0.25
const BACK_MULT := 1.0
const EXPOSED_MULT := 1.6
const BEHIND_DOT := -0.3          ## hit direction vs facing that counts as "behind"
const EXPOSE_TIME := 2.8

const EARTH_COOLDOWN := 7.0
const EARTH_MIN := 6.0
const EARTH_MAX := 30.0
const EARTH_STEP := 2.6
const EARTH_COUNT := 8
const CAGE_COOLDOWN := 11.0
const CAGE_RADIUS := 3.1
const CAGE_COUNT := 9
const TELEGRAPH_TIME := 0.75
const PILLAR_HEIGHT := 3.6
const PILLAR_RADIUS := 0.85
const PILLAR_LIFE := 4.2
const PILLAR_HIT_RADIUS := 1.45

var _exposed := 0.0
var _earth_cd := 4.0
var _cage_cd := 6.0
var _roots: Node3D = null
var _root_mats: Array[StandardMaterial3D] = []
var _root_light: OmniLight3D = null
var _pillars: Array[Node3D] = []
var _hinted_armour := false
var _hinted_exposed := false


func _ready() -> void:
	super._ready()
	_build_roots()


func _exit_tree() -> void:
	super._exit_tree()
	for p in _pillars:
		if is_instance_valid(p):
			p.queue_free()
	_pillars.clear()


func _physics_process(delta: float) -> void:
	if _state != State.DEAD and not dormant:
		_exposed = maxf(0.0, _exposed - delta)
		_earth_cd = maxf(0.0, _earth_cd - delta)
		_cage_cd = maxf(0.0, _cage_cd - delta)
	super._physics_process(delta)
	_update_roots(delta)


## What the boss bar shows under the name.
func boss_status() -> String:
	if _state == State.DEAD:
		return ""
	if _exposed > 0.0:
		return "ROOTS EXPOSED: strike now"
	return "Armoured: strike the glowing roots on its back"


func is_exposed() -> bool:
	return _exposed > 0.0


# --- armour -----------------------------------------------------------------

func take_hit(amount: float, element: String, from: Vector3) -> void:
	if _state == State.DEAD or dormant:
		return
	var mult := FRONT_MULT
	if _exposed > 0.0:
		mult = EXPOSED_MULT
	elif _is_behind(from):
		mult = BACK_MULT
	if mult == FRONT_MULT and not _hinted_armour and _invuln_timer <= 0.0:
		_hinted_armour = true
		Events.toast.emit("The blow glances off its stone plates. Get behind it, to the roots.")
	super.take_hit(amount * mult, element, from)


func _is_behind(from: Vector3) -> bool:
	var to_from := from - global_position
	to_from.y = 0.0
	if to_from.length_squared() < 0.01:
		return false
	return _forward().dot(to_from.normalized()) < BEHIND_DOT


# --- attacks ----------------------------------------------------------------

func _state_chase(delta: float, p: Node3D) -> void:
	if p != null and _can_attack():
		var dist := _flat_dist_to(p.global_position)
		if _phase >= 1 and _cage_cd <= 0.0 and dist <= EARTH_MAX:
			_cage_cd = CAGE_COOLDOWN * _cooldown_mult
			_earth_cd = maxf(_earth_cd, 2.0)
			_stone_cage(p.global_position)
		elif _earth_cd <= 0.0 and dist >= EARTH_MIN and dist <= EARTH_MAX:
			_earth_cd = EARTH_COOLDOWN * _cooldown_mult
			_rising_earth(p.global_position)
	super._state_chase(delta, p)


func _state_slam(delta: float) -> void:
	var before := _state
	super._state_slam(delta)
	if _state != before:
		_expose()


## Stuck in the ground after a slam: stay put while the roots are exposed.
func _state_recover(delta: float) -> void:
	if _exposed > 0.0:
		_brake(delta)
		return
	super._state_recover(delta)


func _expose() -> void:
	_exposed = EXPOSE_TIME
	_model.play_once(["HitReact", "Duck", "Idle"], "Idle")
	if not _hinted_exposed:
		_hinted_exposed = true
		Events.toast.emit("Its slam left it stuck. The roots are exposed!")


func _rising_earth(target: Vector3) -> void:
	_model.play_once(["Punch", "Weapon", "Idle"], "Idle")
	Events.sfx.emit("quake", global_position)
	var dir := target - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.01:
		dir = _forward()
	dir = dir.normalized()
	for i in EARTH_COUNT:
		var at := global_position + dir * (3.0 + EARTH_STEP * float(i))
		_pillar(at, TELEGRAPH_TIME + 0.09 * float(i))


func _stone_cage(target: Vector3) -> void:
	_model.play_once(["Wave", "Punch", "Idle"], "Idle")
	Events.sfx.emit("quake", target)
	Events.toast.emit("The ground rises around you!")
	for i in CAGE_COUNT:
		var angle := TAU * float(i) / float(CAGE_COUNT)
		var at := target + Vector3(cos(angle), 0.0, sin(angle)) * CAGE_RADIUS
		_pillar(at, TELEGRAPH_TIME, false)


## A telegraphed pillar: a glowing crack, then stone bursts up and stays solid
## for a while. `hurts`: damages the player standing on it as it rises.
func _pillar(at: Vector3, delay: float, hurts := true) -> void:
	var host := get_parent()
	if host == null:
		return
	at.y = Game.height_at(at.x, at.z)

	var mark := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = PILLAR_RADIUS * 1.25
	disc.bottom_radius = PILLAR_RADIUS * 1.25
	disc.height = 0.04
	mark.mesh = disc
	mark.material_override = _glow_material(Color("#ff9a4a"))
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mark)
	mark.global_position = at + Vector3(0.0, 0.06, 0.0)

	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = PILLAR_RADIUS
	shape.height = PILLAR_HEIGHT
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, PILLAR_HEIGHT * 0.5, 0.0)
	col.disabled = true
	body.add_child(col)

	var rock := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = PILLAR_RADIUS * 0.45
	mesh.bottom_radius = PILLAR_RADIUS
	mesh.height = PILLAR_HEIGHT
	mesh.radial_segments = 6
	mesh.rings = 1
	rock.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#77736a").lerp(Color("#8d877c"), randf())
	mat.roughness = 0.95
	rock.material_override = mat
	rock.position = Vector3(0.0, PILLAR_HEIGHT * 0.5, 0.0)
	rock.rotation.y = randf() * TAU
	body.add_child(rock)
	host.add_child(body)
	body.global_position = at - Vector3(0.0, PILLAR_HEIGHT + 0.2, 0.0)
	body.visible = false
	_pillars.append(body)

	var t := create_tween()
	t.tween_interval(delay)
	t.tween_callback(func() -> void:
		if not is_instance_valid(body):
			return
		body.visible = true
		col.disabled = false
		if is_instance_valid(mark):
			mark.queue_free()
		_pillar_rise_hit(at, hurts))
	t.tween_property(body, "global_position:y", at.y - 0.15, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(PILLAR_LIFE)
	t.tween_property(body, "global_position:y", at.y - PILLAR_HEIGHT - 0.3, 0.6) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		_pillars.erase(body)
		if is_instance_valid(body):
			body.queue_free())


func _pillar_rise_hit(at: Vector3, hurts: bool) -> void:
	_shake_camera(0.25)
	var p := _player()
	if p == null or not _player_alive():
		return
	var flat := Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length()
	if flat > PILLAR_HIT_RADIUS:
		return
	# Thrown clear of the stone either way, so nobody ends up inside a pillar.
	var away := Vector3(p.global_position.x - at.x, 0.0, p.global_position.z - at.z)
	if away.length_squared() < 0.01:
		away = Vector3(1.0, 0.0, 0.0)
	if p is CharacterBody3D:
		var body := p as CharacterBody3D
		body.velocity = away.normalized() * 9.0 + Vector3(0.0, 7.0, 0.0)
	if hurts:
		Game.damage(damage * 0.8)
		Events.sfx.emit("enemy_attack", at)


# --- defeat -----------------------------------------------------------------

## It falls, but it is not dead: the body stays for the choice that follows.
func _sink_and_free() -> void:
	for p in _pillars:
		if is_instance_valid(p):
			p.queue_free()
	_pillars.clear()
	_exposed = 0.0


# --- the glowing roots --------------------------------------------------------

func _build_roots() -> void:
	_roots = Node3D.new()
	_roots.name = "Roots"
	add_child(_roots)
	var h := model_height
	# The Stoneback model grows its own roots up its back (material
	# "RootGlow"): pulse those. Any other model gets stand-in glowing capsules.
	if _model != null:
		for mi in _model.find_children("*", "MeshInstance3D", true, false):
			var mesh_inst := mi as MeshInstance3D
			if mesh_inst.mesh == null:
				continue
			for i in mesh_inst.mesh.get_surface_count():
				var m := mesh_inst.get_active_material(i) as BaseMaterial3D
				if m == null or not m.resource_name.begins_with("RootGlow"):
					continue
				var glow := m.duplicate() as StandardMaterial3D
				if glow == null:
					continue
				glow.emission_enabled = true
				glow.emission = Color("#ff6a3a")
				mesh_inst.set_surface_override_material(i, glow)
				_root_mats.append(glow)
	if _root_mats.is_empty():
		for i in 4:
			var root := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = h * 0.045
			cap.height = h * 0.42
			root.mesh = cap
			var mat := _glow_material(Color("#ff6a3a"))
			_root_mats.append(mat)
			root.material_override = mat
			root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var side := (float(i) - 1.5) * h * 0.09
			# The back of the model is -Z (models face +Z).
			root.position = Vector3(side, h * (0.55 + 0.04 * float(i % 2)), -h * 0.27 - 0.05 * float(i))
			root.rotation = Vector3(deg_to_rad(70.0), 0.0, deg_to_rad(side * 14.0))
			_roots.add_child(root)
	_root_light = OmniLight3D.new()
	_root_light.light_color = Color("#ff7a3a")
	_root_light.omni_range = h * 0.9
	_root_light.light_energy = 0.6
	_root_light.position = Vector3(0.0, h * 0.7, -h * 0.32)
	_roots.add_child(_root_light)


func _update_roots(_delta: float) -> void:
	if _roots == null or _model == null:
		return
	_roots.rotation.y = _model.rotation.y
	var t := Time.get_ticks_msec() / 1000.0
	var energy := 0.9 + sin(t * 3.0) * 0.3
	if _exposed > 0.0:
		energy = 4.0 + sin(t * 14.0) * 1.2
	if _state == State.DEAD:
		energy = 0.15  # the light goes out of it
	for mat in _root_mats:
		mat.emission_energy_multiplier = energy
	_root_light.light_energy = energy * 0.6

class_name TimeControl
extends Node
## Fast-forward and resting. Speeds the whole sim (clock, light, villagers,
## crops, building) through Sim.speed, so time skipped is time really lived.
##   - Speed: 1× / 2× / 4× / 8×, cycled with T or Pause › Time. Drops back to
##     1× on its own when someone talks, a scene plays or danger comes close.
##   - Rest: at night, beside a lit hearth or a bed, "Rest until morning" runs
##     the night at high speed behind a dimmed screen, healing Ethan.

const SPEEDS: Array[float] = [1.0, 2.0, 4.0, 8.0]
const REST_SPEED := 72.0          ## a 9 h night in about 6 s
const REST_STEPS := 14            ## sim steps per frame allowed while resting
const NORMAL_STEPS := 8
const REST_RANGE := 3.5           ## how close to a hearth or bed (m)
const WAKE_HOUR := 6.0
const NIGHT_FROM := 19.0
const NIGHT_UNTIL := 5.0
const NEAR_DANGER := 10.0         ## any live enemy this close
const HUNT_DANGER := 30.0         ## an enemy that is hunting, this close
const CALM := ["IDLE", "PATROL", "RETURN", "FLEE", "NONE"]

signal changed

var level := 0
var resting := false

var _check := 0.0
var _last_hour := 0.0
var _interact: Interactable
var _layer: CanvasLayer
var _dim: ColorRect
var _rest_label: Label
var _badge: Label


func _ready() -> void:
	add_to_group("time_control")
	_interact = Interactable.new()
	_interact.name = "RestSpot"
	_interact.prompt_text = "Rest until morning"
	_interact.radius = REST_RANGE
	_interact.require_facing = false
	_interact.enabled = false
	_interact.priority = -1
	add_child(_interact)
	_interact.interacted.connect(func(_p: Node3D) -> void: start_rest())
	_build_ui()
	Events.player_damaged.connect(_on_damaged)


# --- speed -------------------------------------------------------------------

func speed() -> float:
	return SPEEDS[level]


## Next speed (wraps back to 1×). Refused while it is not safe to hurry.
func cycle() -> void:
	if resting:
		return
	var next := (level + 1) % SPEEDS.size()
	if next > 0:
		var why := blocked_reason()
		if why != "":
			Events.toast.emit("Time can't be hurried: %s" % why)
			return
	set_level(next)
	Events.toast.emit("Time ×%d" % int(speed()) if level > 0 else "Time back to normal")


func set_level(value: int) -> void:
	level = clampi(value, 0, SPEEDS.size() - 1)
	_apply()


func _apply() -> void:
	Sim.speed = REST_SPEED if resting else speed()
	Sim.max_steps_per_frame = REST_STEPS if resting else NORMAL_STEPS
	_badge.visible = level > 0 and not resting
	_badge.text = "▶▶  ×%d" % int(speed())
	changed.emit()


## Why time can't run fast right now, or "" when it can.
func blocked_reason() -> String:
	var main := get_parent()
	if main != null:
		var dialogue: Variant = main.get("dialogue")
		if dialogue != null and dialogue.is_open():
			return "someone is talking"
	if _danger():
		return "danger is near"
	return ""


func _danger() -> bool:
	if Game.player == null or not is_instance_valid(Game.player):
		return false
	var at: Vector3 = Game.player.global_position
	for e in get_tree().get_nodes_in_group("enemies"):
		var enemy := e as Node3D
		if enemy == null or not enemy.is_inside_tree() or float(enemy.get("hp")) <= 0.0:
			continue
		var d := enemy.global_position.distance_to(at)
		if d < NEAR_DANGER or (d < HUNT_DANGER and not str(enemy.get("state")) in CALM):
			return true
	return false


# --- rest ----------------------------------------------------------------------

static func is_night(hour: float) -> bool:
	return hour >= NIGHT_FROM or hour < NIGHT_UNTIL


## The nearest lit hearth or finished bed-building within reach, or INF.
func rest_spot(at: Vector3) -> Vector3:
	var best := Vector3.INF
	if Sim.world == null:
		return best
	var best_d := REST_RANGE + 2.0
	var sites := Sim.world.store("sites")
	for key in sites:
		var site: Dictionary = sites[key]
		if str(site.get("state", "")) != "complete":
			continue
		var provides: Dictionary = Defs.design(str(site.get("design", ""))).get("provides", {})
		if not (bool(provides.get("hearth", false)) or int(provides.get("beds", 0)) > 0):
			continue
		var p := Items.vec(site.get("pos", []))
		var d := Vector2(p.x - at.x, p.z - at.z).length() - ConstructionSystem.site_radius(Sim.world, int(key))
		if d < best_d:
			best_d = d
			best = p
	return best


## Why Ethan can't rest here and now, or "".
func rest_blocked() -> String:
	if Sim.world == null or Game.player == null:
		return "not now"
	if not is_night(Sim.world.clock.hour_f()):
		return "it isn't night yet"
	if rest_spot(Game.player.global_position) == Vector3.INF:
		return "rest beside a fire or a bed"
	return blocked_reason()


func start_rest() -> void:
	if resting:
		return
	var why := rest_blocked()
	if why != "":
		Events.toast.emit("Can't rest: %s" % why)
		return
	resting = true
	_last_hour = Sim.world.clock.hour_f()
	Game.player.set("input_locked", true)
	if Game.player.has_method("stop"):
		Game.player.call("stop")
	_apply()


func stop_rest(why := "") -> void:
	if not resting:
		return
	resting = false
	if Game.player != null and is_instance_valid(Game.player):
		Game.player.set("input_locked", false)
	_apply()
	if why != "":
		Events.toast.emit(why)


func _on_damaged(_amount: float) -> void:
	if resting:
		stop_rest("You were woken by an attack!")
	elif level > 0:
		set_level(0)
		Events.toast.emit("Time back to normal: you were hurt")


# --- frame -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("time_speed") and not event.is_echo() and not get_tree().paused:
		cycle()
		get_viewport().set_input_as_handled()
	elif resting and (event.is_action_pressed("dash") or event.is_action_pressed("ui_cancel")):
		stop_rest("You got up early")
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if Sim.world == null:
		return
	var hour := Sim.world.clock.hour_f()
	if resting:
		_tick_rest(delta, hour)
	else:
		_dim.color.a = move_toward(_dim.color.a, 0.0, delta * 2.0)
		_rest_label.visible = false
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.25
	if level > 0 and not resting:
		var why := blocked_reason()
		if why != "":
			set_level(0)
			Events.toast.emit("Time back to normal: %s" % why)
	_sync_rest_prompt(hour)


func _tick_rest(delta: float, hour: float) -> void:
	_dim.color.a = move_toward(_dim.color.a, 0.78, delta * 1.5)
	_rest_label.visible = true
	_rest_label.text = "Resting…   %02d:%02d\n%s to get up" % [
		int(hour), int(fmod(hour, 1.0) * 60.0), Inputs.label("dash")]
	# Recover over the night: a full bar after about 8 game hours.
	var slept := fposmod(hour - _last_hour, 24.0)
	_last_hour = hour
	if slept < 3.0:
		var share := slept / 8.0
		Game.heal(float(Game.state.get("hp_max", 100.0)) * share)
		var mana_max := float(Game.state.get("mana_max", 60.0))
		Game.state.mana = minf(mana_max, float(Game.state.get("mana", 0.0)) + mana_max * share)
	if hour >= WAKE_HOUR and hour < 12.0:
		stop_rest("Morning. Ethan wakes rested.")
	elif _danger():
		stop_rest("Something is coming — Ethan wakes!")


func _sync_rest_prompt(hour: float) -> void:
	var player := Game.player
	if resting or player == null or not is_instance_valid(player) or not is_night(hour):
		_interact.enabled = false
		return
	var spot := rest_spot(player.global_position)
	_interact.enabled = spot != Vector3.INF
	if _interact.enabled:
		# Sit the prompt between Ethan and the fire so it is always in reach.
		var p: Vector3 = player.global_position
		_interact.global_position = p + (spot - p).limit_length(1.0)


# --- ui ----------------------------------------------------------------------

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 40
	add_child(_layer)
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.03, 0.08, 0.0)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_dim)
	_rest_label = Label.new()
	_rest_label.set_anchors_preset(Control.PRESET_CENTER)
	_rest_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_rest_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_rest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rest_label.add_theme_font_size_override("font_size", 26)
	_rest_label.add_theme_color_override("font_color", Color(0.93, 0.9, 0.82))
	_rest_label.visible = false
	_layer.add_child(_rest_label)
	_badge = Label.new()
	_badge.anchor_left = 1.0
	_badge.anchor_right = 1.0
	_badge.offset_left = -130.0
	_badge.offset_right = -24.0
	_badge.offset_top = 22.0
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_badge.add_theme_font_size_override("font_size", 20)
	_badge.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	_badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_badge.add_theme_constant_override("outline_size", 5)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.visible = false
	_layer.add_child(_badge)

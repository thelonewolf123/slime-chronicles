class_name NPC
extends CharacterBody3D
## A villager: capsule body, animated CreatureModel, a billboard name tag that
## fades in near the player, and an Interactable that starts dialogue.
##
## Movement is schedule-driven through `routine` (entries of
## [hour, place, dx, dz, activity]). When there is no routine the old
## IDLE/WANDER loop around `home` is used. TALK and GREET always interrupt and
## the schedule resumes afterwards.

signal talked(npc: NPC)

enum State { IDLE, WANDER, TALK, GREET, TRAVEL, ACT }

const GRAVITY := 24.0
const WALK_SPEED := 1.4
const AI_WALK_SPEED := 1.6
const AI_RUN_SPEED := 3.0
const TURN_SPEED := 7.0
const DIALOGUE_TURN_SPEED := 5.0
const IDLE_TIME_MIN := 2.0
const IDLE_TIME_MAX := 5.0
const WANDER_GIVE_UP := 6.0
const BLOCKED_SPEED := 0.35
const BLOCKED_GIVE_UP := 0.2
const GREET_RADIUS := 5.0
const GREET_FORGET_RADIUS := 6.0
const GREET_COOLDOWN := 20.0
const GREET_TIME := 1.4
const LABEL_RADIUS := 12.0
const LABEL_FADE_SPEED := 6.0

const ARRIVE_RADIUS := 2.0
const REPATH_TIME := 2.0
const RUN_DISTANCE := 40.0
const TELEPORT_DISTANCE := 120.0
const TELEPORT_PLAYER_RADIUS := 60.0
const FAR_UPDATE_DISTANCE := 80.0
const ACTIVITY_RADIUS := 4.0
const PATROL_RADIUS := 15.0
const PATROL_POINTS := 3
const WORK_MIN := 3.0
const WORK_MAX := 5.0
const SLEEP_HOUR := 20
const WAKE_HOUR := 6
const SIT_DROP := 0.25

@export var npc_id: String = ""
@export var display_name: String = ""
@export var model_path: String = ""
@export var model_height := 1.75
@export var tint: Dictionary = {}
@export var label_color := Color("#ffd58a")
@export var lines: Array = []
@export var home: Vector3 = Vector3.ZERO
@export var wander_radius := 4.0
@export var greet_anim := "Wave"
@export var routine: Array = []

var _state: int = State.IDLE
var _model: CreatureModel = null
var _label: Label3D = null
var _sleep_label: Label3D = null
var _interactable: Interactable = null

var _idle_time := 0.0
var _wander_time := 0.0
var _wander_target := Vector3.ZERO
var _blocked_time := 0.0
var _greet_time := 0.0
var _greet_cooldown := 0.0
var _player_near := false

var _active_key := ""
var _target := Vector3.ZERO
var _activity := ""
var _activity_ready := false
var _run := false
var _path := PackedVector3Array()
var _path_i := 0
var _repath := 0.0
var _ai_frame := 0
var _act_timer := 0.0
var _act_wait := 0.0
var _act_target := Vector3.ZERO
var _patrol_points: Array[Vector3] = []
var _patrol_index := 0
var _work_yaw := 0.0
var _asleep := false


func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	add_to_group("npcs")
	if home == Vector3.ZERO:
		home = global_position
	_build_collision()
	_build_model()
	_build_label()
	_build_sleep_label()
	_build_interactable()
	_enter_idle()
	Events.dialogue_requested.connect(_on_dialogue_requested)
	Events.dialogue_finished.connect(_on_dialogue_finished)
	Events.dialogue_line_shown.connect(_on_line_shown)


func set_home(pos: Vector3) -> void:
	home = pos
	global_position = pos


## Update the schedule without moving the body (the director decides about
## teleports). Every in-flight state is reset so the new schedule takes over.
func apply_schedule(pos: Vector3, entries: Array) -> void:
	home = pos
	routine = entries
	_path = PackedVector3Array()
	_path_i = 0
	_repath = 0.0
	_active_key = ""
	_activity_ready = false
	_activity = ""
	_reset_pose()
	_enter_idle()


## Hide/show the NPC and stop it simulating while it is off-screen/story-wise
## absent. Asleep NPCs stay uninteractable even when shown again.
func set_available(value: bool) -> void:
	visible = value
	set_physics_process(value)
	set_process(value)
	collision_layer = 1 if value else 0
	if _interactable != null:
		_interactable.enabled = value and not _asleep
		if value:
			_interactable.prompt_text = "Sleeping" if _asleep else "Talk to " + display_name


func _physics_process(delta: float) -> void:
	_update_label(delta)
	_greet_cooldown = maxf(0.0, _greet_cooldown - delta)

	var player := Game.player
	_check_greet(player)
	_tick_cue(delta, player)
	velocity.y -= GRAVITY * delta

	match _state:
		State.TALK:
			_process_talk(delta, player)
		State.GREET:
			_process_greet(delta, player)
		_:
			var cid := citizen_id()
			_ensure_brain()
			if _brain != null and _brain.overriding:
				if _asleep:
					_set_asleep(false)
				_state = State.ACT   # the brain is steering (fight, flee, knocked down)
			elif _cue or _speak_face > 0.0:
				_process_cue(delta, player)
			elif cid != 0:
				_process_village(delta, player, cid)
			else:
				_process_schedule(delta, player)
	_tick_hold(delta)

	move_and_slide()
	_check_blocked(delta)
	# Never lose a villager under the terrain (a spawn before the ground's
	# collision is ready, or a squeeze between colliders): put them back on top.
	var ground := Game.height_at(global_position.x, global_position.z)
	if global_position.y < ground - 2.0:
		global_position.y = ground + 0.3
		velocity = Vector3.ZERO


# --- village life --------------------------------------------------------------
# Once the camp is founded, a story character is also a villager in the colony
# sim (same key: mira, ben, elsie, tom, clara, nina). The sim then decides where
# they are and what they do (work the job board, eat, sleep, talk to friends);
# this node walks there and acts it out. Story moments hold the villager.

const SIM_SNAP := 30.0          ## further than this from the sim spot and unseen: jump
const SIM_ARRIVE := 0.3
const SIM_BLOCKED_DIST := 4.0   ## within this, give up on a spot it can't reach
const SIM_STUCK_TIME := 1.0     ## seconds without progress before giving up
var _best_gap := INF
var _stuck_time := 0.0
var _far_stuck := 0.0
var _far_best := INF
const SIM_FAR_STUCK := 1.5      ## seconds stuck far from the sim spot before scrambling
const SIM_LEAD := 1.4           ## metres ahead of the sim spot to chase (one sim step)
const SIM_CATCH_UP := 5.0       ## run when this far behind
const HOLD_EVERY := 1.0
const HOLD_TICKS := 30

var _cid := 0
var _cid_clock := 0.0
var _brain: VillagerBrain = null
var _hold_clock := 0.0
var _work_clock := 0.0


## The colony sim citizen this character lives as, or 0 (before the camp, or
## once they have left).
func citizen_id() -> int:
	if Sim.world == null or npc_id == "":
		return 0
	var citizens := Sim.world.store("citizens")
	if _cid != 0 and citizens.has(_cid) and str((citizens[_cid] as Dictionary).get("status", "present")) == "present":
		return _cid
	_cid_clock -= get_physics_process_delta_time()
	if _cid_clock > 0.0:
		return 0
	_cid_clock = 1.0
	_cid = CitizenSystem.by_key(Sim.world, npc_id)
	if _cid != 0 and str((citizens[_cid] as Dictionary).get("status", "present")) != "present":
		_cid = 0
	return _cid


## What the sim has this villager doing ("job", "eat", "sleep", ...), or "".
func village_activity() -> String:
	var cid := citizen_id()
	if cid == 0:
		return ""
	return str((Sim.world.store("citizens")[cid] as Dictionary).get("activity", "idle"))


func _process_village(delta: float, player: Node3D, cid: int) -> void:
	var record: Dictionary = Sim.world.store("citizens")[cid]
	var spot := Items.vec(record.get("pos", []))
	spot.y = Game.height_at(spot.x, spot.z)
	var activity := str(record.get("activity", "idle"))
	# The sim moves people in one-second steps. Chase a point a little ahead
	# of them along their path, so the walk is one smooth stride, not
	# step-stop-step.
	var chase := sim_chase_point(record, spot)
	_target = chase
	var dist := _flat_distance(chase)
	if _flat_distance(spot) > SIM_SNAP and _can_teleport(player):
		global_position = spot + Vector3.UP * 0.2
		dist = 0.0
	# Blocked short of the spot (a wall or a building's collision the sim
	# does not model): don't walk into it forever, act from right here.
	if dist > SIM_ARRIVE and dist < SIM_BLOCKED_DIST:
		if dist < _best_gap - 0.1:
			_best_gap = dist
			_stuck_time = 0.0
		else:
			_stuck_time += delta
	else:
		_best_gap = dist
		_stuck_time = 0.0
	if _stuck_time > SIM_STUCK_TIME:
		dist = 0.0
	# Further behind and not getting anywhere (a slope too steep to climb, a
	# wedge between rocks): scramble out toward the spot rather than tread
	# water forever, or simply reappear there when Ethan can't see.
	if dist >= SIM_BLOCKED_DIST:
		# Progress = closing on the spot (sliding about on a slope doesn't count).
		if dist < _far_best - 0.3:
			_far_best = dist
			_far_stuck = 0.0
		else:
			_far_stuck += delta
		if _far_stuck > SIM_FAR_STUCK:
			_far_best = INF
			_far_stuck = 0.0
			if _can_teleport(player):
				global_position = spot + Vector3.UP * 0.2
			else:
				var step := Vector3(chase.x - global_position.x, 0.0, chase.z - global_position.z).limit_length(1.2)
				var hop := global_position + step
				hop.y = Game.height_at(hop.x, hop.z) + 0.2
				global_position = hop
	else:
		_far_stuck = 0.0
		_far_best = INF
	if dist > SIM_ARRIVE:
		if _asleep:
			_set_asleep(false)
		_state = State.TRAVEL
		_walk_at(chase, clampf(dist * 1.3, 0.7, AI_RUN_SPEED), delta)
		return
	_stop()
	_state = State.ACT
	if activity == "sleep":
		_set_asleep(true)
		return
	if _asleep:
		_set_asleep(false)
	if _model == null:
		return
	var anim := "Idle"
	match activity:
		"eat":
			anim = "Eat"
		"socialise":
			anim = "Talk"
			var other: Dictionary = Sim.world.store("citizens").get(int(record.get("partner", 0)), {})
			if not other.is_empty():
				_face(Items.vec(other.get("pos", [])) - global_position, delta)
		"job":
			var job: Dictionary = Sim.world.store("jobs").get(int(record.get("job", 0)), {})
			var at := Items.vec(job.get("pos", []))
			if job.has("pos") and _flat_distance(at) > 0.3:
				_face(at - global_position, delta)
			anim = "Work"
		"follow_wait":
			if Game.player != null and is_instance_valid(Game.player):
				_face(Game.player.global_position - global_position, delta)
	if not _model.has_anim(anim):
		anim = "Idle"
	if _model.current != anim:
		_model.play(anim)


## Where to walk this frame for a sim citizen standing at spot: a point up to
## SIM_LEAD metres ahead along their path while they are on the move.
static func sim_chase_point(record: Dictionary, spot: Vector3) -> Vector3:
	var target_arr: Array = record.get("target", [])
	if target_arr.size() < 3:
		return spot
	var next := Items.vec(target_arr)
	var path: Array = record.get("path", [])
	if not path.is_empty() and (path[0] as Array).size() >= 2:
		next = Vector3(float(path[0][0]), spot.y, float(path[0][1]))
	var d := Vector2(next.x - spot.x, next.z - spot.z)
	if d.length() < 0.05:
		return spot
	var lead := minf(d.length(), SIM_LEAD)
	var n := d.normalized()
	var p := Vector3(spot.x + n.x * lead, 0.0, spot.z + n.y * lead)
	p.y = Game.height_at(p.x, p.z)
	return p


func _walk_at(pos: Vector3, speed: float, delta: float) -> void:
	var flat := Vector3(pos.x - global_position.x, 0.0, pos.z - global_position.z)
	if flat.length_squared() < 0.0004:
		_stop()
		return
	var dir := flat.normalized()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	_face(dir, delta)
	if _model != null:
		_model.play("Run" if speed > 2.4 and _model.has_anim("Run") else "Walk")


# --- brain host (VillagerBrain) ---------------------------------------------------

func _ensure_brain() -> void:
	if _brain != null or npc_id == "" or not Defs.citizens.has(npc_id):
		return
	_brain = VillagerBrain.new(self, npc_id)
	add_child(_brain)


func brain() -> VillagerBrain:
	return _brain


func brain_model() -> Node3D:
	return _model


func brain_alive() -> bool:
	return _brain != null and visible and _brain.alive()


func take_hit(amount: float, element: String, from: Variant) -> void:
	if _brain != null and visible:
		_brain.take_hit(amount, element, from)


func brain_hunted(beast: Node3D) -> void:
	if _brain != null:
		_brain.hunted(beast)


func brain_saved(beast: Node3D) -> void:
	if _brain != null:
		_brain.saved_from(beast)


func brain_beast_gone(beast: Node3D) -> void:
	if _brain != null:
		_brain.beast_gone(beast)


func brain_walk(point: Vector3, speed: float, delta: float) -> void:
	_walk_at(point, speed, delta)


func brain_stop() -> void:
	_stop()


func brain_face(dir: Vector3, delta: float) -> void:
	_face(dir, delta)


func brain_anim(anim: String) -> void:
	if _model == null:
		return
	if not _model.has_anim(anim):
		anim = "Idle"
	if anim == "Death":
		if _model.current != "Death":
			_model.play_once("Death", "Death")
		return
	if _model.current != anim:
		_model.play(anim)


## While the story needs this villager (calling Ethan over, talking, saying a
## line), keep the sim from walking them off.
func _tick_hold(delta: float) -> void:
	var busy := _cue or _speak_face > 0.0 or _state == State.TALK or _state == State.GREET
	if not busy:
		_hold_clock = 0.0
		return
	_hold_clock -= delta
	if _hold_clock > 0.0:
		return
	_hold_clock = HOLD_EVERY
	var cid := citizen_id()
	if cid != 0:
		Sim.execute(SimCommand.new("citizen_hold", {"citizen": cid, "ticks": HOLD_TICKS}, 0))


# --- build -------------------------------------------------------------------

func _build_collision() -> void:
	var shape := CollisionShape3D.new()
	shape.name = "Collision"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = maxf(model_height, capsule.radius * 2.0)
	shape.shape = capsule
	shape.position = Vector3(0.0, model_height * 0.5, 0.0)
	add_child(shape)


func _build_model() -> void:
	_model = CreatureModel.new()
	_model.name = "Model"
	add_child(_model)
	_model.setup(model_path, model_height, tint)
	_model.play("Idle")


func _build_label() -> void:
	_label = Label3D.new()
	_label.name = "NameTag"
	_label.text = display_name
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 48
	_label.pixel_size = 0.004
	_label.outline_size = 10
	_label.no_depth_test = false
	_label.position = Vector3(0.0, model_height + 0.2, 0.0)
	_label.modulate = Color(label_color.r, label_color.g, label_color.b, 0.0)
	_label.visible = false
	add_child(_label)


func _build_sleep_label() -> void:
	_sleep_label = Label3D.new()
	_sleep_label.name = "SleepTag"
	_sleep_label.text = "z z"
	_sleep_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sleep_label.font_size = 64
	_sleep_label.pixel_size = 0.006
	_sleep_label.outline_size = 10
	_sleep_label.modulate = Color(0.85, 0.9, 1.0)
	_sleep_label.position = Vector3(0.0, model_height + 0.55, 0.0)
	_sleep_label.visible = false
	add_child(_sleep_label)


func _build_interactable() -> void:
	_interactable = Interactable.new()
	_interactable.name = "Interactable"
	_interactable.position = Vector3(0.0, 1.0, 0.0)
	_interactable.prompt_text = "Talk to " + display_name
	_interactable.radius = 2.6
	add_child(_interactable)
	_interactable.interacted.connect(_on_interacted)


# --- interaction -------------------------------------------------------------

func _on_interacted(_player: Node3D) -> void:
	talked.emit(self)
	if get_signal_connection_list("talked").is_empty() and not lines.is_empty():
		Events.dialogue_requested.emit(lines, self)


func _on_dialogue_requested(_lines: Array, source: Node) -> void:
	if source == self:
		_enter_talk()


func _on_dialogue_finished(source: Node) -> void:
	if source == self:
		_enter_idle()


# --- state transitions -------------------------------------------------------

func _enter_idle() -> void:
	_state = State.IDLE
	_idle_time = randf_range(IDLE_TIME_MIN, IDLE_TIME_MAX)
	_blocked_time = 0.0
	_stop()
	if _model != null:
		_model.play("Idle")


func _enter_wander() -> void:
	_state = State.WANDER
	_wander_time = 0.0
	_blocked_time = 0.0
	var angle := randf() * TAU
	var radius := randf_range(minf(1.0, wander_radius), wander_radius)
	_wander_target = home + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
	if _model != null:
		_model.play("Walk")


func _enter_talk() -> void:
	_state = State.TALK
	_stop()
	if _model != null:
		_model.play("Idle")


func _enter_greet() -> void:
	_state = State.GREET
	_greet_time = GREET_TIME
	_greet_cooldown = GREET_COOLDOWN
	_stop()
	if _model != null:
		_model.play("Idle")
		if _model.has_anim(greet_anim):
			_model.play_once(greet_anim, "Idle")


func _enter_act() -> void:
	_state = State.ACT
	_run = false
	_activity_ready = false
	_stop()


# --- schedule / movement -----------------------------------------------------

func _process_schedule(delta: float, player: Node3D) -> void:
	_ai_frame += 1
	var far := player != null and is_instance_valid(player) \
			and global_position.distance_to(player.global_position) > FAR_UPDATE_DISTANCE
	if far and (_ai_frame % 10) != 0:
		# Still glide along the current path, just skip the expensive decisions.
		if _state == State.TRAVEL:
			_advance_path(delta)
		return

	var entry := _active_entry()
	if entry.is_empty():
		# No routine (or no active entry): fall back to the old home loop.
		if _state != State.IDLE and _state != State.WANDER:
			_enter_idle()
		if _state == State.WANDER:
			_process_wander(delta)
		else:
			_process_idle(delta)
		return

	var key := _entry_key(entry)
	if key != _active_key:
		_apply_entry(entry)

	var dist := _flat_distance(_target)
	if dist > TELEPORT_DISTANCE and _can_teleport(player):
		global_position = _target
		_stop()
		_enter_act()
		dist = 0.0

	if dist > ARRIVE_RADIUS:
		_run = dist > RUN_DISTANCE
		if _state != State.TRAVEL:
			_state = State.TRAVEL
			_activity_ready = false
			_path = PackedVector3Array()
			_repath = 0.0
		_repath -= delta
		if _repath <= 0.0:
			_build_path()
		_advance_path(delta)
	else:
		_run = false
		if _state != State.ACT:
			_enter_act()
		if not _activity_ready:
			_begin_activity()
		_process_activity(delta)


func _build_path() -> void:
	_repath = REPATH_TIME
	_path_i = 0
	if Game.nav != null and Game.nav.has_method("find_path"):
		_path = Game.nav.call("find_path", global_position, _target)
	else:
		_path = PackedVector3Array()


func _advance_path(delta: float) -> void:
	if _path.is_empty():
		_move_toward(_target, delta)
		return

	while _path_i < _path.size():
		var p: Vector3 = _path[_path_i]
		if _flat_distance(p) < 0.7:
			_path_i += 1
		else:
			break

	if _path_i >= _path.size():
		_stop()
		if _model != null:
			_model.play("Idle")
		return

	_move_toward(_path[_path_i], delta)


func _move_toward(pos: Vector3, delta: float) -> void:
	var flat := Vector3(pos.x - global_position.x, 0.0, pos.z - global_position.z)
	if flat.length_squared() < 0.0004:
		_stop()
		return
	var dir := flat.normalized()
	var speed := AI_RUN_SPEED if _run else AI_WALK_SPEED
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	_face(dir, delta)
	if _model != null:
		if _run and _model.has_anim("Run"):
			_model.play("Run")
		else:
			_model.play("Walk")


func _stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _flat_distance(pos: Vector3) -> float:
	return Vector2(pos.x - global_position.x, pos.z - global_position.z).length()


func _can_teleport(player: Node3D) -> bool:
	if player == null or not is_instance_valid(player):
		return true
	return global_position.distance_to(player.global_position) > TELEPORT_PLAYER_RADIUS \
			and _target.distance_to(player.global_position) > TELEPORT_PLAYER_RADIUS


# --- schedule data -----------------------------------------------------------

func _active_entry() -> Dictionary:
	if routine.is_empty():
		return {}

	var time := float(Game.state.get("time", 9.0))
	var best: Dictionary = {}
	var best_hour := -1e20
	for item in routine:
		if typeof(item) != TYPE_ARRAY:
			continue
		var arr: Array = item
		if arr.size() < 5:
			continue
		var hour := float(arr[0])
		if hour <= time and hour > best_hour:
			best_hour = hour
			best = _make_entry(arr)

	if best.is_empty():
		# Before the first entry of the day: use the last entry of yesterday.
		for i in range(routine.size() - 1, -1, -1):
			var item = routine[i]
			if typeof(item) == TYPE_ARRAY and (item as Array).size() >= 5:
				best = _make_entry(item as Array)
				break
	return best


func _make_entry(arr: Array) -> Dictionary:
	var place := str(arr[1])
	var base := Vector3.ZERO
	if Game.world != null and Game.world.has_method("place_position"):
		base = Game.world.call("place_position", place)
	var x := base.x + float(arr[2])
	var z := base.z + float(arr[3])
	return {
		"hour": float(arr[0]),
		"place": place,
		"target": Vector3(x, Game.height_at(x, z), z),
		"activity": str(arr[4]),
	}


func _entry_key(entry: Dictionary) -> String:
	var p: Vector3 = entry.get("target", Vector3.ZERO)
	return "%s|%.1f|%.1f|%.1f" % [str(entry.get("activity", "")), p.x, p.y, p.z]


func _apply_entry(entry: Dictionary) -> void:
	_active_key = _entry_key(entry)
	_target = entry.get("target", Vector3.ZERO)
	_activity = str(entry.get("activity", "stand"))
	_activity_ready = false
	_path = PackedVector3Array()
	_path_i = 0
	_repath = 0.0
	_reset_pose()


# --- activities --------------------------------------------------------------

func _begin_activity() -> void:
	_activity_ready = true
	_run = false
	_stop()
	_reset_pose()

	match _activity:
		"wander":
			_act_wait = 0.0
			_pick_wander_target()
		"patrol":
			_build_patrol()
		"work":
			_work_yaw = randf() * TAU
			_act_timer = randf_range(WORK_MIN, WORK_MAX)
			if _model != null:
				_model.rotation.y = _work_yaw
				_model.play("Idle")
		"sit":
			if _model != null:
				_model.position.y = -SIT_DROP
				_model.play("Idle")
		_:
			if _model != null:
				_model.play("Idle")


func _process_activity(delta: float) -> void:
	_stop()

	match _activity:
		"wander":
			_act_wander(delta)
		"work":
			_act_work(delta)
		"patrol":
			_act_patrol(delta)
		"sit":
			if _model != null:
				_model.position.y = -SIT_DROP
				_model.play("Idle")
		"sleep":
			_act_sleep(delta)
		_:
			if _model != null:
				_model.play("Idle")


func _act_wander(delta: float) -> void:
	if _act_wait > 0.0:
		_act_wait -= delta
		if _model != null:
			_model.play("Idle")
		return
	if _flat_distance(_act_target) < 0.6:
		_act_wait = randf_range(1.0, 3.0)
		_pick_wander_target()
		if _model != null:
			_model.play("Idle")
		return
	_move_toward(_act_target, delta)


func _pick_wander_target() -> void:
	var angle := randf() * TAU
	var radius := randf_range(0.5, ACTIVITY_RADIUS)
	var x := _target.x + cos(angle) * radius
	var z := _target.z + sin(angle) * radius
	_act_target = Vector3(x, Game.height_at(x, z), z)


func _act_work(delta: float) -> void:
	if _model != null:
		_model.rotation.y = _work_yaw
	_act_timer -= delta
	if _act_timer > 0.0:
		return
	_act_timer = randf_range(WORK_MIN, WORK_MAX)
	if _model == null:
		return

	var options: Array[String] = []
	for anim in ["Interact", "PickUp", "Punch"]:
		if _model.has_anim(anim):
			options.append(anim)
	if options.is_empty():
		return
	_model.play_once(options[randi() % options.size()], "Idle")


func _build_patrol() -> void:
	_patrol_points.clear()
	_patrol_points.append(_target)
	for i in PATROL_POINTS:
		var angle := randf() * TAU
		var radius := randf_range(4.0, PATROL_RADIUS)
		var x := _target.x + cos(angle) * radius
		var z := _target.z + sin(angle) * radius
		_patrol_points.append(Vector3(x, Game.height_at(x, z), z))
	_patrol_index = 1
	_act_target = _patrol_points[_patrol_index]
	_act_wait = 0.0


func _act_patrol(delta: float) -> void:
	if _act_wait > 0.0:
		_act_wait -= delta
		if _model != null:
			_model.play("Idle")
		return
	if _flat_distance(_act_target) < 0.7:
		_act_wait = randf_range(0.6, 2.0)
		_patrol_index = (_patrol_index + 1) % _patrol_points.size()
		_act_target = _patrol_points[_patrol_index]
		_stop()
		return
	_move_toward(_act_target, delta)


func _act_sleep(_delta: float) -> void:
	if _is_night():
		_set_asleep(true)
	else:
		_set_asleep(false)
		if _model != null:
			_model.play("Idle")


func _set_asleep(value: bool) -> void:
	if _asleep == value:
		return
	_asleep = value
	if _model != null:
		if _model.has_anim("Sleep"):
			_model.visible = true
			_model.play("Sleep" if value else "Idle")
		else:
			_model.visible = not value
	if _sleep_label != null:
		_sleep_label.visible = value
	if _interactable != null:
		_interactable.enabled = not value
		_interactable.prompt_text = "Sleeping" if value else "Talk to " + display_name


func _reset_pose() -> void:
	if _model != null:
		_model.visible = true
		_model.position.y = 0.0
	if _sleep_label != null:
		_sleep_label.visible = false
	_asleep = false
	if _interactable != null:
		_interactable.enabled = true
		_interactable.prompt_text = "Talk to " + display_name


func _is_night() -> bool:
	var hour := int(fposmod(float(Game.state.get("time", 9.0)), 24.0))
	return hour < WAKE_HOUR or hour >= SLEEP_HOUR


# --- legacy home loop --------------------------------------------------------

func _process_idle(delta: float) -> void:
	_stop()
	_idle_time -= delta
	if _idle_time <= 0.0:
		_enter_wander()


func _process_wander(delta: float) -> void:
	_wander_time += delta
	if _wander_time >= WANDER_GIVE_UP:
		_enter_idle()
		return

	var to_target := _wander_target - global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.16:
		_enter_idle()
		return

	var dir := to_target.normalized()
	velocity.x = dir.x * WALK_SPEED
	velocity.z = dir.z * WALK_SPEED
	_face(dir, delta)


# --- talk / greet ------------------------------------------------------------

func _process_talk(delta: float, player: Node3D) -> void:
	_stop()
	if player != null and is_instance_valid(player):
		_face(player.global_position - global_position, delta, DIALOGUE_TURN_SPEED)


func _process_greet(delta: float, player: Node3D) -> void:
	_stop()
	_greet_time -= delta
	if player != null and is_instance_valid(player):
		_face(player.global_position - global_position, delta, DIALOGUE_TURN_SPEED)
	if _greet_time <= 0.0:
		_enter_idle()


func _check_greet(player: Node3D) -> void:
	if _asleep or (_activity == "sleep" and _is_night()):
		_player_near = false
		return
	if player == null or not is_instance_valid(player):
		_player_near = false
		return
	var dist := global_position.distance_to(player.global_position)
	if dist > GREET_FORGET_RADIUS:
		_player_near = false
	elif dist <= GREET_RADIUS and not _player_near:
		_player_near = true
		if _greet_cooldown <= 0.0 and _state != State.TALK and _state != State.GREET:
			_enter_greet()


func _check_blocked(delta: float) -> void:
	if _state != State.WANDER:
		_blocked_time = 0.0
		return
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	if get_slide_collision_count() > 0 and flat_speed < BLOCKED_SPEED:
		_blocked_time += delta
		if _blocked_time >= BLOCKED_GIVE_UP:
			_enter_idle()
	else:
		_blocked_time = 0.0


func _face(dir: Vector3, delta: float, speed := TURN_SPEED) -> void:
	if _model == null:
		return
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return
	var yaw := atan2(dir.x, dir.z)
	_model.rotation.y = lerp_angle(_model.rotation.y, yaw, clampf(delta * speed, 0.0, 1.0))


func _update_label(delta: float) -> void:
	if _label == null:
		return
	var target := 0.0
	var player := Game.player
	if player != null and is_instance_valid(player):
		if global_position.distance_to(player.global_position) <= LABEL_RADIUS:
			target = 1.0
	var alpha := move_toward(_label.modulate.a, target, delta * LABEL_FADE_SPEED)
	_label.modulate = Color(label_color.r, label_color.g, label_color.b, alpha)
	_label.visible = alpha > 0.001


# --- story cue ---------------------------------------------------------------
# While a story scene waits for Ethan beside this NPC (Story._stage), they
# leave their routine, show a bobbing "!", turn to him and call him over now
# and then, so the player knows who to walk up to.

const CUE_CALL_RANGE := 34.0
const CUE_QUIET_RANGE := 7.0    ## close enough: no need to shout
const CUE_CALL_EVERY := 9.0
const CUE_BARK_TIME := 2.6
const CUE_BARKS := ["Over here!", "Hey! This way!", "Little one! Over here!", "Come here, quick!"]

var _cue := false
var _cue_mark: Label3D = null
var _bark: Label3D = null
var _bark_time := 0.0
var _bark_cd := 0.0
var _cue_t := 0.0
var _speak_face := 0.0


func set_story_cue(on: bool) -> void:
	if on == _cue:
		return
	_cue = on
	if on:
		_reset_pose()     # off the bench, out of bed
		_enter_idle()
		_bark_cd = 1.2
		if _cue_mark == null:
			_cue_mark = _make_label("!", 96, Color("#ffd24a"))
			_cue_mark.no_depth_test = true
			add_child(_cue_mark)
	if _cue_mark != null:
		_cue_mark.visible = on
	if not on and _bark != null:
		_bark.visible = false


func has_story_cue() -> bool:
	return _cue


## The bark on screen ("" when none), for tests.
func bark_text() -> String:
	return _bark.text if _bark != null and _bark.visible else ""


func _make_label(text: String, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = size
	l.outline_size = 14
	l.modulate = color
	# Same size on screen near or far: readable from across the camp.
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.position = Vector3(0.0, model_height + 0.75, 0.0)
	return l


func _tick_cue(delta: float, player: Node3D) -> void:
	_speak_face = maxf(0.0, _speak_face - delta)
	if _bark != null and _bark.visible:
		_bark_time -= delta
		_bark.modulate.a = clampf(_bark_time / 0.4, 0.0, 1.0)
		if _bark_time <= 0.0:
			_bark.visible = false
	if not _cue:
		return
	_cue_t += delta
	if _cue_mark != null:
		_cue_mark.position.y = model_height + 0.75 + sin(_cue_t * 3.2) * 0.08
	if player == null or not is_instance_valid(player):
		return
	var dist := global_position.distance_to(player.global_position)
	_bark_cd -= delta
	if _bark_cd <= 0.0 and dist > CUE_QUIET_RANGE and dist < CUE_CALL_RANGE:
		_bark_cd = CUE_CALL_EVERY
		_say(CUE_BARKS[randi() % CUE_BARKS.size()])
		if _model != null and _model.has_anim(greet_anim):
			_model.play_once(greet_anim, "Idle")


## A short line over the head that does not stop anything.
func _say(text: String) -> void:
	if _bark == null:
		_bark = _make_label(text, 40, Color("#fff4d6"))
		_bark.offset = Vector2(0.0, 70.0)   # screen pixels above the "!"
		_bark.no_depth_test = true
		add_child(_bark)
	_bark.text = text
	_bark.visible = true
	_bark.modulate.a = 1.0
	_bark_time = CUE_BARK_TIME


## Waiting for Ethan (or just spoke a line): stand still and face him.
func _process_cue(delta: float, player: Node3D) -> void:
	_stop()
	if _model != null and _model.current in ["Walk", "Run"]:
		_model.play("Idle")
	if player == null or not is_instance_valid(player):
		return
	if global_position.distance_to(player.global_position) < CUE_CALL_RANGE:
		_face(player.global_position - global_position, delta, DIALOGUE_TURN_SPEED)


## Anyone whose line is on screen turns to Ethan while saying it.
func _on_line_shown(line: Dictionary) -> void:
	if str(line.get("speaker", "")) != display_name or not visible:
		return
	var player := Game.player
	if player != null and is_instance_valid(player) \
			and global_position.distance_to(player.global_position) < 15.0:
		_speak_face = 3.0

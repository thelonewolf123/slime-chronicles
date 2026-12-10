class_name VillagerBrain
extends Node
## The part of a villager that notices things and reacts in the moment
## (docs/NPC_AI.md §4, §5): sight and hearing, being hit, fighting back or
## fleeing, beasts, barks, keeping away from someone they distrust, greeting.
##
## A Beehave tree picks one reaction each frame; while a reaction runs the
## brain "overrides" the host and the host stops following the sim. Anything
## that should last (memories, injuries, crimes, alarms) goes to the sim as a
## command. The host (NPC or CitizenBody) is the node in group "villagers";
## it forwards take_hit / brain_* calls here and implements brain_walk,
## brain_stop, brain_face, brain_anim and brain_model.

const SIGHT_DAY := 25.0
const SIGHT_NIGHT := 10.0
const SIGHT_HALF_ANGLE := deg_to_rad(55.0)   ## a 110 degree cone
const FEEL_RADIUS := 4.0                     ## noticed whatever the facing
const HEAR_FIGHT := 15.0
const ALLY_RADIUS := 15.0
const FORGIVE_WINDOW := 20.0                 ## seconds a first hit stays an accident
const HOSTILE_TIME := 40.0
const HOSTILE_LEASH := 30.0
const HIT_SCALE := 0.45                      ## Ethan's attacks are made for beasts
const SWING_RANGE := 1.6
const SWING_TIME := 1.4
const SWING_DAMAGE := 6.0
const FLEE_DIST := 18.0
const RUN := 3.6
const WALK := 1.6
const WARY_OPINION := -25.0
const WARY_DIST := 2.6
const BUBBLE_TIME := 3.2
const CONVO_RADIUS := 8.0
const GUARD := "rowan"
const NO_FIGHT := ["nina", "wen", "ivy"]
const URGENT := ["hit_accident", "hit_angry", "fight", "flee", "scream", "down", "child_hit", "saved",
	"defend", "get_out", "greet_back_warm", "greet_back_cold", "antagonized", "gift", "bump"]

static var _barks: Dictionary = {}
static var _global_bark_until := 0.0   ## seconds (engine clock): nobody else barks before
static var _convo_until := 0.0

var host: Node3D = null
var key := ""
var display := ""
var overriding := false
var mode := ""                 ## the reaction running: fight, flee, beast, react, wary, down

var _tree: BeehaveTree = null
var _strikes: Array = []
var _hostile_until := 0.0
var _angry := false
var _beast: Node3D = null
var _beast_seen := 0.0
var _react_until := 0.0
var _react_at := Vector3.INF
var _swing := 0.0
var _bark_cd := 0.0
var _greet_cd := 0.0
var _bump_cd := 0.0
var _ambient := 6.0
var _sense := 0.0
var _sees_ethan := false
var _ethan_d := INF
var _forms_seen: Dictionary = {}
var _warned := 0.0
var _antagonized: Array = []
var _bubble: Label3D = null
var _bubble_time := 0.0
var _voice: AudioStreamPlayer3D = null
var _convo: Array = []
var _convo_clock := 0.0


func _init(p_host: Node3D, p_key: String) -> void:
	host = p_host
	key = p_key
	name = "Brain"
	display = str((Defs.citizens.get(key, {}) as Dictionary).get("name", key))


func _ready() -> void:
	host.add_to_group("villagers")
	_load_barks()
	_build_tree()
	_build_bubble()
	Events.form_changed.connect(_on_form_changed)
	Events.enemy_killed.connect(_on_enemy_killed)


func _exit_tree() -> void:
	if host != null and is_instance_valid(host):
		host.remove_from_group("villagers")


# --- the tree -----------------------------------------------------------------

class Cond extends ConditionLeaf:
	var fn: Callable
	func _init(f: Callable) -> void:
		fn = f
	func tick(_actor: Node, _bb: Blackboard) -> int:
		return SUCCESS if bool(fn.call()) else FAILURE


class Act extends ActionLeaf:
	var fn: Callable
	func _init(f: Callable) -> void:
		fn = f
	func tick(_actor: Node, _bb: Blackboard) -> int:
		return int(fn.call())


func _branch(root: Node, name_: String, cond: Callable, act: Callable) -> void:
	var seq := SequenceReactiveComposite.new()   # re-checks the condition every tick
	seq.name = name_
	var c := Cond.new(cond)
	c.name = name_ + "?"
	var a := Act.new(act)
	a.name = name_ + "!"
	seq.add_child(c)
	seq.add_child(a)
	root.add_child(seq)


func _build_tree() -> void:
	_tree = BeehaveTree.new()
	_tree.name = "BeehaveTree"
	var root := SelectorReactiveComposite.new()
	root.name = "Villager"
	_branch(root, "Down", _is_down, _act_down)
	_branch(root, "Hostile", _is_hostile, _act_hostile)
	_branch(root, "Beast", _beast_near, _act_beast)
	_branch(root, "Startled", _is_startled, _act_react)
	_branch(root, "Wary", _too_close_wary, _act_wary)
	var life := Act.new(_act_life)
	life.name = "Life"
	root.add_child(life)
	_tree.add_child(root)
	_tree.actor = self
	add_child(_tree)


func _physics_process(delta: float) -> void:
	_bark_cd = maxf(0.0, _bark_cd - delta)
	_greet_cd = maxf(0.0, _greet_cd - delta)
	_bump_cd = maxf(0.0, _bump_cd - delta)
	_warned = maxf(0.0, _warned - delta)
	_tick_bubble(delta)
	_tick_convo(delta)
	_sense -= delta
	if _sense <= 0.0:
		_sense = 0.2
		_perceive()
	if host.is_visible_in_tree() and _ethan_d < 3.0:
		_social_keys()


# --- sim access -----------------------------------------------------------------

func cid() -> int:
	if Sim.world == null:
		return 0
	return CitizenSystem.by_key(Sim.world, key)


func record() -> Dictionary:
	var id := cid()
	if id == 0:
		return {}
	return Sim.world.store("citizens").get(id, {})


func alive() -> bool:
	var r := record()
	return not r.is_empty() and str(r.get("status", "")) == "present" and str(r.get("activity", "")) != "down"


func is_child() -> bool:
	return int((Defs.citizens.get(key, {}) as Dictionary).get("age", 30)) < CitizenSystem.ADULT_AGE


func bold() -> float:
	return float((record().get("temperament", {}) as Dictionary).get("boldness", 0.5))


func opinion() -> float:
	return float(record().get("ethan", 0.0))


func _ethan() -> Node3D:
	var p := Game.player
	if p == null or not is_instance_valid(p):
		return null
	return p


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _hour() -> float:
	return Sim.world.clock.hour_f() if Sim.world != null else 12.0


# --- perception -----------------------------------------------------------------

func forward() -> Vector3:
	var m := host.call("brain_model") as Node3D
	if m == null:
		return Vector3.FORWARD
	return Vector3(sin(m.rotation.y), 0.0, cos(m.rotation.y))


func eye() -> Vector3:
	return host.global_position + Vector3(0.0, 1.5, 0.0)


## True when this villager can see a point (cone, range, line of sight).
func sees(pos: Vector3, body: Node = null) -> bool:
	if not host.is_inside_tree() or not alive():
		return false
	var d := _flat(pos, host.global_position)
	var night := TimeControl.is_night(_hour())
	if d > (SIGHT_NIGHT if night else SIGHT_DAY):
		return false
	if d > FEEL_RADIUS:
		var to := Vector3(pos.x - host.global_position.x, 0.0, pos.z - host.global_position.z).normalized()
		if forward().angle_to(to) > SIGHT_HALF_ANGLE:
			return false
	var space := host.get_world_3d().direct_space_state
	if space == null:
		return true
	var exclude: Array[RID] = []
	if host is CollisionObject3D:
		exclude.append((host as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(eye(), pos + Vector3(0.0, 0.6, 0.0), 1, exclude)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var c = hit.get("collider")
	return c == body or (body != null and c is Node and (c as Node).is_ancestor_of(body))


func perceives(pos: Vector3, hear := 0.0, body: Node = null) -> bool:
	if not alive():
		return false
	if hear > 0.0 and _flat(pos, host.global_position) <= hear:
		return true
	return sees(pos, body)


## Every villager who saw (or heard) something happen at pos.
static func witnesses(tree: SceneTree, pos: Vector3, hear: float, except: Node3D = null) -> Array:
	var out: Array = []
	for n in tree.get_nodes_in_group("villagers"):
		if n == except or not n.has_method("brain"):
			continue
		var b := n.call("brain") as VillagerBrain
		if b != null and b.perceives(pos, hear, Game.player):
			var id := b.cid()
			if id != 0:
				out.append(id)
	return out


func _perceive() -> void:
	var p := _ethan()
	_ethan_d = INF if p == null else _flat(p.global_position, host.global_position)
	_sees_ethan = p != null and _ethan_d < SIGHT_DAY and sees(p.global_position, p)
	if not alive() or Sim.world == null:
		return
	# A body nobody has found yet.
	for n in get_tree().get_nodes_in_group("villager_bodies"):
		var body := n as Node3D
		if body == null or not body.visible:
			continue
		var victim := int(body.get("citizen_id"))
		var vr: Dictionary = Sim.world.store("citizens").get(victim, {})
		if vr.is_empty() or bool(vr.get("body_found", false)):
			continue
		if _flat(body.global_position, host.global_position) < 10.0 and sees(body.global_position, body):
			Sim.execute(SimCommand.new("found_body", {"victim": victim, "citizen": cid()}, 0))
			say("grief", true)
	# Hearing a fight: a beast going for Ethan close by.
	if p != null and _ethan_d < HEAR_FIGHT and _bark_cd <= 0.0 and randf() < 0.15:
		for e in get_tree().get_nodes_in_group("enemies"):
			var en := e as Node3D
			if en != null and float(en.get("hp")) > 0.0 and _flat(en.global_position, host.global_position) < HEAR_FIGHT \
					and en.has_method("_is_engaged") and bool(en.call("_is_engaged")):
				say("fight_seen")
				break
	# Hostile village: bold adults won't have him in camp.
	if _sees_ethan and _ethan_d < 9.0 and not is_child() and not key in NO_FIGHT and bold() >= 0.5 \
			and CrimeSystem.state_at_least(Sim.world, "hostile") and _hostile_until <= _now():
		if _warned <= 0.0:
			say("get_out", true)
			_warned = 6.0
			_react_at = p.global_position
			_react_until = _now() + 2.5
		elif _warned < 2.5:
			become_hostile(true)


func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


# --- branches -------------------------------------------------------------------

func _is_down() -> bool:
	var r := record()
	return not r.is_empty() and str(r.get("activity", "")) == "down"


func _act_down() -> int:
	overriding = true
	mode = "down"
	host.call("brain_stop")
	host.call("brain_anim", "Death")
	_hostile_until = 0.0
	return BeehaveNode.RUNNING


func _is_hostile() -> bool:
	if _hostile_until <= _now() or not alive():
		return false
	var p := _ethan()
	if p == null or _flat(p.global_position, host.global_position) > HOSTILE_LEASH or float(Game.state.get("hp", 0.0)) <= 0.0:
		_calm_down()
		return false
	return true


func _calm_down() -> void:
	_hostile_until = 0.0
	_strikes.clear()
	_angry = false


func _fights() -> bool:
	return not is_child() and not key in NO_FIGHT and (bold() >= 0.45 or key == GUARD)


func _act_hostile() -> int:
	overriding = true
	var p := _ethan()
	var delta := get_physics_process_delta_time()
	var to := p.global_position - host.global_position
	to.y = 0.0
	var d := to.length()
	if not _fights():
		mode = "flee"
		if d < FLEE_DIST:
			host.call("brain_walk", host.global_position - to.normalized() * 4.0, RUN, delta)
		else:
			host.call("brain_stop")
			host.call("brain_face", to, delta)
			host.call("brain_anim", "Idle")
		return BeehaveNode.RUNNING
	mode = "fight"
	_swing -= delta
	if d > SWING_RANGE:
		host.call("brain_walk", p.global_position, RUN, delta)
		return BeehaveNode.RUNNING
	host.call("brain_stop")
	host.call("brain_face", to, delta)
	if _swing <= 0.0:
		_swing = SWING_TIME
		host.call("brain_anim", "Work")
		Game.damage(SWING_DAMAGE)
		Events.sfx.emit("enemy_attack", host.global_position)
	return BeehaveNode.RUNNING


func _beast_near() -> bool:
	if not alive():
		return false
	if _beast != null and (not is_instance_valid(_beast) or not _beast.is_inside_tree() or float(_beast.get("hp")) <= 0.0):
		_beast = null
	if _beast == null and key == GUARD:
		# The watch goes for any beast hunting someone near camp.
		for e in get_tree().get_nodes_in_group("enemies"):
			var en := e as Node3D
			if en != null and en.get("prey") != null and is_instance_valid(en.get("prey")) \
					and _flat(en.global_position, host.global_position) < 25.0 and float(en.get("hp")) > 0.0:
				_beast = en
				say("defend", true)
				break
	if _beast == null:
		return false
	if _flat(_beast.global_position, host.global_position) > 32.0:
		_beast = null
		return false
	return true


func _act_beast() -> int:
	overriding = true
	var delta := get_physics_process_delta_time()
	var to := _beast.global_position - host.global_position
	to.y = 0.0
	var d := to.length()
	if key == GUARD and alive():
		mode = "defend"
		_swing -= delta
		if d > SWING_RANGE + 0.6:
			host.call("brain_walk", _beast.global_position, RUN, delta)
		else:
			host.call("brain_stop")
			host.call("brain_face", to, delta)
			if _swing <= 0.0:
				_swing = 1.2
				host.call("brain_anim", "Work")
				if _beast.has_method("take_hit"):
					_beast.call("take_hit", 14.0, "physical", host.global_position)
		return BeehaveNode.RUNNING
	mode = "flee"
	var home := CitizenSystem.settlement_pos(Sim.world) if Sim.world != null else host.global_position
	var away := host.global_position - to.normalized() * 5.0
	if _flat(home, host.global_position) > 6.0 and _flat(home, _beast.global_position) > _flat(home, host.global_position):
		away = home   # run for camp when the beast isn't between
	host.call("brain_walk", away, RUN, delta)
	return BeehaveNode.RUNNING


func _is_startled() -> bool:
	return _react_until > _now() and alive()


func _act_react() -> int:
	overriding = true
	mode = "react"
	host.call("brain_stop")
	if _react_at != Vector3.INF:
		host.call("brain_face", _react_at - host.global_position, get_physics_process_delta_time())
	host.call("brain_anim", "Idle")
	return BeehaveNode.RUNNING


func _too_close_wary() -> bool:
	if not alive() or _ethan_d > WARY_DIST or Sim.world == null:
		return false
	if _dialogue_open():
		return false
	return opinion() < WARY_OPINION or (is_child() and CrimeSystem.state_at_least(Sim.world, "suspicious"))


func _act_wary() -> int:
	overriding = true
	mode = "wary"
	var p := _ethan()
	var away := host.global_position - (p.global_position - host.global_position).normalized() * 2.0
	host.call("brain_walk", away, WALK * 1.4, get_physics_process_delta_time())
	if _bark_cd <= 0.0:
		say("wary")
	return BeehaveNode.RUNNING


## Nothing pressing: let the sim drive, and now and then say something.
func _act_life() -> int:
	overriding = false
	mode = ""
	if not alive() or not host.is_visible_in_tree():
		return BeehaveNode.SUCCESS
	_ambient -= get_physics_process_delta_time()
	var p := _ethan()
	# Bumped by a hurrying slime.
	if p != null and _ethan_d < 0.95 and _bump_cd <= 0.0:
		var v = p.get("velocity")
		if v is Vector3 and Vector2((v as Vector3).x, (v as Vector3).z).length() > 3.0:
			_bump_cd = 12.0
			say("bump", true)
	if _ambient > 0.0:
		return BeehaveNode.SUCCESS
	_ambient = randf_range(7.0, 16.0)
	if p == null or _ethan_d > 11.0 or not _sees_ethan or _dialogue_open():
		return BeehaveNode.SUCCESS
	say(_ambient_trigger())
	return BeehaveNode.SUCCESS


func _ambient_trigger() -> String:
	var r := record()
	var activity := str(r.get("activity", ""))
	if world_state_at_least("uneasy") and randf() < 0.6:
		return "whisper"
	if Sim.world.clock.tick < int(r.get("grief_until", 0)) and randf() < 0.5:
		return "grief"
	if bool(r.get("injured", false)):
		return "injured"
	match activity:
		"storytell": return "storytell"
		"listen": return "listen"
		"cook": return "cook"
		"watch", "patrol": return "watch"
		"shadow": return "follow"
		"whittle": return "whittle"
		"play", "tag_along": return "play"
		"mourn": return "mourn"
		"job", "work": return "work"
		"sleep": return ""
	if _greet_cd <= 0.0 and _ethan_d < 7.0:
		_greet_cd = 180.0
		return "wary" if opinion() < WARY_OPINION else "greet"
	if _hour() >= 20.5:
		return "night"
	return "work" if randf() < 0.4 else ""


func world_state_at_least(s: String) -> bool:
	return Sim.world != null and CrimeSystem.state_at_least(Sim.world, s)


func _dialogue_open() -> bool:
	var main := get_tree().current_scene
	if main == null:
		return false
	var dialogue: Variant = main.get("dialogue")
	return dialogue != null and is_instance_valid(dialogue) and bool(dialogue.call("is_open"))


# --- being hit --------------------------------------------------------------------

## A blow from Ethan (from = a position) or from a beast (from = the beast).
func take_hit(amount: float, element: String, from: Variant) -> void:
	if not alive() or Sim.world == null:
		return
	if from is Node:
		_hit_by_beast(amount, from as Node3D)
		return
	if is_child():
		say("child_hit", true)
		_react_at = Vector3(from) if from is Vector3 else host.global_position
		_react_until = _now() + 1.2
		return
	var at: Vector3 = Vector3(from) if from is Vector3 else host.global_position
	var seen := witnesses(get_tree(), host.global_position, 6.0, host)
	Sim.execute(SimCommand.new("npc_hit", {"citizen": cid(), "damage": snappedf(amount * HIT_SCALE, 0.1),
		"witnesses": seen, "element": element}, -1))
	Events.sfx.emit("enemy_hurt", host.global_position)
	if not alive():
		_on_fell()
		return
	var now := _now()
	_strikes = _strikes.filter(func(t): return now - t < FORGIVE_WINDOW)
	_strikes.append(now)
	_react_at = at
	if _strikes.size() >= 3 or opinion() < -40.0 or _hostile_until > now:
		become_hostile(true)
	elif _strikes.size() == 2:
		_angry = true
		say("hit_angry", true)
		_react_until = now + 1.5
	else:
		say("hit_accident", true)
		_react_until = now + 1.2


func _on_fell() -> void:
	var r := record()
	if str(r.get("activity", "")) == "down":
		say("down", true)
	_hostile_until = 0.0
	# Friends close by turn on the attacker.
	_rally()


## Fight (or flee from) Ethan; friends nearby, and the whole party out in the
## wild, join in.
func become_hostile(rally: bool) -> void:
	if not alive() or is_child():
		return
	var was := _hostile_until > _now()
	_hostile_until = _now() + HOSTILE_TIME
	if not was:
		say("fight" if _fights() else "flee", true)
	if rally:
		_rally()


func _rally() -> void:
	var my_party := Sim.world != null and VillageSystem.in_party(Sim.world, cid())
	for n in get_tree().get_nodes_in_group("villagers"):
		if n == host or not n.has_method("brain"):
			continue
		var b := n.call("brain") as VillagerBrain
		if b == null or not b.alive() or b.is_child():
			continue
		var together := my_party and VillageSystem.in_party(Sim.world, b.cid())
		if together or _flat(b.host.global_position, host.global_position) <= ALLY_RADIUS:
			b.become_hostile(false)


func _hit_by_beast(amount: float, beast: Node3D) -> void:
	_beast = beast
	Sim.execute(SimCommand.new("npc_hurt", {"citizen": cid(), "damage": snappedf(amount, 0.1)}, 0))
	if _beast_seen <= _now():
		_beast_seen = _now() + 8.0
		Sim.execute(SimCommand.new("alarm", {"pos": Items.arr(host.global_position)}, 0))
		say("scream", true)
	if not alive():
		say("down", true)
	for n in get_tree().get_nodes_in_group("villagers"):
		if n.has_method("brain") and _flat((n as Node3D).global_position, host.global_position) < DangerSystem.ALARM_RADIUS:
			var b := n.call("brain") as VillagerBrain
			if b != null and b != self and b._beast == null:
				b._beast = beast


func hunted(beast: Node3D) -> void:
	_beast = beast
	if _beast_seen <= _now():
		_beast_seen = _now() + 8.0
		say("scream", true)
		if Sim.world != null:
			Sim.execute(SimCommand.new("alarm", {"pos": Items.arr(host.global_position)}, 0))


func saved_from(beast: Node3D) -> void:
	if _beast == beast:
		_beast = null
	var p := _ethan()
	if p != null and _flat(p.global_position, host.global_position) < 25.0 and alive():
		Sim.execute(SimCommand.new("npc_saved", {"citizen": cid()}, -1))
		say("saved", true)


func beast_gone(beast: Node3D) -> void:
	if _beast == beast:
		_beast = null


func _on_enemy_killed(_kind: String, at: Vector3) -> void:
	if alive() and _flat(at, host.global_position) < 15.0 and _bark_cd <= 0.0:
		say("beast_killed")


func _on_form_changed(form_id: String) -> void:
	if form_id == "" or _forms_seen.has(form_id) or not _sees_ethan or _ethan_d > 12.0:
		return
	_forms_seen[form_id] = true
	if form_id != "slime":
		say("new_form")


# --- greet / antagonise / gift ----------------------------------------------------

## V greets (or gives what Ethan carries), Z antagonises: the villager closest
## in front of Ethan answers.
func _social_keys() -> void:
	if not InputMap.has_action("greet") or Sim.world == null or not alive() or _dialogue_open():
		return
	var greet := Input.is_action_just_pressed("greet")
	var rude := Input.is_action_just_pressed("antagonize")
	if not greet and not rude:
		return
	if not _is_target():
		return
	var p := _ethan()
	_react_at = p.global_position
	_react_until = _now() + 1.4
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("hint_used"):
		hud.call("hint_used", "antagonize" if rude else "greet")
	if rude:
		Sim.execute(SimCommand.new("npc_antagonize", {"citizen": cid()}, -1))
		var now := _now()
		_antagonized = _antagonized.filter(func(t): return now - t < 30.0)
		_antagonized.append(now)
		if _antagonized.size() >= 3 and _fights() and bold() >= 0.6:
			become_hostile(false)
		else:
			say("antagonized", true)
		return
	if not Items.stacks_in(Sim.world, Items.player_carry(Sim.world)).is_empty():
		if Sim.execute(SimCommand.new("npc_gift", {"citizen": cid()}, -1)) == "":
			say("gift", true)
			return
	Sim.execute(SimCommand.new("npc_greet", {"citizen": cid()}, -1))
	say("greet_back_warm" if opinion() >= -5.0 else "greet_back_cold", true)


## Am I the villager Ethan is facing and closest to?
func _is_target() -> bool:
	var p := _ethan()
	if p == null:
		return false
	var fwd: Vector3 = p.call("facing") if p.has_method("facing") else Vector3.FORWARD
	var best: Node = null
	var best_score := INF
	for n in get_tree().get_nodes_in_group("villagers"):
		var v := n as Node3D
		if v == null or not v.is_visible_in_tree():
			continue
		var to := v.global_position - p.global_position
		to.y = 0.0
		var d := to.length()
		if d > 3.0:
			continue
		var score := d + (fwd.angle_to(to.normalized()) if d > 0.01 else 0.0) * 1.5
		if score < best_score:
			best_score = score
			best = v
	return best == host


# --- barks ------------------------------------------------------------------------

static func _load_barks() -> void:
	if not _barks.is_empty():
		return
	var path := "res://data/defs/barks.json"
	if not FileAccess.file_exists(path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		_barks = parsed


static func lines_for(p_key: String, trigger: String) -> Array:
	_load_barks()
	return ((_barks.get("lines", {}) as Dictionary).get(p_key, {}) as Dictionary).get(trigger, [])


## Say a line for this trigger, if there is one and we're not talked out.
func say(trigger: String, urgent := false) -> bool:
	if trigger == "" or not host.is_visible_in_tree():
		return false
	var options := lines_for(key, trigger)
	if options.is_empty():
		return false
	if not urgent and (_bark_cd > 0.0 or _global_bark_until > _now()):
		return false
	if urgent and _bubble_time > BUBBLE_TIME - 0.6:
		return false   # don't stutter over the line we just started
	var text := str(options[randi() % options.size()])
	_bark_cd = float(_barks.get("cooldown", 30.0)) if not urgent else 3.0
	_global_bark_until = _now() + (float(_barks.get("global", 6.0)) if not urgent else 1.0)
	speak(text)
	Events.villager_bark.emit(key, trigger, text)
	return true


## Show the line over the head and play its recording from here.
func speak(text: String) -> void:
	if _bubble != null:
		_bubble.text = text
		_bubble.visible = true
		_bubble_time = BUBBLE_TIME + float(text.length()) * 0.03
	var stream: AudioStream = Audio.voice_stream(display, text) if Audio.has_method("voice_stream") else null
	if stream != null and _voice != null:
		_voice.stream = stream
		_voice.play()


func _build_bubble() -> void:
	_bubble = Label3D.new()
	_bubble.name = "Bark"
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.font_size = 46
	_bubble.pixel_size = 0.0048
	_bubble.outline_size = 12
	_bubble.modulate = Color("#fff4dc")
	_bubble.outline_modulate = Color(0.08, 0.06, 0.05, 0.9)
	_bubble.width = 520.0
	_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble.no_depth_test = true
	_bubble.position = Vector3(0.0, 2.45, 0.0)
	_bubble.visible = false
	host.add_child.call_deferred(_bubble)
	_voice = AudioStreamPlayer3D.new()
	_voice.name = "BarkVoice"
	_voice.bus = "Voice"
	_voice.unit_size = 6.0
	_voice.max_distance = 30.0
	_voice.position = Vector3(0.0, 1.5, 0.0)
	host.add_child.call_deferred(_voice)


func _tick_bubble(delta: float) -> void:
	if _bubble == null or _bubble_time <= 0.0:
		return
	_bubble_time -= delta
	if _bubble_time <= 0.0:
		_bubble.visible = false


func bubble_text() -> String:
	return _bubble.text if _bubble != null and _bubble.visible else ""


# --- overheard conversations ---------------------------------------------------------

## Two villagers chatting near Ethan play out one of their exchanges.
func _tick_convo(delta: float) -> void:
	if not _convo.is_empty():
		_convo_clock -= delta
		if _convo_clock <= 0.0:
			var line: Array = _convo.pop_front()
			var who := _brain_of(str(line[0]))
			if who != null:
				who.speak(str(line[1]))
				Events.villager_bark.emit(who.key, "convo", str(line[1]))
			_convo_clock = 3.2
		return
	if _convo_until > _now() or _ethan_d > CONVO_RADIUS or Sim.world == null or not alive():
		return
	var r := record()
	if str(r.get("activity", "")) != "socialise" or not bool(r.get("met", false)):
		return
	var partner: Dictionary = Sim.world.store("citizens").get(int(r.get("partner", 0)), {})
	var other := str(partner.get("key", ""))
	if other == "":
		return
	var pool: Array = _barks.get("suspicious_convos" if world_state_at_least("uneasy") else "convos", [])
	var options: Array = []
	for c in pool:
		var keys := {}
		for l in c:
			keys[str(l[0])] = true
		if keys.size() == 2 and keys.has(key) and keys.has(other):
			options.append(c)
	_convo_until = _now() + 25.0
	if options.is_empty():
		return
	_convo = (options[randi() % options.size()] as Array).duplicate()
	_convo_clock = 0.0


func _brain_of(p_key: String) -> VillagerBrain:
	for n in get_tree().get_nodes_in_group("villagers"):
		if n.has_method("brain"):
			var b := n.call("brain") as VillagerBrain
			if b != null and b.key == p_key:
				return b
	return null

class_name Woodcutter
extends Node
## Ethan cuts trees and plants them (hold C / hold P). Lives under the Player.
## Cutting: any standing tree within reach, the camp's or the wild forest's;
## it falls for good, leaving a stump and logs on the ground. Planting: a
## fastwood sapling a step ahead on grass, forest floor or soil; full size in
## 30 days (NatureSystem.PLANT_DAYS). All changes go through sim commands.

const CUT_TIME := 3.0
const PLANT_TIME := 1.2
const PLANT_AHEAD := 1.6
const CHOP_EVERY := 0.55
const SCAN_EVERY := 0.15
const TAP_GRACE := 1.5
const MIN_TAP := 0.4

var cut_progress := 0.0
var plant_progress := 0.0
var _target: Dictionary = {}        ## {tree, prop, pos} from NatureSystem.nearest_cuttable
var _plant_why := "-"               ## "" when the spot ahead takes a tree
var _plant_at := Vector3.ZERO
var _scan := 0.0
var _chop := 0.0
var _plant_armed := true
var _idle := 0.0
var _since_chop := 9.0
var _cut_prop := -2                 ## progress belongs to this tree


func _physics_process(delta: float) -> void:
	if get_tree().paused or Sim.world == null or _locked():
		cut_progress = 0.0
		plant_progress = 0.0
		return
	_scan -= delta
	if _scan <= 0.0:
		_scan = SCAN_EVERY
		_look()
	_tick_cut(delta)
	_tick_plant(delta)


func _player() -> Node3D:
	return get_parent() as Node3D


func _locked() -> bool:
	var p := _player()
	return p == null or bool(p.get("input_locked"))


func _forward() -> Vector3:
	var p := _player()
	var fwd := Vector3.FORWARD
	if p != null and p.has_method("facing"):
		fwd = p.call("facing")
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD


func _look() -> void:
	var pos := _player().global_position
	_target = NatureSystem.nearest_cuttable(Sim.world, pos, NatureSystem.CUT_REACH)
	var key := -2 if _target.is_empty() else int(_target.prop) * 100000 + int(_target.tree)
	if key != _cut_prop:
		_cut_prop = key
		cut_progress = 0.0
	_plant_at = pos + _forward() * PLANT_AHEAD
	_plant_at.y = Game.height_at(_plant_at.x, _plant_at.z)
	_plant_why = _plant_reason(_plant_at)


func _plant_reason(at: Vector3) -> String:
	if Game.world != null and Game.world.has_method("plant_ground"):
		var ground := str(Game.world.call("plant_ground", at.x, at.z))
		if ground != "":
			return ground
	return NatureSystem.plant_blocked(Sim.world, at)


# --- cutting ------------------------------------------------------------------------

func _tick_cut(delta: float) -> void:
	var pressed := Input.is_action_pressed("cut")
	if Input.is_action_just_pressed("cut"):
		if _target.is_empty():
			Events.toast.emit("Walk right up to a tree trunk to cut it")
		else:
			_chop = maxf(0.0, MIN_TAP - _since_chop)   # a tap lands a chop (not faster than a swing)
	if _target.is_empty():
		cut_progress = 0.0
		return
	if not pressed:
		# Taps add up too: progress only fades after a moment's rest.
		_idle += delta
		if _idle > TAP_GRACE:
			cut_progress = maxf(0.0, cut_progress - delta * 0.5)
		_chop = 0.0
		_since_chop += delta
		return
	_idle = 0.0
	_since_chop += delta
	var p := _player()
	var to: Vector3 = _target.pos - p.global_position
	to.y = 0.0
	if to.length_squared() > 0.01 and p.get("body") != null:
		var body := p.get("body") as Node3D
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-to.x, -to.z), clampf(delta * 10.0, 0.0, 1.0))
	_chop -= delta
	if _chop <= 0.0:
		_chop = CHOP_EVERY
		_since_chop = 0.0
		cut_progress = minf(1.0, cut_progress + CHOP_EVERY / CUT_TIME)
		Events.sfx.emit("hit", _target.pos + Vector3.UP)
		var rig = p.get("camera_rig")
		if rig != null and is_instance_valid(rig) and rig.has_method("shake"):
			rig.call("shake", 0.08)
	if cut_progress < 1.0:
		return
	cut_progress = 0.0
	var args := {"tree": int(_target.tree), "prop": int(_target.prop), "from": Items.arr(p.global_position)}
	var why := Sim.execute(SimCommand.new("cut_tree", args, -1))
	if why != "":
		Events.toast.emit(why.capitalize())
	else:
		Events.sfx.emit("quake", _target.pos)
		Events.toast.emit("Timber! The logs are on the ground ([%s] to pick up)" % Inputs.label("pickup"))
		_hint_used("cut")
	_target = {}
	_scan = 0.0


# --- planting -----------------------------------------------------------------------

func _tick_plant(delta: float) -> void:
	if not Input.is_action_pressed("plant"):
		plant_progress = 0.0
		_plant_armed = true
		return
	if Input.is_action_just_pressed("plant") and _plant_why != "":
		Events.toast.emit("Can't plant here: " + _plant_why)
		_plant_armed = false
	if not _plant_armed or _plant_why != "":
		plant_progress = 0.0
		return
	plant_progress = minf(1.0, plant_progress + delta / PLANT_TIME)
	if plant_progress < 1.0:
		return
	plant_progress = 0.0
	_plant_armed = false
	var why := Sim.execute(SimCommand.new("plant_tree", {"pos": Items.arr(_plant_at)}, -1))
	if why != "":
		Events.toast.emit("Can't plant here: " + why)
		return
	Events.sfx.emit("pickup", _plant_at)
	Events.toast.emit("Planted a fastwood sapling. Full grown in %d days." % int(NatureSystem.PLANT_DAYS))
	_hint_used("plant")
	_scan = 0.0


func _hint_used(kind: String) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("hint_used"):
		hud.call("hint_used", kind)


## Action hints for the HUD: [action, text]. Progress rows are never hidden
## by the tutorial (their kind is never counted as learned).
func hints() -> Array:
	var out: Array = []
	if Sim.world == null or _locked():
		return out
	if cut_progress > 0.0:
		out.append(["cut_progress", "Cutting… %d%%" % int(cut_progress * 100.0)])
	elif not _target.is_empty():
		out.append(["cut", "Hold (or tap) to cut down the tree"])
	if plant_progress > 0.0:
		out.append(["plant_progress", "Planting… %d%%" % int(plant_progress * 100.0)])
	elif _target.is_empty() and _plant_why == "" and _near_camp():
		out.append(["plant", "Hold to plant a fastwood sapling"])
	return out


## The planting hint only shows around camp (planting works anywhere).
func _near_camp() -> bool:
	if not Sim.world.flags.has("settlement"):
		return false
	var c := CitizenSystem.settlement_pos(Sim.world)
	var p := _player().global_position
	return Vector2(p.x - c.x, p.z - c.z).length() < 70.0

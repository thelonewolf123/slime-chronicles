class_name CitizenWorldView
extends Node3D
## Reconciles CitizenBody nodes against the simulation's present citizens every
## frame, with distance-based levels of detail. Presentation only: never writes
## the world.

const NEAR_DIST := 40.0
const MID_DIST := 110.0
const MID_INTERVAL := 0.5

var _bodies: Dictionary = {}       ## citizen id -> CitizenBody
var _mid_timers: Dictionary = {}   ## citizen id -> seconds since last mid-LOD sync


func _process(delta: float) -> void:
	if Sim.world == null:
		_free_all()
		return

	var citizens := Sim.world.store("citizens")
	var present := CitizenSystem.present(Sim.world)
	present.append_array(CrimeSystem.bodies(Sim.world))   # the dead lie where they fell until buried
	var seen: Dictionary = {}
	var ref := _reference_position()
	var played := _story_keys()

	for id in present:
		var record: Dictionary = citizens[id]
		if played.has(str(record.get("key", ""))):
			continue   # a story character (NPC node) lives this citizen's life
		seen[id] = true
		var body := _bodies.get(id) as CitizenBody
		if body == null or not is_instance_valid(body):
			body = CitizenBody.new()
			body.name = "Citizen%d" % id
			add_child(body)
			body.setup(id, record)
			_bodies[id] = body
			_mid_timers[id] = MID_INTERVAL

		var pos := Items.vec(record.get("pos", []))
		var dist := Vector2(pos.x - ref.x, pos.z - ref.z).length()
		var lod := 2
		if dist < NEAR_DIST:
			lod = 0
		elif dist < MID_DIST:
			lod = 1

		if lod == 1:
			var timer := float(_mid_timers.get(id, MID_INTERVAL)) + delta
			if timer >= MID_INTERVAL or body.lod != 1:
				_mid_timers[id] = 0.0
				body.update_from(record, delta, lod)
			else:
				_mid_timers[id] = timer
		else:
			_mid_timers[id] = MID_INTERVAL
			body.update_from(record, delta, lod)

	for key in _bodies.keys():
		if not seen.has(key):
			var node = _bodies[key]
			if node != null and is_instance_valid(node):
				node.queue_free()
			_bodies.erase(key)
			_mid_timers.erase(key)


## Keys of citizens that a story NPC node in the world plays.
func _story_keys() -> Dictionary:
	var out := {}
	for npc in get_tree().get_nodes_in_group("npcs"):
		var key = npc.get("npc_id")
		if key != null and str(key) != "" and (npc as Node3D).visible:
			out[str(key)] = true
	return out


func body_count() -> int:
	return _bodies.size()


func _reference_position() -> Vector3:
	var player := Game.player
	if player != null and is_instance_valid(player):
		return player.global_position
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		return camera.global_position
	return Vector3.ZERO


func _free_all() -> void:
	for key in _bodies.keys():
		var node = _bodies[key]
		if node != null and is_instance_valid(node):
			node.queue_free()
	_bodies.clear()
	_mid_timers.clear()

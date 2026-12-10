class_name CarryController
extends Node
## Turns the pickup/drop/stake actions into simulation commands for the player.
## Lives under the Player node so it can read the avatar's position and facing.

const PICKUP_RANGE := 2.5
const DROP_DISTANCE := 1.2
const MARK_RANGE := 4.0


func _physics_process(_delta: float) -> void:
	if get_tree().paused or Sim.world == null:
		return
	if _player_locked():
		return

	if Input.is_action_just_pressed("pickup"):
		_pickup()
	elif Input.is_action_just_pressed("drop"):
		_drop()
	# "stake" (B) belongs to StakeTool now: it opens the build picker and runs
	# placement. See scripts/player/stake_tool.gd.
	elif Input.is_action_just_pressed("mark"):
		_mark()


func _player_locked() -> bool:
	var player := get_parent()
	if player == null:
		return true
	var value = player.get("input_locked")
	return value != null and bool(value)


func _player_pos() -> Vector3:
	var player := get_parent() as Node3D
	return player.global_position if player != null else Vector3.ZERO


func _forward() -> Vector3:
	var player := get_parent() as Node3D
	if player == null:
		return Vector3.FORWARD
	var facing := -player.global_transform.basis.z
	var flat := Vector3(facing.x, 0.0, facing.z)
	if flat.length_squared() < 0.0001:
		return Vector3.FORWARD
	return flat.normalized()


func _item_name(def_id: String) -> String:
	var name := str(Defs.item(def_id).get("name", ""))
	return name if name != "" else def_id.capitalize()


func _pickup() -> void:
	var pos := _player_pos()
	var item_id := Items.nearest_ground_item(Sim.world, pos, PICKUP_RANGE)
	if item_id == 0:
		Events.toast.emit("Nothing to pick up here")
		return
	var record: Dictionary = Sim.world.store("items").get(item_id, {})
	var name := _item_name(str(record.get("def", "")))
	var count := int(record.get("count", 0))
	var reason := Sim.execute(SimCommand.new("pickup", {"item": item_id, "from": Items.arr(pos)}, -1))
	if reason != "":
		Events.toast.emit(reason.capitalize())
	else:
		Events.toast.emit("Picked up %s ×%d" % [name, count])
		get_tree().call_group("hud", "peek_resources")
		get_tree().call_group("hud", "hint_used", "pickup")


func _drop() -> void:
	var carry := Items.player_carry(Sim.world)
	var stacks := Items.stacks_in(Sim.world, carry)
	if stacks.is_empty():
		Events.toast.emit("Your hands are empty")
		return
	var item_id := int(stacks[stacks.size() - 1])
	var record: Dictionary = Sim.world.store("items").get(item_id, {})
	var name := _item_name(str(record.get("def", "")))
	var drop_pos := _player_pos() + _forward() * DROP_DISTANCE
	var reason := Sim.execute(SimCommand.new("drop", {"item": item_id, "pos": Items.arr(drop_pos)}, -1))
	if reason != "":
		Events.toast.emit(reason.capitalize())
		return
	var stored := false
	var items := Sim.world.store("items")
	if items.has(item_id):
		var after: Dictionary = items[item_id]
		stored = int(after.get("container", 0)) != 0
	else:
		stored = Items.stockpile_at(Sim.world, drop_pos) != 0
	Events.toast.emit(("Stored %s" if stored else "Dropped %s") % name)
	get_tree().call_group("hud", "hint_used", "store" if stored else "drop")
	if stored:
		Game.earn_trust(0.5, "You hauled %s to the stores" % name.to_lower(), "hauling")
	get_tree().call_group("hud", "peek_resources")


## Toggle the mark on the nearest standing tree or stone outcrop within reach,
## so the NatureSystem posts a fell / quarry job for it.
func _mark() -> void:
	var pos := _player_pos()
	var tree_id := NatureSystem.nearest_tree(Sim.world, pos, MARK_RANGE, "standing")
	if tree_id != 0:
		var tree: Dictionary = Sim.world.store("trees")[tree_id]
		var marked := not bool(tree.get("marked", false))
		var reason := Sim.execute(SimCommand.new("mark_tree", {"tree": tree_id, "marked": marked}, -1))
		if reason != "":
			Events.toast.emit(reason.capitalize())
		else:
			Events.toast.emit("Marked for felling" if marked else "Unmarked")
		return
	# A tree of the wider forest: marking it makes it a record the villagers fell.
	var wild := NatureSystem.nearest_cuttable(Sim.world, pos, MARK_RANGE)
	if not wild.is_empty() and int(wild.tree) == 0:
		var why := Sim.execute(SimCommand.new("mark_wild_tree", {"prop": int(wild.prop), "marked": true}, -1))
		Events.toast.emit(why.capitalize() if why != "" else "Marked for felling")
		return
	var outcrop_id := NatureSystem.nearest_outcrop(Sim.world, pos, MARK_RANGE)
	if outcrop_id != 0:
		var outcrop: Dictionary = Sim.world.store("outcrops")[outcrop_id]
		var marked := not bool(outcrop.get("marked", false))
		var reason := Sim.execute(SimCommand.new("mark_outcrop", {"outcrop": outcrop_id, "marked": marked}, -1))
		if reason != "":
			Events.toast.emit(reason.capitalize())
		else:
			Events.toast.emit("Marked for quarrying" if marked else "Unmarked")
		return
	Events.toast.emit("Nothing to mark here")

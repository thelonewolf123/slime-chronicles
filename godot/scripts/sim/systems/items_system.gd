class_name ItemsSystem
extends SimSystem

## Owns the physical item commands. Item data itself lives in Items and the
## world stores; this system only validates and applies player/system requests.


func _init() -> void:
	id = "items"
	cadence = 1


func tick(_world: SimWorld) -> void:
	pass


## Make sure the player has a carry container, creating it on first use or when
## the saved id no longer points at an existing container.
static func ensure(world: SimWorld) -> void:
	var carry_id := Items.player_carry(world)
	var containers := world.store("containers")
	if carry_id == 0 or not containers.has(carry_id):
		var made := Items.make_container(world, "carry", Vector3.ZERO, 0.0, 4, -1, "Germ")
		world.flags["player_carry"] = made


func register_commands(registry: CommandRegistry) -> void:
	registry.register("spawn_item", _validate_spawn_item, _apply_spawn_item)
	registry.register("pickup", _validate_pickup, _apply_pickup)
	registry.register("drop", _validate_drop, _apply_drop)
	registry.register("stake_stockpile", _validate_stake_stockpile, _apply_stake_stockpile)
	registry.register("remove_stockpile", _validate_remove_stockpile, _apply_remove_stockpile)
	registry.register("transfer", _validate_transfer, _apply_transfer)
	registry.register("spawn_in_container", _validate_spawn_in_container, _apply_spawn_in_container)
	registry.register("consume_stockpiled", _validate_consume_stockpiled, _apply_consume_stockpiled)


func _validate_spawn_item(_world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != 0:
		return "spawn_item is a system command"
	var def_id := str(cmd.args.get("def", ""))
	if not Defs.has_item(def_id):
		return "unknown item def: %s" % def_id
	if int(cmd.args.get("count", 0)) < 1:
		return "count must be at least 1"
	return ""


func _apply_spawn_item(world: SimWorld, cmd: SimCommand) -> void:
	Items.spawn(world, str(cmd.args.get("def", "")), int(cmd.args.get("count", 0)), Items.vec(cmd.args.get("pos", [])))


func _validate_pickup(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != -1:
		return "pickup is a player command"
	var item_id := int(cmd.args.get("item", 0))
	var items := world.store("items")
	if not items.has(item_id):
		return "no such item"
	var record: Dictionary = items[item_id]
	if str(record.get("loc", "")) != "ground":
		return "item is not on the ground"
	# A villager's claim on loose ground items yields to Ethan (_apply_pickup
	# calls their job off), so the pick-up hint never lies.
	var from := Items.vec(cmd.args.get("from", []))
	var at := Items.vec(record.get("pos", []))
	var dx := at.x - from.x
	var dz := at.z - from.z
	if sqrt(dx * dx + dz * dz) > 3.0:
		return "item is out of reach"
	var carry := Items.player_carry(world)
	if Items.room_for(world, carry, str(record.get("def", ""))) <= 0:
		return "hands full"
	return ""


func _apply_pickup(world: SimWorld, cmd: SimCommand) -> void:
	var item_id := int(cmd.args.get("item", 0))
	var job_id := int((world.store("items")[item_id] as Dictionary).get("reserved", 0))
	if job_id != 0:
		JobSystem.release(world, job_id, "player took the item")
		world.store("jobs").erase(job_id)
		world.emit("job_dropped", {"id": job_id, "reason": "player took the item"})
	var carry := Items.player_carry(world)
	Items.move_to_container(world, int(cmd.args.get("item", 0)), carry)


func _validate_drop(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != -1:
		return "drop is a player command"
	var item_id := int(cmd.args.get("item", 0))
	var items := world.store("items")
	if not items.has(item_id):
		return "no such item"
	var record: Dictionary = items[item_id]
	var carry := Items.player_carry(world)
	if str(record.get("loc", "")) != "container" or int(record.get("container", 0)) != carry:
		return "item is not carried"
	return ""


func _apply_drop(world: SimWorld, cmd: SimCommand) -> void:
	var item_id := int(cmd.args.get("item", 0))
	var pos := Items.vec(cmd.args.get("pos", []))
	var items := world.store("items")
	var def_id := str((items.get(item_id, {}) as Dictionary).get("def", ""))
	var stored := 0
	var site := ConstructionSystem.site_at(world, pos)
	if site != 0 and items.has(item_id):
		var want := int(ConstructionSystem.site_needs(world, site).get(def_id, 0))
		var container := ConstructionSystem.site_container(world, site)
		if want > 0 and container != 0:
			stored += Items.move_to_container(world, item_id, container, want)
	var stockpile := Items.stockpile_at(world, pos)
	if stockpile != 0:
		stored += Items.move_to_container(world, item_id, stockpile)
	if world.store("items").has(item_id):
		Items.move_to_ground(world, item_id, pos)
	if stored > 0:
		# Ethan giving to the village eases suspicion (CrimeSystem atonement).
		var food := stored if str((Defs.items.get(def_id, {}) as Dictionary).get("category", "")) == "food" else 0
		CrimeSystem.atone(world, 1.0, food)


func _validate_stake_stockpile(world: SimWorld, cmd: SimCommand) -> String:
	var radius := float(cmd.args.get("radius", 0.0))
	if radius < 1.5 or radius > 6.0:
		return "radius must be between 1.5 and 6.0"
	var pos := Items.vec(cmd.args.get("pos", []))
	var containers := world.store("containers")
	for container_id in Items.stockpiles(world):
		var record: Dictionary = containers[container_id]
		var centre := Items.vec(record.get("pos", []))
		var dx := centre.x - pos.x
		var dz := centre.z - pos.z
		var dist := sqrt(dx * dx + dz * dz)
		if dist <= float(record.get("radius", 0.0)) + radius:
			return "stockpile overlaps %d" % container_id
	return ""


func _apply_stake_stockpile(world: SimWorld, cmd: SimCommand) -> void:
	var pos := Items.vec(cmd.args.get("pos", []))
	var radius := float(cmd.args.get("radius", 0.0))
	var max_stacks := maxi(4, int(PI * radius * radius / 0.81))
	var made := Items.make_container(world, "stockpile", pos, radius, max_stacks, -1, "Stockpile")
	world.emit("stockpile_staked", {"id": made})


func _validate_remove_stockpile(world: SimWorld, cmd: SimCommand) -> String:
	var container_id := int(cmd.args.get("id", 0))
	var containers := world.store("containers")
	if not containers.has(container_id):
		return "no such container"
	var record: Dictionary = containers[container_id]
	if str(record.get("kind", "")) != "stockpile":
		return "container is not a stockpile"
	return ""


func _apply_remove_stockpile(world: SimWorld, cmd: SimCommand) -> void:
	var container_id := int(cmd.args.get("id", 0))
	var ids := Items.stacks_in(world, container_id)
	var spots: Dictionary = {}
	for item_id in ids:
		spots[item_id] = Items.slot_position(world, item_id)
	for item_id in ids:
		Items.move_to_ground(world, item_id, spots[item_id])
	world.store("containers").erase(container_id)
	world.emit("stockpile_removed", {"id": container_id})


func _validate_transfer(world: SimWorld, cmd: SimCommand) -> String:
	var item_id := int(cmd.args.get("item", 0))
	var to := int(cmd.args.get("to", 0))
	var items := world.store("items")
	if not items.has(item_id):
		return "no such item"
	var containers := world.store("containers")
	if not containers.has(to):
		return "no such container"
	var record: Dictionary = items[item_id]
	var loc := str(record.get("loc", ""))
	if loc != "ground" and loc != "container":
		return "item has no valid location"
	if Items.room_for(world, to, str(record.get("def", ""))) <= 0:
		return "container is full"
	return ""


func _apply_transfer(world: SimWorld, cmd: SimCommand) -> void:
	Items.move_to_container(world, int(cmd.args.get("item", 0)), int(cmd.args.get("to", 0)), int(cmd.args.get("count", -1)))


func _validate_spawn_in_container(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != 0:
		return "spawn_in_container is a system command"
	var container_id := int(cmd.args.get("container", 0))
	var containers := world.store("containers")
	if not containers.has(container_id):
		return "no such container"
	var def_id := str(cmd.args.get("def", ""))
	if not Defs.has_item(def_id):
		return "unknown item def: %s" % def_id
	var count := int(cmd.args.get("count", 0))
	if count < 1:
		return "count must be at least 1"
	if Items.room_for(world, container_id, def_id) < count:
		return "container is full"
	return ""


func _apply_spawn_in_container(world: SimWorld, cmd: SimCommand) -> void:
	Items.spawn_in(world, int(cmd.args.get("container", 0)), str(cmd.args.get("def", "")), int(cmd.args.get("count", 0)))


func _available_stockpiled(world: SimWorld, def_id: String) -> int:
	var total := 0
	var items := world.store("items")
	for container_id in Items.stockpiles(world):
		for item_id in Items.stacks_in(world, container_id):
			var record: Dictionary = items[item_id]
			if str(record.get("def", "")) == def_id and int(record.get("reserved", 0)) == 0:
				total += int(record.get("count", 0))
	return total


func _validate_consume_stockpiled(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != 0:
		return "consume_stockpiled is a system command"
	var cost: Dictionary = cmd.args.get("cost", {})
	for def_id in cost:
		var key := str(def_id)
		if not Defs.has_item(key):
			return "unknown item def: %s" % key
		var need := int(cost[def_id])
		if _available_stockpiled(world, key) < need:
			return "not enough %s" % key
	return ""


func _apply_consume_stockpiled(world: SimWorld, cmd: SimCommand) -> void:
	var cost: Dictionary = cmd.args.get("cost", {})
	for def_id in cost:
		Items.consume_from_stockpiles(world, str(def_id), int(cost[def_id]))
